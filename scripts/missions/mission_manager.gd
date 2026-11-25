class_name MissionManager
extends RefCounted
## F1 AutoRace PC — Görev oluşturma, tarih sıfırlama, VIP yuvaları ve ilerleme motoru (Aşama 10).
##
## Durum sözlüğü (saf Dictionary / Array — Aşama 15'te doğrudan JSON):
##   {daily_key: "YYYY-MM-DD", weekly_key: "YYYY-Www", daily: [], weekly: [], sponsor: [],
##    daily_bonus_claimed: bool, weekly_bonus_claimed: bool, sponsor_refreshes_left: int}
##
## Yuvalar: Günlük / Haftalık = 3 + extra_mission_slots (VIP 2: 4, VIP 3: 5),
##          Sponsor = 2 (VIP 3 double_sponsor_missions: 4).
## VIP yükselince mevcut görevler (ilerlemeleri dahil) korunur; yalnızca eksik yuvalar doldurulur.

const BASE_SLOTS: int = 3
const BASE_SPONSOR_SLOTS: int = 2
const DAILY_SPONSOR_REFRESHES: int = 2
const CATEGORIES: Array[String] = ["daily", "weekly", "sponsor"]

static var _rng: RandomNumberGenerator = null


# ==============================================================================
# TARİH ANAHTARLARI
# ==============================================================================
static func get_today_key() -> String:
	return Time.get_date_string_from_system()


## ISO 8601 hafta anahtarı ("2026-W48"), yerel tarihten deterministik.
static func get_week_key() -> String:
	var now: Dictionary = Time.get_date_dict_from_system()
	return iso_week_key(int(now["year"]), int(now["month"]), int(now["day"]))


static func iso_week_key(year: int, month: int, day: int) -> String:
	var ordinal: int = _day_of_year(year, month, day)
	var weekday: int = _iso_weekday(year, month, day)   # 1 = Pazartesi … 7 = Pazar
	var week: int = floori(float(ordinal - weekday + 10) / 7.0)
	var iso_year: int = year
	if week < 1:
		iso_year = year - 1
		week = _weeks_in_year(iso_year)
	elif week > _weeks_in_year(year):
		iso_year = year + 1
		week = 1
	return "%d-W%02d" % [iso_year, week]


static func _is_leap(year: int) -> bool:
	return (year % 4 == 0 and year % 100 != 0) or year % 400 == 0


static func _day_of_year(year: int, month: int, day: int) -> int:
	var days: Array[int] = [31, 29 if _is_leap(year) else 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
	var total: int = day
	for i: int in range(month - 1):
		total += days[i]
	return total


## Zeller benzeri hesap (Sakamoto): 1 = Pazartesi … 7 = Pazar.
static func _iso_weekday(year: int, month: int, day: int) -> int:
	var offsets: Array[int] = [0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4]
	var y: int = year - 1 if month < 3 else year
	var sunday_based: int = (y + y / 4 - y / 100 + y / 400 + offsets[month - 1] + day) % 7   # 0 = Pazar
	return 7 if sunday_based == 0 else sunday_based


static func _weeks_in_year(year: int) -> int:
	var jan1: int = _iso_weekday(year, 1, 1)
	if jan1 == 4 or (jan1 == 3 and _is_leap(year)):
		return 53
	return 52


# ==============================================================================
# OLUŞTURMA / SENKRONİZASYON
# ==============================================================================
static func get_slot_counts(vip_bonuses: Dictionary) -> Dictionary:
	var extra: int = maxi(int(vip_bonuses.get("extra_mission_slots", 0)), 0)
	return {
		"daily": BASE_SLOTS + extra,
		"weekly": BASE_SLOTS + extra,
		"sponsor": BASE_SPONSOR_SLOTS * (2 if bool(vip_bonuses.get("double_sponsor_missions", false)) else 1),
	}


static func create_initial_missions_state(vip_bonuses: Dictionary) -> Dictionary:
	var state: Dictionary = {
		"daily_key": get_today_key(),
		"weekly_key": get_week_key(),
		"daily": [],
		"weekly": [],
		"sponsor": [],
		"daily_bonus_claimed": false,
		"weekly_bonus_claimed": false,
		"sponsor_refreshes_left": DAILY_SPONSOR_REFRESHES,
	}
	_fill_slots(state, vip_bonuses)
	return state


## Tarih/hafta değiştiyse ilgili görevleri yeniler; VIP yuvaları arttıysa eksikleri doldurur.
## Dönen: durum değişti mi.
static func sync_with_date_and_vip(missions_state: Dictionary, vip_bonuses: Dictionary) -> bool:
	var changed: bool = false
	for category: String in CATEGORIES:
		if not missions_state.has(category) or not missions_state[category] is Array:
			missions_state[category] = []
			changed = true
	var today: String = get_today_key()
	if String(missions_state.get("daily_key", "")) != today:
		missions_state["daily_key"] = today
		missions_state["daily"] = []
		missions_state["daily_bonus_claimed"] = false
		missions_state["sponsor_refreshes_left"] = DAILY_SPONSOR_REFRESHES
		changed = true
	var week: String = get_week_key()
	if String(missions_state.get("weekly_key", "")) != week:
		missions_state["weekly_key"] = week
		missions_state["weekly"] = []
		missions_state["weekly_bonus_claimed"] = false
		changed = true
	if not missions_state.has("sponsor_refreshes_left"):
		missions_state["sponsor_refreshes_left"] = DAILY_SPONSOR_REFRESHES
		changed = true
	if _fill_slots(missions_state, vip_bonuses):
		changed = true
	return changed


## Eksik yuvaları mevcut görevlerle çakışmayan yeni şablonlarla doldurur (var olanlara dokunmaz).
static func _fill_slots(state: Dictionary, vip_bonuses: Dictionary) -> bool:
	var slots: Dictionary = get_slot_counts(vip_bonuses)
	var changed: bool = false
	for category: String in CATEGORIES:
		var list: Array = state[category]
		var wanted: int = int(slots[category])
		while list.size() < wanted:
			var mission: Dictionary = _pick_new_mission(category, list)
			if mission.is_empty():
				break
			list.append(mission)
			changed = true
	return changed


static func _pick_new_mission(category: String, existing: Array) -> Dictionary:
	var used: Array[String] = []
	for mission: Variant in existing:
		used.append(String((mission as Dictionary).get("id", "")))
	var pool: Array[Dictionary] = []
	for template: Dictionary in MissionDatabase.get_templates_for(category):
		if not used.has(String(template["id"])):
			pool.append(template)
	if pool.is_empty():
		return {}
	return MissionDatabase.create_mission_instance(pool[_get_rng().randi_range(0, pool.size() - 1)], category)


# ==============================================================================
# İLERLEME
# ==============================================================================
## metric ile eşleşen, tamamlanmamış görevleri günceller. is_absolute_max: progress = max(progress, amount).
## Dönen: bu çağrıda yeni tamamlanan görevler.
static func record_progress(missions_state: Dictionary, metric: String, amount: int = 1, is_absolute_max: bool = false) -> Array[Dictionary]:
	var newly_completed: Array[Dictionary] = []
	for category: String in CATEGORIES:
		var list: Array = missions_state.get(category, [])
		for value: Variant in list:
			var mission: Dictionary = value
			if bool(mission.get("completed", false)) or String(mission.get("metric", "")) != metric:
				continue
			var progress: int = int(mission.get("progress", 0))
			if is_absolute_max or bool(mission.get("is_absolute", false)):
				progress = maxi(progress, amount)
			else:
				progress += maxi(amount, 0)
			var target: int = int(mission.get("target", 1))
			mission["progress"] = mini(progress, target)
			if progress >= target:
				mission["completed"] = true
				newly_completed.append(mission)
	return newly_completed


static func count_completed(list: Array) -> int:
	var count: int = 0
	for value: Variant in list:
		if bool((value as Dictionary).get("completed", false)):
			count += 1
	return count


## Alınmamış tamamlanmış görevler + alınabilir günlük/haftalık bonuslar.
static func count_claimable(missions_state: Dictionary) -> int:
	var count: int = 0
	for category: String in CATEGORIES:
		for value: Variant in missions_state.get(category, []):
			var mission: Dictionary = value
			if bool(mission.get("completed", false)) and not bool(mission.get("claimed", false)):
				count += 1
	for category: String in ["daily", "weekly"]:
		if is_milestone_ready(missions_state, category):
			count += 1
	return count


static func count_claimable_in(missions_state: Dictionary, category: String) -> int:
	var count: int = 0
	for value: Variant in missions_state.get(category, []):
		var mission: Dictionary = value
		if bool(mission.get("completed", false)) and not bool(mission.get("claimed", false)):
			count += 1
	if category != "sponsor" and is_milestone_ready(missions_state, category):
		count += 1
	return count


static func is_milestone_ready(missions_state: Dictionary, category: String) -> bool:
	var config: Dictionary = MissionDatabase.get_milestone_config(category)
	if config.is_empty() or bool(missions_state.get("%s_bonus_claimed" % category, false)):
		return false
	return count_completed(missions_state.get(category, [])) >= int(config.get("required", 99))


static func find_mission(missions_state: Dictionary, category: String, mission_uid: String) -> Dictionary:
	for value: Variant in missions_state.get(category, []):
		var mission: Dictionary = value
		if String(mission.get("uid", "")) == mission_uid:
			return mission
	return {}


## Sponsor yuvasına mevcutlarda olmayan yeni rastgele sözleşme getirir. Dönen: yeni görev (veya {}).
static func replace_sponsor_mission(missions_state: Dictionary, mission_uid: String) -> Dictionary:
	var list: Array = missions_state.get("sponsor", [])
	for i: int in range(list.size()):
		if String((list[i] as Dictionary).get("uid", "")) == mission_uid:
			var others: Array = list.duplicate()
			var fresh: Dictionary = _pick_new_mission("sponsor", others)
			if fresh.is_empty():
				return {}
			list[i] = fresh
			return fresh
	return {}


static func _get_rng() -> RandomNumberGenerator:
	if _rng == null:
		_rng = RandomNumberGenerator.new()
		_rng.randomize()
	return _rng
