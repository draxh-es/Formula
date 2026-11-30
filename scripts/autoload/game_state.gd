extends Node
## F1 AutoRace PC — Merkezi oyuncu verisi.
## Tüm değişiklikler buradaki fonksiyonlar üzerinden yapılmalı; böylece EventBus sinyalleri tutarlı tetiklenir.

const STARTING_COINS: int = 1500
const STARTING_DIAMONDS: int = 50
const DEFAULT_PLAYER_NAME: String = "Oyuncu"
const GAME_VERSION: String = GameConstants.GAME_VERSION
const SAVE_DEBOUNCE_SEC: float = 1.5

# ------------------------------------------------------------------------------
# Profil
# ------------------------------------------------------------------------------
var player_name: String = DEFAULT_PLAYER_NAME
var trophies: int = 0
var career_stage: int = 1
## Aşama 11: en yüksek geçilen kariyer aşaması (career_stage = clampi(bu + 1, 1, 30)).
var highest_career_stage_cleared: int = 0
var highest_league_reached: int = 0
var claimed_league_rewards: Array[int] = []
## Rastgele pist seçiminde üst üste aynı pist gelmesin.
var last_track_id: String = ""
var vip_level: int = 0
var dev_mode_unlocked: bool = false
## Son VIP günlük ödül tarihi ("YYYY-MM-DD", yerel). Günde 1 kez alınabilir.
var vip_last_claim_date: String = ""

# ------------------------------------------------------------------------------
# Ekonomi
# ------------------------------------------------------------------------------
var coins: int = STARTING_COINS
var diamonds: int = STARTING_DIAMONDS

# ------------------------------------------------------------------------------
# Araç parçaları (Aşama 6)
# Parça şeması: {"uid": String, "part_type": int (PartType), "level": int (1..13), "rarity": int (Rarity)}
# equipped_parts: PartType -> parça sözlüğü (her türden tam 1 adet).
# part_inventory: takılı olmayan yedek parçalar. Bir uid ASLA iki yerde birden bulunmaz.
# ------------------------------------------------------------------------------
var equipped_parts: Dictionary = {}
var part_inventory: Array[Dictionary] = []

# ------------------------------------------------------------------------------
# Pilotlar (Aşama 7) — kimlikler DriverDatabase.DRIVERS içindeki "id" alanıdır.
# ------------------------------------------------------------------------------
var unlocked_drivers: Array[String] = ["oliver_bearman"]
## Pilot kimliği -> ustalık seviyesi (1..5). Aşama 8 sandıklarından aynı pilot tekrar çıkınca +1.
var driver_mastery_levels: Dictionary = {"oliver_bearman": 1}
var active_driver_id: String = "oliver_bearman"
## true: oyuncu aracı aktif pilotun takım/kask renkleri ve kısa koduyla yarışır; false: AutoRace kırmızısı.
var use_driver_livery: bool = true
## Görsel paket 3: oyuncu araç tasarımı (parça şekilleri + desen + renkler). CarDesignDatabase.sanitize_car_design biçimi.
var car_design: Dictionary = CarDesignDatabase.default_car_design()

# ------------------------------------------------------------------------------
# Görevler, GP sezonu ve istatistikler
# ------------------------------------------------------------------------------
var missions: Dictionary = {}
var gp_season_state: Dictionary = {}
var saved_mid_race_gp: Dictionary = {}
var career_stats: Dictionary = {}
## Aşama 14: ses ayarları (0..1). Profil sıfırlamasından etkilenmez.
var audio_settings: Dictionary = {"master": 0.80, "engine": 0.55, "sfx": 0.80, "ui": 0.75, "muted": false, "crash_style": 0}

# ------------------------------------------------------------------------------
# Yarış başlatma ayarı (ana menü -> race_scene)
# Şema: {"mode": "normal" | "grand_prix", "track_id": String | "random",
#        "car_count": 8 | 22, "total_laps": int (<= 0 ise pistin GP tur sayısı)}
# ------------------------------------------------------------------------------
var pending_race_config: Dictionary = {}

# ------------------------------------------------------------------------------
# Mağaza & sandıklar (Aşama 8) — garanti/pity sayacı YOK, tüm açılışlar saf şanstır.
# ------------------------------------------------------------------------------
## Kutu kimliği -> açılmamış ücretsiz kutu adedi (ilk açılışta 1'er hoş geldin kutusu).
var owned_crates: Dictionary = {"part_standard": 1, "driver_standard": 1}
## Ana menü açılışında gidilecek sekme (ör. yarış sonu "shop"); kullanıldıktan sonra temizlenir.
var requested_menu_tab: String = ""
## Oyun arayüzü: ilk açılıştaki "Nasıl İlerlerim" tanıtımı görüldü mü (kayda yazılır).
var progress_intro_seen: bool = false
## Öğretici tamamlandı mı (kayda yazılır; ödül bir kez).
var tutorial_completed: bool = false
## Çalışma zamanı: öğretici yarışında görev ilerlemesi sayılmaz (kayda yazılmaz).
var mission_progress_enabled: bool = true
## Zamana karşı rekorları: {pist_id: {"time": sn, "date": unix sn, "driver": pilot_id}} (kayda yazılır).
## Hayalet tur verisi kayıttan AYRI dosyada (user://ghosts/<pist>.json, GhostData).
var time_trial_records: Dictionary = {}
## Aşama 13: Yarış Modları ekranında açılacak alt görünüm ("season").
var requested_race_modes_view: String = ""

# ------------------------------------------------------------------------------
# Aşama 15: kalıcı kayıt + ekran ayarları
# ------------------------------------------------------------------------------
var display_settings: Dictionary = DisplayManager.get_default_settings()
var last_saved_time_text: String = ""
## Testlerde false yapılır; gerçek kayıt dosyası değişmez.
var autosave_enabled: bool = true
var _save_timer: float = 0.0
var _fps_label: Label

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_ensure_input_actions()
	reset_to_defaults(false)
	# Aşama 15: pencere kapatılınca önce kaydet; kayıtlı profili yükle; ayarları uygula.
	get_tree().set_auto_accept_quit(false)
	_build_fps_label()
	load_game_from_disk()
	ensure_missions_synced()
	AudioManager.apply_audio_settings(audio_settings)
	apply_display_settings.call_deferred()
	EventBus.state_changed.connect(request_deferred_save)


# ==============================================================================
# SIFIRLAMA / BAŞLANGIÇ VERİSİ
# ==============================================================================
func reset_to_defaults(emit_signals: bool = true) -> void:
	player_name = DEFAULT_PLAYER_NAME
	trophies = 0
	career_stage = 1
	highest_career_stage_cleared = 0
	highest_league_reached = 0
	claimed_league_rewards.clear()
	last_track_id = ""
	vip_level = 0
	dev_mode_unlocked = false
	progress_intro_seen = false
	tutorial_completed = false
	time_trial_records = {}
	vip_last_claim_date = ""
	coins = STARTING_COINS
	diamonds = STARTING_DIAMONDS

	# Takılı set: 6 parça türünün her biri Seviye 1 Sıradan.
	equipped_parts = {}
	for part_type: int in GameConstants.PartType.values():
		equipped_parts[part_type] = PartManager.create_part(part_type, 1, GameConstants.Rarity.COMMON)

	# Başlangıç yedekleri: her biri takılı eşiyle hemen birleştirilebilir veya takılabilir.
	part_inventory.clear()
	part_inventory.append(PartManager.create_part(GameConstants.PartType.TIRE, 1, GameConstants.Rarity.COMMON))
	part_inventory.append(PartManager.create_part(GameConstants.PartType.ENGINE, 1, GameConstants.Rarity.RARE))
	part_inventory.append(PartManager.create_part(GameConstants.PartType.FRONT_WING, 1, GameConstants.Rarity.COMMON))
	part_inventory.append(PartManager.create_part(GameConstants.PartType.REAR_WING, 1, GameConstants.Rarity.EPIC))
	part_inventory.append(PartManager.create_part(GameConstants.PartType.CHASSIS, 1, GameConstants.Rarity.COMMON))
	part_inventory.append(PartManager.create_part(GameConstants.PartType.ERS, 1, GameConstants.Rarity.RARE))

	# Başlangıçta yalnızca 1 Sıradan pilot açık.
	unlocked_drivers.clear()
	unlocked_drivers.append(GameConstants.STARTER_DRIVER_ID)
	driver_mastery_levels = {GameConstants.STARTER_DRIVER_ID: 1}
	active_driver_id = GameConstants.STARTER_DRIVER_ID
	use_driver_livery = true
	car_design = CarDesignDatabase.default_car_design()
	owned_crates = {"part_standard": 1, "driver_standard": 1}
	requested_menu_tab = ""

	# Aşama 10: günlük / haftalık / sponsor görevleri (saf Dictionary, JSON uyumlu).
	missions = MissionManager.create_initial_missions_state(get_vip_bonuses())

	gp_season_state = {
		"active": false,
		"season_index": 0,
		"round_index": 0,
		"calendar": [],
		"driver_standings": {},
		"team_standings": {},
	}
	saved_mid_race_gp = {}

	career_stats = {
		"total_races": 0,
		"wins": 0,
		"podiums": 0,
		"total_overtakes": 0,
	}

	if emit_signals:
		_emit_full_refresh()
		EventBus.garage_updated.emit()
		EventBus.drivers_updated.emit()
		EventBus.driver_selected.emit(active_driver_id)
		EventBus.crates_updated.emit()


## Geriye dönük uyumluluk: yeni parça üretir (envantere EKLEMEZ). Bkz. add_part_to_inventory.
func create_part(part_type: int, level: int, rarity: int) -> Dictionary:
	return PartManager.create_part(part_type, level, rarity)


# ==============================================================================
# PROFİL / LİG / KARİYER
# ==============================================================================
func get_current_league() -> Dictionary:
	var index: int = GameConstants.get_league_index(trophies)
	var league: Dictionary = GameConstants.LEAGUES[index].duplicate(true)
	league["index"] = index
	return league


func get_next_league() -> Dictionary:
	var index: int = GameConstants.get_league_index(trophies) + 1
	if index >= GameConstants.LEAGUES.size():
		return {}
	var league: Dictionary = GameConstants.LEAGUES[index].duplicate(true)
	league["index"] = index
	return league


func get_current_league_index() -> int:
	return GameConstants.get_league_index(trophies)


## Kupa ekler/çıkarır (0'ın altına düşmez). Dönen: {old_trophies, new_trophies, delta,
## old_league, new_league, promoted, demoted, new_record_league}.
func add_trophies(delta: int) -> Dictionary:
	var old_trophies: int = trophies
	var old_league: int = get_current_league_index()
	trophies = maxi(trophies + delta, 0)
	var new_league: int = get_current_league_index()
	var result: Dictionary = {
		"old_trophies": old_trophies, "new_trophies": trophies, "delta": trophies - old_trophies,
		"old_league": old_league, "new_league": new_league,
		"promoted": new_league > old_league, "demoted": new_league < old_league, "new_record_league": false,
	}
	if new_league > highest_league_reached:
		highest_league_reached = new_league
		result["new_record_league"] = true
	EventBus.trophies_changed.emit(trophies, trophies - old_trophies)
	if new_league != old_league:
		var league: Dictionary = get_current_league()
		var text: String = "Yeni lig: %s Lig!" % String(league.get("name", "")) if new_league > old_league else "Lig düştü: %s Lig" % String(league.get("name", ""))
		EventBus.notification_pushed.emit(text, league.get("color", Color.WHITE))
		EventBus.league_changed.emit(old_league, new_league)
	EventBus.state_changed.emit()
	return result


func set_career_stage(stage: int) -> void:
	career_stage = clampi(stage, 1, GameConstants.MAX_CAREER_STAGE)
	EventBus.state_changed.emit()


# ==============================================================================
# KARİYER & LİG İLERLEMESİ (Aşama 11)
# ==============================================================================
const RACE_SCENE_PATH: String = "res://scenes/race_scene.tscn"


## Yarış ayarını kaydedip yarış sahnesine geçer (Yarış Modları, Ana Menü, sonuç ekranı kullanır).
func launch_race(config: Dictionary) -> void:
	set_pending_race(config)
	save_now()
	get_tree().paused = false
	get_tree().change_scene_to_file(RACE_SCENE_PATH)


## Kariyer aşaması yarışı (5 tur / 8 araç / rastgele pist).
func make_career_race_config(stage_number: int) -> Dictionary:
	return {"mode": "normal", "race_type": "career", "career_stage": clampi(stage_number, 1, CareerDatabase.TOTAL_STAGES),
		"track_id": "random", "car_count": 8, "total_laps": 5}


## Hızlı lig yarışı (5 tur / 8 araç / rastgele pist, lig AI temposu).
func make_league_race_config() -> Dictionary:
	return {"mode": "normal", "race_type": "league", "track_id": "random", "car_count": 8, "total_laps": 5}


func is_career_stage_unlocked(stage_number: int) -> bool:
	return stage_number <= mini(highest_career_stage_cleared + 1, CareerDatabase.TOTAL_STAGES)


## Yarış sonu: kupa + (kariyerse) aşama geçişi ve ilk geçiş ödülü.
func record_progression_after_race(race_config: Dictionary, finish_position: int, car_count: int) -> Dictionary:
	var is_gp: bool = String(race_config.get("mode", "normal")) == "grand_prix"
	var delta: int = LeagueManager.calculate_trophy_delta(finish_position, car_count, get_current_league_index(), is_gp)
	var trophy_result: Dictionary = add_trophies(delta)
	var summary: Dictionary = {
		"trophy_delta": int(trophy_result["delta"]),
		"new_trophies": trophies,
		"league_promoted": bool(trophy_result["promoted"]),
		"league_demoted": bool(trophy_result["demoted"]),
		"new_league_name": LeagueManager.get_league_name(int(trophy_result["new_league"])),
		"is_career": false,
		"career_stage": 0,
		"career_passed": false,
		"career_first_clear": false,
		"first_clear_rewards": {},
		"next_stage": 0,
	}
	if String(race_config.get("race_type", "")) == "career":
		var stage_number: int = int(race_config.get("career_stage", 1))
		var stage: Dictionary = CareerDatabase.get_stage(stage_number)
		summary["is_career"] = true
		summary["career_stage"] = stage_number
		if finish_position <= int(stage["pass_position"]):
			summary["career_passed"] = true
			summary["next_stage"] = stage_number + 1
			if stage_number > highest_career_stage_cleared:
				highest_career_stage_cleared = stage_number
				career_stage = clampi(highest_career_stage_cleared + 1, 1, CareerDatabase.TOTAL_STAGES)
				var rewards: Dictionary = stage.get("first_clear_rewards", {})
				coins += int(rewards.get("coins", 0))
				diamonds += int(rewards.get("diamonds", 0))
				for crate_id: Variant in rewards.get("crates", []):
					if CrateManager.has_crate(String(crate_id)):
						owned_crates[String(crate_id)] = get_owned_crate_count(String(crate_id)) + 1
				summary["career_first_clear"] = true
				summary["first_clear_rewards"] = rewards
				EventBus.currencies_changed.emit(coins, diamonds)
				EventBus.crates_updated.emit()
			EventBus.career_stage_completed.emit(stage_number, bool(summary["career_first_clear"]))
	EventBus.state_changed.emit()
	return summary


func can_claim_league_reward(league_index: int) -> bool:
	return league_index >= 1 and league_index <= highest_league_reached and not claimed_league_rewards.has(league_index)


func claim_league_promotion_reward(league_index: int) -> Dictionary:
	if not can_claim_league_reward(league_index):
		return {}
	var rewards: Dictionary = LeagueManager.get_league_promotion_reward(league_index)
	coins += int(rewards.get("coins", 0))
	diamonds += int(rewards.get("diamonds", 0))
	for crate_id: Variant in rewards.get("crates", []):
		if CrateManager.has_crate(String(crate_id)):
			owned_crates[String(crate_id)] = get_owned_crate_count(String(crate_id)) + 1
	claimed_league_rewards.append(league_index)
	EventBus.notification_pushed.emit("%s Lig ödülü alındı: %s" % [LeagueManager.get_league_name(league_index), MissionDatabase.format_rewards(rewards)],
		LeagueManager.get_league(league_index).get("color", UiKit.COLOR_PLAYER))
	EventBus.currencies_changed.emit(coins, diamonds)
	EventBus.crates_updated.emit()
	EventBus.state_changed.emit()
	return rewards


func get_claimable_league_reward_count() -> int:
	var count: int = 0
	for index: int in range(1, LeagueManager.get_league_count()):
		if can_claim_league_reward(index):
			count += 1
	return count


func dev_set_career_stage(target_stage: int) -> void:
	var stage: int = clampi(target_stage, 1, CareerDatabase.TOTAL_STAGES)
	highest_career_stage_cleared = stage - 1
	career_stage = stage
	EventBus.notification_pushed.emit("DEV: Kariyer Aşama %d açıldı." % stage, Color(1.0, 0.55, 0.15))
	EventBus.state_changed.emit()


func dev_unlock_all_career_stages() -> void:
	highest_career_stage_cleared = CareerDatabase.TOTAL_STAGES - 1
	career_stage = CareerDatabase.TOTAL_STAGES
	EventBus.notification_pushed.emit("DEV: Tüm 30 kariyer aşaması açıldı.", Color(1.0, 0.55, 0.15))
	EventBus.state_changed.emit()


func set_player_name(new_name: String) -> void:
	var cleaned: String = new_name.strip_edges()
	player_name = cleaned if not cleaned.is_empty() else DEFAULT_PLAYER_NAME
	EventBus.state_changed.emit()


## Aşama 14: ses ayarlarını günceller ve AudioManager'a uygular. key: master / engine / sfx / ui / muted.
func update_audio_settings(changes: Dictionary) -> void:
	for key: Variant in changes.keys():
		if String(key) == "crash_style":
			audio_settings["crash_style"] = clampi(int(changes[key]), 0, SfxSynth.CRASH_STYLE_NAMES.size() - 1)
		elif String(key) == "muted":
			audio_settings["muted"] = bool(changes[key])
		elif ["master", "engine", "sfx", "ui"].has(String(key)):
			audio_settings[String(key)] = clampf(float(changes[key]), 0.0, 1.0)
	AudioManager.apply_audio_settings(audio_settings)
	request_deferred_save()


func get_active_driver_display_name() -> String:
	var driver: Dictionary = DriverDatabase.get_driver_by_id(active_driver_id)
	if driver.is_empty():
		return GameConstants.STARTER_DRIVER_NAME
	return String(driver["name"])


# ==============================================================================
# EKONOMİ
# ==============================================================================
func add_coins(amount: int) -> void:
	coins = maxi(coins + amount, 0)
	_emit_currency_change()


func add_diamonds(amount: int) -> void:
	diamonds = maxi(diamonds + amount, 0)
	_emit_currency_change()


func can_afford(coin_cost: int, diamond_cost: int = 0) -> bool:
	return coins >= coin_cost and diamonds >= diamond_cost


func spend_coins(amount: int) -> bool:
	if amount < 0 or coins < amount:
		return false
	coins -= amount
	_emit_currency_change()
	return true


func spend_diamonds(amount: int) -> bool:
	if amount < 0 or diamonds < amount:
		return false
	diamonds -= amount
	_emit_currency_change()
	return true


# ==============================================================================
# VIP
# ==============================================================================
func set_vip_level(level: int) -> void:
	var new_level: int = clampi(level, 0, GameConstants.MAX_VIP_LEVEL)
	if new_level == vip_level:
		return
	vip_level = new_level
	# VIP ek görev yuvaları: mevcut görevler ve ilerlemeleri korunur, eksik yuvalar doldurulur.
	MissionManager.sync_with_date_and_vip(missions, get_vip_bonuses())
	EventBus.vip_changed.emit(vip_level)
	EventBus.garage_updated.emit()   # VIP stat bonusu araç statlarını değiştirir.
	EventBus.missions_updated.emit()
	EventBus.state_changed.emit()


func get_vip_bonuses() -> Dictionary:
	if GameConstants.VIP_DATA.has(vip_level):
		return (GameConstants.VIP_DATA[vip_level] as Dictionary).duplicate(true)
	return (GameConstants.VIP_DATA[0] as Dictionary).duplicate(true)


func get_vip_data(level: int) -> Dictionary:
	var clamped: int = clampi(level, 0, GameConstants.MAX_VIP_LEVEL)
	return (GameConstants.VIP_DATA[clamped] as Dictionary).duplicate(true)


## VIP 1+ ve bugün (yerel tarih) henüz alınmadıysa true.
func can_claim_vip_daily() -> bool:
	return vip_level > 0 and vip_last_claim_date != Time.get_date_string_from_system()


## Günlük VIP Para + Elmas ödülü (günde 1 kez).
func claim_vip_daily_bonus() -> Dictionary:
	if not can_claim_vip_daily():
		return {}
	var bonuses: Dictionary = get_vip_bonuses()
	var reward: Dictionary = {"coins": int(bonuses.get("daily_coins", 0)), "diamonds": int(bonuses.get("daily_diamonds", 0))}
	coins += int(reward["coins"])
	diamonds += int(reward["diamonds"])
	vip_last_claim_date = Time.get_date_string_from_system()
	EventBus.notification_pushed.emit("Günlük VIP ödülü: +%s Para, +%d Elmas" % [UiKit.format_number(int(reward["coins"])), int(reward["diamonds"])], bonuses.get("color", UiKit.COLOR_PLAYER))
	EventBus.currencies_changed.emit(coins, diamonds)
	EventBus.state_changed.emit()
	return reward


## Yalnızca bir sonraki kademeye (vip_level + 1) Elmasla yükseltme.
func upgrade_vip_with_diamonds(target_level: int) -> bool:
	if target_level != vip_level + 1 or target_level > GameConstants.MAX_VIP_LEVEL:
		EventBus.notification_pushed.emit("VIP kademeleri sırayla açılır: önce VIP %d." % mini(vip_level + 1, GameConstants.MAX_VIP_LEVEL), UiKit.COLOR_BRAKE)
		return false
	var cost: int = int(get_vip_data(target_level).get("unlock_diamond_cost", 0))
	if diamonds < cost:
		EventBus.notification_pushed.emit("Yetersiz Elmas: VIP %d için %d Elmas gerekli (%d var)." % [target_level, cost, diamonds], UiKit.COLOR_BRAKE)
		return false
	diamonds -= cost
	EventBus.currencies_changed.emit(coins, diamonds)
	set_vip_level(target_level)
	var data: Dictionary = get_vip_data(target_level)
	EventBus.notification_pushed.emit("%s açıldı! (VIP %d)" % [String(data.get("name", "")), target_level], data.get("color", UiKit.COLOR_PLAYER))
	return true


# ==============================================================================
# GELİŞTİRİCİ MODU (Aşama 9)
# ==============================================================================
func unlock_dev_mode(input_code: String) -> bool:
	if input_code.strip_edges().to_upper() != GameConstants.DEV_MASTER_CODE:
		EventBus.notification_pushed.emit("Geçersiz geliştirici kodu.", UiKit.COLOR_BRAKE)
		return false
	if not dev_mode_unlocked:
		dev_mode_unlocked = true
		EventBus.dev_mode_changed.emit(true)
		EventBus.notification_pushed.emit("Geliştirici Modu açıldı! F12 ile Hile Panelini aç.", Color(1.0, 0.55, 0.15))
		EventBus.state_changed.emit()
	return true


## Tüm pilotları açar (zaten açık olanlara dokunmaz).
func dev_unlock_all_drivers() -> void:
	var added: int = 0
	for driver: Dictionary in DriverDatabase.DRIVERS:
		var driver_id: String = String(driver["id"])
		if not is_driver_unlocked(driver_id):
			unlocked_drivers.append(driver_id)
			driver_mastery_levels[driver_id] = 1
			added += 1
	EventBus.notification_pushed.emit("DEV: %d pilot açıldı (%d / %d)." % [added, unlocked_drivers.size(), DriverDatabase.get_driver_count()], Color(1.0, 0.55, 0.15))
	EventBus.drivers_updated.emit()
	EventBus.state_changed.emit()


## 6 parça türünden Sv.13 Efsanevi üretip takar; eski takılılar envantere iner.
func dev_grant_max_level_parts() -> void:
	for part_type: int in GameConstants.PartType.values():
		var previous: Dictionary = get_equipped_part(part_type)
		if not previous.is_empty():
			part_inventory.append(previous)
		equipped_parts[part_type] = PartManager.create_part(part_type, GameConstants.MAX_PART_LEVEL, GameConstants.Rarity.LEGENDARY)
	EventBus.notification_pushed.emit("DEV: 6 parça Sv.13 Efsanevi olarak takıldı.", Color(1.0, 0.55, 0.15))
	EventBus.garage_updated.emit()
	EventBus.state_changed.emit()


## 6 kutu türünün her birinden amount adet ücretsiz kutu ekler.
func dev_add_all_crates(amount: int = 5) -> void:
	for crate: Dictionary in CrateManager.CRATES:
		var crate_id: String = String(crate["id"])
		owned_crates[crate_id] = get_owned_crate_count(crate_id) + maxi(amount, 0)
	EventBus.notification_pushed.emit("DEV: her kutudan +%d eklendi." % amount, Color(1.0, 0.55, 0.15))
	EventBus.crates_updated.emit()
	EventBus.state_changed.emit()


## Test amaçlı tam sıfırlama; geliştirici modu açık kalır.
func reset_profile_defaults() -> void:
	var keep_dev: bool = dev_mode_unlocked
	reset_to_defaults(false)
	dev_mode_unlocked = keep_dev
	_emit_full_refresh()
	EventBus.garage_updated.emit()
	EventBus.drivers_updated.emit()
	EventBus.driver_selected.emit(active_driver_id)
	EventBus.crates_updated.emit()
	EventBus.dev_mode_changed.emit(dev_mode_unlocked)
	EventBus.notification_pushed.emit("Profil başlangıç durumuna sıfırlandı.", Color(1.0, 0.55, 0.15))


# ==============================================================================
# PARÇALAR VE ARAÇ STATLARI
# ==============================================================================
func get_equipped_part(part_type: int) -> Dictionary:
	if equipped_parts.has(part_type) and equipped_parts[part_type] is Dictionary:
		return equipped_parts[part_type]
	return {}


## 6 takılı parça (PartManager) + aktif pilot (DriverDatabase, ustalık dahil) + VIP stat bonusu
## tek bir gerçekçi F1 sözlüğünde. Ek anahtarlar: parts_pr, driver_pr, total_pr, driver_id,
## driver_mastery ve F1Car'ın ayrıca uyguladığı driver_* özel pasifler.
func calculate_base_car_stats() -> Dictionary:
	return calculate_stats_for_parts(equipped_parts)


## Referans araç: 6 parçanın tamamı Seviye 1 Sıradan, VIP ve pilot bonusu yok.
func get_baseline_car_stats() -> Dictionary:
	return PartManager.get_baseline_car_stats()


## Verilen parça sözlüğüyle (garaj karşılaştırması için) parça + VIP + aktif pilot birleşimi.
## for_driver_id boşsa aktif pilot kullanılır (pilot paneli "bu pilotu seçersem" önizlemesi için).
##
## Pilot birleştirme kuralları:
##   all_stat_bonus → top_speed, acceleration, corner_grip, braking, lateral_agility, ers_power çarpanlarına
##   *_add          → ilgili çarpana toplamsal (ör. top_speed_mult × (1 + all + top_speed_add))
##   late_braking   → late_braking_bonus'a toplamsal (all + late_braking_add)
##   özel pasifler  → driver_* anahtarları (F1Car kart çarpanlarıyla birlikte uygular, çift sayılmaz)
func calculate_stats_for_parts(parts: Dictionary, for_vip_level: int = -1, for_driver_id: String = "") -> Dictionary:
	var stats: Dictionary = PartManager.calculate_car_stats(parts, vip_level if for_vip_level < 0 else for_vip_level)
	var driver_id: String = for_driver_id if not for_driver_id.is_empty() else active_driver_id
	if not DriverDatabase.has_driver(driver_id):
		driver_id = GameConstants.STARTER_DRIVER_ID
	var mastery: int = get_driver_mastery(driver_id)
	var b: Dictionary = DriverDatabase.get_driver_effective_bonuses(driver_id, mastery)
	# Pilot genel bonusu + VIP stat bonusu (Aşama 9: VIP 1 +%0.5, VIP 2 +%1.0, VIP 3 +%1.8 tüm temel statlar).
	var vip_stat: float = float(stats.get("vip_stat_bonus", 0.0))
	var all: float = float(b["all_stat_bonus"]) + vip_stat

	stats["top_speed_mult"] = float(stats["top_speed_mult"]) * (1.0 + all + float(b["top_speed_add"]))
	stats["accel_mult"] = float(stats["accel_mult"]) * (1.0 + all + float(b["accel_add"]))
	stats["corner_grip_mult"] = float(stats["corner_grip_mult"]) * (1.0 + all + float(b["corner_grip_add"]))
	stats["lateral_agility_mult"] = float(stats["lateral_agility_mult"]) * (1.0 + all + float(b["lateral_agility_add"]))
	stats["ers_duration_mult"] = float(stats["ers_duration_mult"]) * (1.0 + all)
	stats["ers_power_mult"] = float(stats["ers_power_mult"]) * (1.0 + all)
	var driver_late: float = all + float(b["late_braking_add"])
	stats["late_braking_bonus"] = float(stats["late_braking_bonus"]) + driver_late

	# Özel pasifler (F1Car ayrı uygular).
	stats["driver_late_braking_bonus"] = driver_late
	stats["driver_clean_air_add"] = float(b["clean_air_add"])
	stats["driver_start_launch_mult"] = float(b["start_launch_mult"])
	stats["driver_on_overtake_boost_pct"] = float(b["on_overtake_boost_pct"])
	stats["driver_kerb_loss_mult"] = float(b["kerb_loss_mult"])
	stats["driver_contact_loss_mult"] = float(b["contact_loss_mult"])
	stats["driver_slipstream_mult_add"] = float(b["slipstream_mult_add"])
	stats["driver_overtake_duration_add"] = float(b["overtake_duration_add"])
	stats["driver_overtake_cooldown_mult"] = float(b["overtake_cooldown_mult"])
	stats["driver_tire_wear_mult"] = float(b["tire_wear_mult"])
	stats["driver_all_stat_bonus"] = all

	var parts_pr: int = int(stats.get("power_rating", 0))
	var driver_pr: int = DriverDatabase.get_driver_pr(driver_id, mastery)
	stats["driver_id"] = driver_id
	stats["driver_mastery"] = mastery
	stats["parts_pr"] = parts_pr
	stats["driver_pr"] = driver_pr
	stats["total_pr"] = parts_pr + driver_pr
	stats["total_power_rating"] = parts_pr + driver_pr
	# Tahmini düzlük: referans 315 km/s × birleşik çarpan (kart/DRS hariç; yarışta 360 km/s üstü yumuşak sınır).
	stats["est_top_speed_kmh"] = snappedf(PartManager.REFERENCE_TOP_SPEED_KMH * float(stats["top_speed_mult"]), 0.1)
	stats["top_speed_kmh"] = stats["est_top_speed_kmh"]
	return stats


## Toplam PR = 6 parça PR (120–1080) + aktif pilot PR.
func get_total_power_rating() -> int:
	return int(calculate_base_car_stats().get("total_pr", 0))


# ==============================================================================
# PİLOTLAR (Aşama 7)
# ==============================================================================
func is_driver_unlocked(driver_id: String) -> bool:
	return unlocked_drivers.has(driver_id)


## Açık pilotun ustalık seviyesi (1..5). Kilitliyse 1 (önizleme için).
func get_driver_mastery(driver_id: String) -> int:
	return clampi(int(driver_mastery_levels.get(driver_id, 1)), DriverDatabase.MASTERY_MIN, DriverDatabase.MASTERY_MAX)


## Aşama 8 pilot sandıkları bunu doğrudan çağırır.
##   Kilitli → açar (ustalık 1).
##   Açık ve ustalık < 5 → ustalık +1.
##   Açık ve ustalık 5 → nadirliğe göre Para tazminatı.
## Dönen: {driver_id, result: "unlocked" | "mastery_up" | "compensated" | "invalid",
##         is_duplicate, mastery_level, coins_awarded}
## silent = true: bildirim (toast) gösterilmez — sandık açılış ekranı sonucu zaten gösterir.
func unlock_or_upgrade_driver(driver_id: String, silent: bool = false) -> Dictionary:
	var outcome: Dictionary = {"driver_id": driver_id, "result": "invalid", "is_duplicate": false, "mastery_level": 0, "coins_awarded": 0}
	var driver: Dictionary = DriverDatabase.get_driver_by_id(driver_id)
	if driver.is_empty():
		return outcome
	var rarity: int = int(driver["rarity"])
	var color: Color = GameConstants.get_rarity_color(rarity)

	if not is_driver_unlocked(driver_id):
		unlocked_drivers.append(driver_id)
		driver_mastery_levels[driver_id] = 1
		outcome["result"] = "unlocked"
		outcome["mastery_level"] = 1
		if not silent:
			EventBus.notification_pushed.emit("Yeni pilot açıldı: %s (%s)" % [String(driver["name"]), GameConstants.get_rarity_name(rarity)], color)
		EventBus.driver_unlocked.emit(driver_id, false)
	else:
		outcome["is_duplicate"] = true
		var mastery: int = get_driver_mastery(driver_id)
		if mastery < DriverDatabase.MASTERY_MAX:
			mastery += 1
			driver_mastery_levels[driver_id] = mastery
			outcome["result"] = "mastery_up"
			outcome["mastery_level"] = mastery
			if not silent:
				EventBus.notification_pushed.emit("%s ustalığı yükseldi: Sv. %d / %d" % [String(driver["name"]), mastery, DriverDatabase.MASTERY_MAX], color)
		else:
			var coins_awarded: int = DriverDatabase.get_duplicate_compensation(rarity)
			coins += coins_awarded
			outcome["result"] = "compensated"
			outcome["mastery_level"] = mastery
			outcome["coins_awarded"] = coins_awarded
			if not silent:
				EventBus.notification_pushed.emit("%s zaten maksimum ustalıkta: +%s Para tazminat" % [String(driver["name"]), UiKit.format_number(coins_awarded)], UiKit.COLOR_PLAYER)
			EventBus.currencies_changed.emit(coins, diamonds)
		EventBus.driver_unlocked.emit(driver_id, true)

	EventBus.drivers_updated.emit()
	if driver_id == active_driver_id:
		EventBus.garage_updated.emit()   # aktif pilot ustalığı araç statlarını değiştirir
	EventBus.state_changed.emit()
	return outcome


## Yalnızca açık pilotu aktif yapar.
func select_driver(driver_id: String) -> bool:
	if not is_driver_unlocked(driver_id) or driver_id == active_driver_id:
		return false
	active_driver_id = driver_id
	var driver: Dictionary = DriverDatabase.get_driver_by_id(driver_id)
	var rarity: int = int(driver.get("rarity", 0))
	EventBus.notification_pushed.emit("Aktif pilot: %s — %s" % [String(driver["name"]), String(driver.get("special_name", ""))],
		GameConstants.get_rarity_color(rarity))
	EventBus.driver_selected.emit(driver_id)
	EventBus.drivers_updated.emit()
	EventBus.garage_updated.emit()   # pilot bonusları garaj barlarını ve PR'ı değiştirir
	EventBus.state_changed.emit()
	return true


## Aktif pilotun tam kaydı (+ mastery_level, effective_pr).
func get_active_driver_data() -> Dictionary:
	var driver: Dictionary = DriverDatabase.get_driver_by_id(active_driver_id)
	if driver.is_empty():
		driver = DriverDatabase.get_driver_by_id(GameConstants.STARTER_DRIVER_ID)
	var mastery: int = get_driver_mastery(String(driver.get("id", "")))
	driver["mastery_level"] = mastery
	driver["effective_pr"] = DriverDatabase.get_driver_pr(String(driver.get("id", "")), mastery)
	return driver


## Aktif pilotun ustalığa göre etkili bonusları.
func get_active_driver_bonuses() -> Dictionary:
	return DriverDatabase.get_driver_effective_bonuses(active_driver_id, get_driver_mastery(active_driver_id))


func set_use_driver_livery(enabled: bool) -> void:
	if use_driver_livery == enabled:
		return
	use_driver_livery = enabled
	EventBus.drivers_updated.emit()
	EventBus.state_changed.emit()


## Görsel paket 3: oyuncu araç tasarımını değiştirir (Tasarım Stüdyosu). Saf görseldir; statlara etkisi yoktur.
## new_design: CarDesignDatabase.sanitize_car_design biçimi (eksik alanlar varsayılan).
func set_car_design(new_design: Dictionary) -> void:
	car_design = CarDesignDatabase.sanitize_car_design(new_design)
	request_deferred_save()
	EventBus.state_changed.emit()


## Envanter + takılı parçalar arasında birleştirilebilecek çift sayısı.
func count_mergeable_pairs() -> int:
	var groups: Dictionary = {}
	var all_parts: Array[Dictionary] = []
	for part_type: int in equipped_parts.keys():
		var equipped: Dictionary = get_equipped_part(part_type)
		if not equipped.is_empty():
			all_parts.append(equipped)
	all_parts.append_array(part_inventory)

	for part: Dictionary in all_parts:
		var level: int = int(part.get("level", 0))
		if level >= GameConstants.MAX_PART_LEVEL:
			continue
		var key: String = "%d:%d" % [PartManager.get_part_type(part), level]
		groups[key] = int(groups.get(key, 0)) + 1

	var pairs: int = 0
	for key: String in groups.keys():
		pairs += int(floor(float(groups[key]) / float(GameConstants.MERGE_REQUIRED_COUNT)))
	return pairs


# ==============================================================================
# GARAJ & BİRLEŞTİRME (Aşama 6)
# ==============================================================================
## Envantere yeni parça ekler ve onu döndürür.
func add_part_to_inventory(part_type: int, level: int = 1, rarity: int = 0) -> Dictionary:
	var part: Dictionary = PartManager.create_part(part_type, level, rarity)
	part_inventory.append(part)
	EventBus.garage_updated.emit()
	EventBus.state_changed.emit()
	return part


## Takılı parçalarda ve envanterde arar. Dönen sözlük canlı referanstır (kopya değil).
func find_part_by_uid(uid: String) -> Dictionary:
	if uid.is_empty():
		return {}
	for part_type: int in equipped_parts.keys():
		var equipped: Dictionary = get_equipped_part(part_type)
		if String(equipped.get("uid", "")) == uid:
			return equipped
	var index: int = _find_inventory_index(uid)
	if index >= 0:
		return part_inventory[index]
	return {}


func is_part_equipped(uid: String) -> bool:
	if uid.is_empty():
		return false
	for part_type: int in equipped_parts.keys():
		if String(get_equipped_part(part_type).get("uid", "")) == uid:
			return true
	return false


## Envanterdeki parçayı takar; aynı türdeki eski takılı parça envantere iner.
func equip_part(inventory_uid: String) -> bool:
	var index: int = _find_inventory_index(inventory_uid)
	if index < 0:
		return false
	var part: Dictionary = part_inventory[index]
	var part_type: int = PartManager.get_part_type(part)
	var previous: Dictionary = get_equipped_part(part_type)
	part_inventory.remove_at(index)
	equipped_parts[part_type] = part
	if not previous.is_empty():
		part_inventory.append(previous)
	EventBus.notification_pushed.emit("%s takıldı: %s Sv. %d" % [
		PartManager.get_part_type_name(part_type), GameConstants.get_rarity_name(int(part.get("rarity", 0))), int(part.get("level", 1))],
		GameConstants.get_rarity_color(int(part.get("rarity", 0))))
	EventBus.part_equipped.emit(part)
	EventBus.garage_updated.emit()
	EventBus.state_changed.emit()
	return true


## Hedefle (takılı veya envanterde) birleştirilebilecek envanter parçaları.
## Düşük nadirlikli adaylar önce gelir (sonuç zaten en yüksek nadirliği korur).
func get_merge_candidates(target_uid: String) -> Array[Dictionary]:
	var candidates: Array[Dictionary] = []
	var target: Dictionary = find_part_by_uid(target_uid)
	if target.is_empty():
		return candidates
	for part: Dictionary in part_inventory:
		if String(part.get("uid", "")) == target_uid:
			continue
		if PartManager.can_merge(target, part):
			candidates.append(part)
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("rarity", 0)) < int(b.get("rarity", 0)))
	return candidates


## primary (takılı veya envanterde) + donor (yalnızca envanterde) -> primary seviye +1, nadirlik = max.
## primary sözlüğü YERİNDE güncellenir: takılıysa equipped_parts referansı bozulmaz, uid değişmez.
## Donor envanterden silinir. Başarılıysa yükseltilmiş parçanın kopyasını, değilse boş sözlük döndürür.
func merge_parts(primary_uid: String, donor_uid: String) -> Dictionary:
	var merged: Dictionary = _merge_internal(primary_uid, donor_uid)
	if merged.is_empty():
		return {}
	var rarity: int = int(merged.get("rarity", 0))
	EventBus.notification_pushed.emit("Birleştirme başarılı: %s Sv. %d (%s)" % [
		PartManager.get_part_type_name(PartManager.get_part_type(merged)), int(merged.get("level", 1)), GameConstants.get_rarity_name(rarity)],
		GameConstants.get_rarity_color(rarity))
	EventBus.part_merged.emit(merged)
	EventBus.garage_updated.emit()
	EventBus.state_changed.emit()
	record_mission_progress("parts_merged", 1)
	return merged


## Envanterdeki AYNI TÜR + AYNI SEVİYE + AYNI NADİRLİK çiftlerini para yettikçe birleştirir.
## Takılı parçalara ve farklı nadirlikteki parçalara dokunmaz. Yapılan birleştirme sayısını döndürür.
func auto_merge_identical_parts() -> int:
	var merges: int = 0
	var insufficient_coins: bool = false
	var progress: bool = true
	while progress:
		progress = false
		var groups: Dictionary = {}
		for part: Dictionary in part_inventory:
			var level: int = int(part.get("level", 1))
			if level >= GameConstants.MAX_PART_LEVEL:
				continue
			var key: String = "%d:%d:%d" % [PartManager.get_part_type(part), level, int(part.get("rarity", 0))]
			if not groups.has(key):
				groups[key] = []
			(groups[key] as Array).append(String(part.get("uid", "")))
		# En düşük seviyeden başla: ucuz birleştirmeler yeni üst seviye çiftleri doğurabilir.
		var keys: Array = groups.keys()
		keys.sort_custom(func(a: Variant, b: Variant) -> bool:
			return int(String(a).get_slice(":", 1)) < int(String(b).get_slice(":", 1)))
		for key: Variant in keys:
			var uids: Array = groups[key]
			if uids.size() < 2:
				continue
			var level: int = int(String(key).get_slice(":", 1))
			if coins < PartManager.get_merge_cost(level):
				insufficient_coins = true
				continue
			var merged: Dictionary = _merge_internal(String(uids[0]), String(uids[1]))
			if not merged.is_empty():
				merges += 1
				progress = true
				EventBus.part_merged.emit(merged)
				break   # envanter değişti; grupları yeniden hesapla

	if merges > 0:
		record_mission_progress("parts_merged", merges)
		EventBus.notification_pushed.emit("Oto-birleştirme: %d birleştirme yapıldı." % merges, UiKit.COLOR_SUCCESS)
		EventBus.garage_updated.emit()
		EventBus.state_changed.emit()
	elif insufficient_coins:
		EventBus.notification_pushed.emit("Oto-birleştirme için yeterli Para yok.", UiKit.COLOR_BRAKE)
	else:
		EventBus.notification_pushed.emit("Birleştirilecek aynı tür + seviye + nadirlikte çift yok.", UiKit.COLOR_TEXT_DIM)
	return merges


## Takılı olmayan envanter parçasını satar.
func sell_part(inventory_uid: String) -> bool:
	if is_part_equipped(inventory_uid):
		return false
	var index: int = _find_inventory_index(inventory_uid)
	if index < 0:
		return false
	var part: Dictionary = part_inventory[index]
	var value: int = PartManager.get_sell_value(part)
	part_inventory.remove_at(index)
	coins += value
	EventBus.notification_pushed.emit("%s satıldı: +%s Para" % [PartManager.get_part_type_name(PartManager.get_part_type(part)), UiKit.format_number(value)], UiKit.COLOR_PLAYER)
	EventBus.currencies_changed.emit(coins, diamonds)
	EventBus.garage_updated.emit()
	EventBus.state_changed.emit()
	return true


# ==============================================================================
# MAĞAZA & SANDIKLAR (Aşama 8) — garanti / pity sayacı YOK
# ==============================================================================
func get_total_owned_crates() -> int:
	var total: int = 0
	for crate_id: Variant in owned_crates.keys():
		total += maxi(int(owned_crates[crate_id]), 0)
	return total


func get_owned_crate_count(crate_id: String) -> int:
	return maxi(int(owned_crates.get(crate_id, 0)), 0)


func add_owned_crate(crate_id: String, amount: int = 1) -> void:
	if not CrateManager.has_crate(crate_id) or amount <= 0:
		return
	owned_crates[crate_id] = get_owned_crate_count(crate_id) + amount
	EventBus.crates_updated.emit()
	EventBus.state_changed.emit()


## Ücretsiz (sahip olunan) kutulardan count adet açar. İşlenmiş ödül listesini döndürür.
func open_owned_crates(crate_id: String, count: int = 1) -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	var available: int = get_owned_crate_count(crate_id)
	var to_open: int = mini(maxi(count, 1), available)
	if to_open <= 0 or not CrateManager.has_crate(crate_id):
		return results
	owned_crates[crate_id] = available - to_open
	if int(owned_crates[crate_id]) <= 0:
		owned_crates.erase(crate_id)
	for _i: int in range(to_open):
		results.append(_grant_crate_reward(CrateManager.roll_crate_reward(crate_id, vip_level)))
	_emit_crate_results(crate_id, results)
	return results


## Kutu satın alır ve hemen açar. 5'li alımda %10 indirim. Para/Elmas kontrolü yapar.
## Dönen: {success, message, crate_id, count, cost, currency, results: Array[Dictionary]}
func buy_and_open_crates(crate_id: String, count: int = 1) -> Dictionary:
	var outcome: Dictionary = {"success": false, "message": "", "crate_id": crate_id, "count": count, "cost": 0, "currency": "coins", "results": []}
	var crate: Dictionary = CrateManager.get_crate_by_id(crate_id)
	if crate.is_empty() or count <= 0:
		outcome["message"] = "Geçersiz kutu."
		return outcome
	var cost: int = CrateManager.get_bulk_price(crate_id, count)
	var currency: String = String(crate["currency"])
	outcome["cost"] = cost
	outcome["currency"] = currency
	var balance: int = diamonds if currency == "diamonds" else coins
	if balance < cost:
		outcome["message"] = "Yetersiz %s: %s gerekli, %s var." % [CrateManager.get_currency_name(currency), UiKit.format_number(cost), UiKit.format_number(balance)]
		EventBus.notification_pushed.emit(String(outcome["message"]), UiKit.COLOR_BRAKE)
		return outcome
	if currency == "diamonds":
		diamonds -= cost
	else:
		coins -= cost
	var results: Array[Dictionary] = []
	for _i: int in range(count):
		results.append(_grant_crate_reward(CrateManager.roll_crate_reward(crate_id, vip_level)))
	outcome["success"] = true
	outcome["results"] = results
	EventBus.currencies_changed.emit(coins, diamonds)
	_emit_crate_results(crate_id, results)
	return outcome


func can_afford_crates(crate_id: String, count: int = 1) -> bool:
	var crate: Dictionary = CrateManager.get_crate_by_id(crate_id)
	if crate.is_empty():
		return false
	var cost: int = CrateManager.get_bulk_price(crate_id, count)
	return (diamonds if String(crate["currency"]) == "diamonds" else coins) >= cost


## Yarış sonu ödüllerini işler: total_coins, diamonds ve crates_earned (ücretsiz kutu envanterine).
func apply_race_rewards(rewards: Dictionary) -> void:
	coins = maxi(coins + int(rewards.get("total_coins", 0)), 0)
	diamonds = maxi(diamonds + int(rewards.get("diamonds", 0)), 0)
	var crates: Array = rewards.get("crates_earned", [])
	for crate_id: Variant in crates:
		if CrateManager.has_crate(String(crate_id)):
			owned_crates[String(crate_id)] = get_owned_crate_count(String(crate_id)) + 1
	EventBus.currencies_changed.emit(coins, diamonds)
	EventBus.crates_updated.emit()
	EventBus.race_rewards_claimed.emit(rewards)
	EventBus.state_changed.emit()


## Çekilen ödülü oyuncuya işler (toast göstermeden) ve arayüz için zenginleştirir.
## Parça: {..., part: Dictionary (envantere eklenen, uid dahil)}
## Pilot: {..., outcome: unlock_or_upgrade_driver sonucu (result, mastery_level, coins_awarded)}
func _grant_crate_reward(reward: Dictionary) -> Dictionary:
	var result: Dictionary = reward.duplicate(true)
	if String(reward.get("kind", "")) == "part":
		var part: Dictionary = PartManager.create_part(int(reward["part_type"]), int(reward["level"]), int(reward["rarity"]))
		part_inventory.append(part)
		result["part"] = part.duplicate()
	elif String(reward.get("kind", "")) == "driver" and not String(reward.get("driver_id", "")).is_empty():
		result["outcome"] = unlock_or_upgrade_driver(String(reward["driver_id"]), true)
	return result


func _emit_crate_results(crate_id: String, results: Array[Dictionary]) -> void:
	EventBus.crate_opened.emit(crate_id, results)
	EventBus.crates_updated.emit()
	EventBus.garage_updated.emit()
	EventBus.drivers_updated.emit()
	EventBus.state_changed.emit()
	record_mission_progress("crates_opened", results.size())


# ==============================================================================
# YARIŞ BAŞLATMA / SONUÇ
# ==============================================================================
func set_pending_race(config: Dictionary) -> void:
	pending_race_config = config.duplicate(true)


func get_pending_race() -> Dictionary:
	return pending_race_config.duplicate(true)


func clear_pending_race() -> void:
	pending_race_config = {}


## Yarış sonucu kariyer istatistiklerine işlenir (ödüller sonraki aşamalarda).
func record_race_result(finish_position: int, overtakes: int) -> void:
	career_stats["total_races"] = int(career_stats.get("total_races", 0)) + 1
	if finish_position == 1:
		career_stats["wins"] = int(career_stats.get("wins", 0)) + 1
	if finish_position >= 1 and finish_position <= 3:
		career_stats["podiums"] = int(career_stats.get("podiums", 0)) + 1
	career_stats["total_overtakes"] = int(career_stats.get("total_overtakes", 0)) + maxi(overtakes, 0)
	EventBus.state_changed.emit()


# ==============================================================================
# GP SEZONU & YARIŞ ORTASI KAYIT (Aşama 13)
# ==============================================================================
## Sezon yoksa (veya eski boş şablonsa) 1. sezonu oluşturur.
func ensure_gp_season_initialized() -> void:
	if gp_season_state.is_empty() or not bool(gp_season_state.get("active", false)) or (gp_season_state.get("calendar", []) as Array).is_empty():
		gp_season_state = GPSeasonManager.create_new_season(maxi(int(gp_season_state.get("season_index", 0)), 1), player_name, get_active_driver_data())
		EventBus.gp_season_updated.emit()


func make_gp_season_race_config() -> Dictionary:
	ensure_gp_season_initialized()
	var round_data: Dictionary = GPSeasonManager.get_current_round(gp_season_state)
	return {"mode": "grand_prix", "race_type": "gp_season", "track_id": String(round_data.get("track_id", "random")),
		"car_count": 22, "total_laps": -1, "season_round": int(gp_season_state.get("round_index", 0))}


## Sezon yarışı sonucu. sorted_results: [{key, name, short_name, team, color, position, dnf}].
func record_gp_season_result(round_index: int, sorted_results: Array, fastest_lap_key: String) -> Dictionary:
	ensure_gp_season_initialized()
	var calendar: Array = gp_season_state.get("calendar", [])
	if round_index < 0 or round_index >= calendar.size() or bool((calendar[round_index] as Dictionary).get("completed", false)):
		return {}
	var summary: Dictionary = GPSeasonManager.record_round_result(gp_season_state, round_index, sorted_results, fastest_lap_key)
	summary["championship_rank"] = GPSeasonManager.get_player_rank(gp_season_state)
	EventBus.gp_season_updated.emit()
	EventBus.state_changed.emit()
	return summary


func can_claim_gp_season_rewards() -> bool:
	return GPSeasonManager.is_season_finished(gp_season_state) and not bool(gp_season_state.get("rewards_claimed", false))


func claim_gp_season_rewards() -> Dictionary:
	if not can_claim_gp_season_rewards():
		return {}
	var rewards: Dictionary = GPSeasonManager.get_season_championship_rewards(GPSeasonManager.get_player_rank(gp_season_state))
	coins += int(rewards.get("coins", 0))
	diamonds += int(rewards.get("diamonds", 0))
	var crates: Dictionary = rewards.get("crates", {})
	for crate_id: String in crates.keys():
		if CrateManager.has_crate(crate_id):
			owned_crates[crate_id] = get_owned_crate_count(crate_id) + int(crates[crate_id])
	gp_season_state["rewards_claimed"] = true
	EventBus.currencies_changed.emit(coins, diamonds)
	EventBus.crates_updated.emit()
	EventBus.gp_season_updated.emit()
	EventBus.state_changed.emit()
	return rewards


func start_new_gp_season() -> void:
	var next_index: int = int(gp_season_state.get("season_index", 0)) + 1
	gp_season_state = GPSeasonManager.create_new_season(next_index, player_name, get_active_driver_data())
	EventBus.gp_season_updated.emit()
	EventBus.state_changed.emit()


## Yarış ortası GP kaydı (saf Dictionary): config, araç snapshot'ları, yarış kontrol, kartlar, süreler.
func save_mid_race_gp(snapshot: Dictionary) -> void:
	saved_mid_race_gp = snapshot.duplicate(true)
	save_now()
	EventBus.state_changed.emit()


func get_saved_mid_race_gp() -> Dictionary:
	return saved_mid_race_gp.duplicate(true)


func has_saved_mid_race_gp() -> bool:
	return not saved_mid_race_gp.is_empty()


func clear_saved_mid_race_gp() -> void:
	if saved_mid_race_gp.is_empty():
		return
	saved_mid_race_gp = {}
	EventBus.state_changed.emit()


## Kayıtlı GP'yi kaldığı yerden başlatır.
func resume_saved_mid_race_gp() -> void:
	if saved_mid_race_gp.is_empty():
		return
	var config: Dictionary = (saved_mid_race_gp.get("race_config", {}) as Dictionary).duplicate(true)
	config["resume_mid_race"] = true
	launch_race(config)


# ==============================================================================
# GÖREVLER (Aşama 10)
# ==============================================================================
## Tarih / hafta / VIP yuvalarını senkronize eder (görev ekranı açılırken ve yarış öncesi çağrılır).
func ensure_missions_synced() -> void:
	if missions.is_empty():
		missions = MissionManager.create_initial_missions_state(get_vip_bonuses())
		EventBus.missions_updated.emit()
		return
	if MissionManager.sync_with_date_and_vip(missions, get_vip_bonuses()):
		EventBus.missions_updated.emit()


## Görev ilerlemesi kaydeder; yeni tamamlananlar için sinyal + bildirim yayar.
func record_mission_progress(metric: String, amount: int = 1, is_absolute_max: bool = false) -> Array[Dictionary]:
	if not mission_progress_enabled:
		return [] as Array[Dictionary]
	ensure_missions_synced()
	var completed: Array[Dictionary] = MissionManager.record_progress(missions, metric, amount, is_absolute_max)
	for mission: Dictionary in completed:
		EventBus.mission_completed.emit(mission)
		EventBus.notification_pushed.emit("★ Görev tamamlandı: %s" % String(mission.get("title", "")), MissionDatabase.get_mission_color(mission))
	EventBus.missions_updated.emit()
	return completed


## Görev ödülünü verir (Para, Elmas, ücretsiz kutular). Dönen: ödül sözlüğü (veya {}).
func claim_mission_reward(category: String, mission_uid: String) -> Dictionary:
	var mission: Dictionary = MissionManager.find_mission(missions, category, mission_uid)
	if mission.is_empty() or not bool(mission.get("completed", false)) or bool(mission.get("claimed", false)):
		return {}
	var rewards: Dictionary = mission.get("rewards", {})
	_grant_mission_rewards(rewards)
	mission["claimed"] = true
	EventBus.notification_pushed.emit("Ödül alındı: %s  (%s)" % [String(mission.get("title", "")), MissionDatabase.format_rewards(rewards)], UiKit.COLOR_SUCCESS)
	EventBus.mission_claimed.emit(mission, rewards)
	EventBus.missions_updated.emit()
	EventBus.state_changed.emit()
	return rewards


## Günlük (3 görev) / Haftalık (4 görev) bonus sandığı.
func claim_milestone_bonus(category: String) -> Dictionary:
	if not MissionManager.is_milestone_ready(missions, category):
		return {}
	var config: Dictionary = MissionDatabase.get_milestone_config(category)
	var rewards: Dictionary = config.get("rewards", {})
	_grant_mission_rewards(rewards)
	missions["%s_bonus_claimed" % category] = true
	EventBus.notification_pushed.emit("%s alındı! %s" % [String(config.get("title", "Bonus")), MissionDatabase.format_rewards(rewards)], UiKit.COLOR_PLAYER)
	EventBus.mission_claimed.emit({"title": String(config.get("title", "")), "category": category}, rewards)
	EventBus.missions_updated.emit()
	EventBus.state_changed.emit()
	return rewards


## Tüm tamamlanmış görevleri ve hazır bonusları toplar. Dönen: alınan ödül sayısı.
func claim_all_ready_missions() -> int:
	var claimed: int = 0
	for category: String in MissionManager.CATEGORIES:
		for value: Variant in (missions.get(category, []) as Array).duplicate():
			var mission: Dictionary = value
			if bool(mission.get("completed", false)) and not bool(mission.get("claimed", false)):
				if not claim_mission_reward(category, String(mission["uid"])).is_empty():
					claimed += 1
	for category: String in ["daily", "weekly"]:
		if not claim_milestone_bonus(category).is_empty():
			claimed += 1
	return claimed


## Sponsor sözleşmesini değiştirir. is_free_after_claim: ödülü alınmış yuvayı ücretsiz yeniler;
## aksi halde günlük yenileme hakkı (2) harcanır.
func reroll_or_replace_sponsor(mission_uid: String, is_free_after_claim: bool = false) -> bool:
	var mission: Dictionary = MissionManager.find_mission(missions, "sponsor", mission_uid)
	if mission.is_empty():
		return false
	if is_free_after_claim:
		if not bool(mission.get("claimed", false)):
			return false
	else:
		if bool(mission.get("completed", false)):
			return false
		if int(missions.get("sponsor_refreshes_left", 0)) <= 0:
			EventBus.notification_pushed.emit("Bugünkü sponsor yenileme hakkın bitti (yarın 2 hak yenilenir).", UiKit.COLOR_BRAKE)
			return false
		missions["sponsor_refreshes_left"] = int(missions["sponsor_refreshes_left"]) - 1
	var fresh: Dictionary = MissionManager.replace_sponsor_mission(missions, mission_uid)
	if fresh.is_empty():
		return false
	EventBus.notification_pushed.emit("Yeni sponsor sözleşmesi: %s" % String(fresh.get("title", "")), MissionDatabase.get_mission_color(fresh))
	EventBus.missions_updated.emit()
	EventBus.state_changed.emit()
	return true


func get_claimable_mission_count() -> int:
	return MissionManager.count_claimable(missions)


func dev_complete_all_missions() -> void:
	ensure_missions_synced()
	for category: String in MissionManager.CATEGORIES:
		for value: Variant in missions.get(category, []):
			var mission: Dictionary = value
			if not bool(mission.get("completed", false)):
				mission["progress"] = int(mission.get("target", 1))
				mission["completed"] = true
				EventBus.mission_completed.emit(mission)
	EventBus.missions_updated.emit()
	EventBus.state_changed.emit()


func dev_reset_all_missions() -> void:
	missions = MissionManager.create_initial_missions_state(get_vip_bonuses())
	EventBus.missions_updated.emit()
	EventBus.state_changed.emit()


func _grant_mission_rewards(rewards: Dictionary) -> void:
	coins += int(rewards.get("coins", 0))
	diamonds += int(rewards.get("diamonds", 0))
	for crate_id: Variant in rewards.get("crates", []):
		if CrateManager.has_crate(String(crate_id)):
			owned_crates[String(crate_id)] = get_owned_crate_count(String(crate_id)) + 1
	EventBus.currencies_changed.emit(coins, diamonds)
	EventBus.crates_updated.emit()


# ==============================================================================
# GELİŞTİRİCİ YARDIMCILARI (F12 Hile Paneli kullanır)
# (Önceden Garaj test şeridindeydi; Aşama 9 ile yalnızca Geliştirici Panelinden çağrılır.)
# ==============================================================================
## Rastgele tür + nadirlikte parçalar ekler. Seviye 1 ile en yüksek takılı seviye arasında
## rastgele seçilir; böylece mevcut ilerlemeyi beslemek ve Sv.13'e kadar test etmek mümkündür.
func debug_add_random_parts(count: int = 6) -> Array[Dictionary]:
	var added: Array[Dictionary] = []
	var max_level: int = 1
	for part_type: int in equipped_parts.keys():
		max_level = maxi(max_level, int(get_equipped_part(part_type).get("level", 1)))
	var luck: float = float(get_vip_bonuses().get("rarity_luck_bonus", 0.0))
	var types: Array = GameConstants.PartType.values()
	for _i: int in range(count):
		var part_type: int = int(types[_rng.randi_range(0, types.size() - 1)])
		var level: int = _rng.randi_range(1, mini(max_level, GameConstants.MAX_PART_LEVEL - 1))
		var rarity: int = GameConstants.roll_rarity(luck, _rng)
		var part: Dictionary = PartManager.create_part(part_type, level, rarity)
		part_inventory.append(part)
		added.append(part)
	EventBus.notification_pushed.emit("Test: %d rastgele parça eklendi." % count, UiKit.COLOR_SLIPSTREAM)
	EventBus.garage_updated.emit()
	EventBus.state_changed.emit()
	return added


func debug_add_coins(amount: int = 5000) -> void:
	add_coins(amount)
	EventBus.notification_pushed.emit("Test: +%s Para eklendi." % UiKit.format_number(amount), UiKit.COLOR_PLAYER)


# ==============================================================================
# GELİŞTİRİCİ PİLOT YARDIMCILARI (F12 Hile Paneli kullanır)
# (Önceden Pilotlar test şeridindeydi.)
# ==============================================================================
## Pilotu açar; zaten açıksa sandık kopyası gibi davranır (ustalık +1 / tazminat).
func debug_unlock_driver(driver_id: String) -> Dictionary:
	return unlock_or_upgrade_driver(driver_id)


## Kilitli pilotlardan rastgele birini açar (hepsi açıksa rastgele bir pilota kopya verir).
func debug_unlock_random_driver() -> Dictionary:
	var locked: Array[String] = []
	var all_ids: Array[String] = []
	for driver: Dictionary in DriverDatabase.DRIVERS:
		var driver_id: String = String(driver["id"])
		all_ids.append(driver_id)
		if not is_driver_unlocked(driver_id):
			locked.append(driver_id)
	var pool: Array[String] = locked if not locked.is_empty() else all_ids
	return unlock_or_upgrade_driver(pool[_rng.randi_range(0, pool.size() - 1)])


# ==============================================================================
# İÇ YARDIMCILAR
# ==============================================================================
func _find_inventory_index(uid: String) -> int:
	if uid.is_empty():
		return -1
	for i: int in range(part_inventory.size()):
		if String(part_inventory[i].get("uid", "")) == uid:
			return i
	return -1


## Sinyalsiz birleştirme çekirdeği (merge_parts ve auto_merge_identical_parts ortak kullanır).
func _merge_internal(primary_uid: String, donor_uid: String) -> Dictionary:
	if primary_uid.is_empty() or donor_uid.is_empty() or primary_uid == donor_uid:
		return {}
	# Donor takılı olamaz ve envanterde olmalıdır.
	if is_part_equipped(donor_uid):
		return {}
	var donor_index: int = _find_inventory_index(donor_uid)
	if donor_index < 0:
		return {}
	var primary: Dictionary = find_part_by_uid(primary_uid)
	if primary.is_empty():
		return {}
	var donor: Dictionary = part_inventory[donor_index]
	if not PartManager.can_merge(primary, donor):
		return {}
	var cost: int = PartManager.get_merge_cost(int(primary.get("level", 1)))
	if coins < cost:
		EventBus.notification_pushed.emit("Yetersiz Para: birleştirme %s Para gerektirir." % UiKit.format_number(cost), UiKit.COLOR_BRAKE)
		return {}

	coins -= cost
	EventBus.currencies_changed.emit(coins, diamonds)
	# primary YERİNDE güncellenir (takılıysa equipped_parts aynı sözlüğü göstermeye devam eder).
	primary["level"] = GameConstants.get_merge_result_level(int(primary.get("level", 1)))
	primary["rarity"] = GameConstants.get_merge_result_rarity(int(primary.get("rarity", 0)), int(donor.get("rarity", 0)))
	# Donor envanterden silinir; dizin değişmiş olabileceği için uid ile tekrar bulunur.
	var current_donor_index: int = _find_inventory_index(donor_uid)
	if current_donor_index >= 0:
		part_inventory.remove_at(current_donor_index)
	return primary.duplicate()


func _emit_currency_change() -> void:
	EventBus.currencies_changed.emit(coins, diamonds)
	EventBus.state_changed.emit()


# ==============================================================================
# KALICI KAYIT, EKRAN AYARLARI, ÇIKIŞ (Aşama 15)
# ==============================================================================
## Uygulama kapanırken (pencere X) kaydet ve çık.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_now()
		get_tree().quit()


func _process(delta: float) -> void:
	if _save_timer > 0.0:
		_save_timer -= delta
		if _save_timer <= 0.0:
			save_now()
	if _fps_label != null and _fps_label.visible:
		_fps_label.text = "%d FPS" % Engine.get_frames_per_second()


## Kritik işlemlerden sonra hemen diske yazar.
func save_now() -> bool:
	_save_timer = 0.0
	if not autosave_enabled:
		return false
	var ok: bool = SaveManager.save_data(export_save_dictionary())
	if ok:
		last_saved_time_text = Time.get_time_string_from_system()
	return ok


## Sık değişen ilerleme (state_changed) için 1.5 sn gecikmeli tek kayıt.
func request_deferred_save() -> void:
	if autosave_enabled and _save_timer <= 0.0:
		_save_timer = SAVE_DEBOUNCE_SEC


func load_game_from_disk() -> bool:
	var result: Dictionary = SaveManager.load_data()
	var data: Dictionary = result.get("data", {})
	if data.is_empty():
		return false
	apply_save_dictionary(data)
	last_saved_time_text = String(result.get("saved_at", ""))
	print("[Kayıt] Profil yüklendi (%s) — %s" % [String(result.get("source", "")), SaveManager.get_global_save_path()])
	return true


## Tüm kalıcı oyuncu verisi (saf Dictionary / Array).
func export_save_dictionary() -> Dictionary:
	var equipped: Dictionary = {}
	for part_type: Variant in equipped_parts.keys():
		equipped[str(part_type)] = (equipped_parts[part_type] as Dictionary).duplicate(true)
	var inventory: Array = []
	for part: Dictionary in part_inventory:
		inventory.append(part.duplicate(true))
	return {
		"player_name": player_name,
		"trophies": trophies,
		"career_stage": career_stage,
		"highest_career_stage_cleared": highest_career_stage_cleared,
		"highest_league_reached": highest_league_reached,
		"claimed_league_rewards": Array(claimed_league_rewards),
		"last_track_id": last_track_id,
		"vip_level": vip_level,
		"dev_mode_unlocked": dev_mode_unlocked,
		"progress_intro_seen": progress_intro_seen,
		"tutorial_completed": tutorial_completed,
		"time_trial_records": time_trial_records.duplicate(true),
		"vip_last_claim_date": vip_last_claim_date,
		"coins": coins,
		"diamonds": diamonds,
		"equipped_parts": equipped,
		"part_inventory": inventory,
		"unlocked_drivers": Array(unlocked_drivers),
		"driver_mastery_levels": driver_mastery_levels.duplicate(true),
		"active_driver_id": active_driver_id,
		"use_driver_livery": use_driver_livery,
		"car_design": car_design.duplicate(true),
		"owned_crates": owned_crates.duplicate(true),
		"missions": missions.duplicate(true),
		"gp_season_state": gp_season_state.duplicate(true),
		"saved_mid_race_gp": saved_mid_race_gp.duplicate(true),
		"career_stats": career_stats.duplicate(true),
		"audio_settings": audio_settings.duplicate(true),
		"display_settings": display_settings.duplicate(true),
	}


## Kaydı uygular: önce varsayılanlar, sonra temizlenmiş alanlar. Bozuk alanlar varsayılanda kalır.
func apply_save_dictionary(data: Dictionary) -> void:
	reset_to_defaults(false)
	player_name = SaveManager.sanitize_string(data.get("player_name", player_name), DEFAULT_PLAYER_NAME).substr(0, 24)
	if player_name.strip_edges().is_empty():
		player_name = DEFAULT_PLAYER_NAME
	trophies = SaveManager.sanitize_int(data.get("trophies", 0), 0, 0)
	highest_career_stage_cleared = SaveManager.sanitize_int(data.get("highest_career_stage_cleared", 0), 0, 0, CareerDatabase.TOTAL_STAGES)
	career_stage = SaveManager.sanitize_int(data.get("career_stage", 1), 1, 1, CareerDatabase.TOTAL_STAGES)
	highest_league_reached = SaveManager.sanitize_int(data.get("highest_league_reached", 0), 0, 0, GameConstants.LEAGUES.size() - 1)
	claimed_league_rewards.assign(SaveManager.sanitize_int_array(data.get("claimed_league_rewards", [])))
	last_track_id = SaveManager.sanitize_string(data.get("last_track_id", ""), "")
	vip_level = SaveManager.sanitize_int(data.get("vip_level", 0), 0, 0, GameConstants.MAX_VIP_LEVEL)
	dev_mode_unlocked = SaveManager.sanitize_bool(data.get("dev_mode_unlocked", false), false)
	progress_intro_seen = SaveManager.sanitize_bool(data.get("progress_intro_seen", false), false)
	tutorial_completed = SaveManager.sanitize_bool(data.get("tutorial_completed", false), false)
	time_trial_records = _sanitize_time_trial_records(data.get("time_trial_records", {}))
	vip_last_claim_date = SaveManager.sanitize_string(data.get("vip_last_claim_date", ""), "")
	coins = SaveManager.sanitize_int(data.get("coins", STARTING_COINS), STARTING_COINS, 0)
	diamonds = SaveManager.sanitize_int(data.get("diamonds", STARTING_DIAMONDS), STARTING_DIAMONDS, 0)

	# Parçalar: her türden tam 1 takılı parça; eksik tür varsayılan Sv.1 Sıradan kalır. uid çakışması önlenir.
	var all_parts: Array = []
	var loaded_equipped: Dictionary = SaveManager.sanitize_int_keyed_dict(data.get("equipped_parts", {}))
	for part_type: int in GameConstants.PartType.values():
		var part: Dictionary = SaveManager.sanitize_part_dict(loaded_equipped.get(part_type, {}))
		if not part.is_empty() and int(part["part_type"]) == part_type:
			equipped_parts[part_type] = part
		all_parts.append(equipped_parts[part_type])
	if data.has("part_inventory") and data["part_inventory"] is Array:
		part_inventory.clear()
		var seen: Dictionary = {}
		for part_type: int in equipped_parts.keys():
			seen[String((equipped_parts[part_type] as Dictionary).get("uid", ""))] = true
		for value: Variant in data["part_inventory"]:
			var part: Dictionary = SaveManager.sanitize_part_dict(value)
			if part.is_empty() or seen.has(String(part["uid"])):
				continue
			seen[String(part["uid"])] = true
			part_inventory.append(part)
			all_parts.append(part)
	PartManager.sync_uid_counter(all_parts)

	# Pilotlar: yalnızca veritabanında olanlar; aktif pilot açık olmalı.
	var drivers: Array[String] = []
	for driver_id: String in SaveManager.sanitize_string_array(data.get("unlocked_drivers", [])):
		if not DriverDatabase.get_driver_by_id(driver_id).is_empty():
			drivers.append(driver_id)
	if not drivers.is_empty():
		unlocked_drivers.assign(drivers)
	if not unlocked_drivers.has(GameConstants.STARTER_DRIVER_ID):
		unlocked_drivers.append(GameConstants.STARTER_DRIVER_ID)
	var mastery: Dictionary = SaveManager.sanitize_string_int_dict(data.get("driver_mastery_levels", {}), 1, 5)
	for driver_id: String in unlocked_drivers:
		driver_mastery_levels[driver_id] = int(mastery.get(driver_id, driver_mastery_levels.get(driver_id, 1)))
	var active: String = SaveManager.sanitize_string(data.get("active_driver_id", ""), "")
	active_driver_id = active if unlocked_drivers.has(active) else GameConstants.STARTER_DRIVER_ID
	use_driver_livery = SaveManager.sanitize_bool(data.get("use_driver_livery", true), true)
	car_design = CarDesignDatabase.sanitize_car_design(data.get("car_design", {}))

	var crates: Dictionary = SaveManager.sanitize_string_int_dict(data.get("owned_crates", {}), 0, 9999)
	owned_crates = {}
	for crate_id: String in crates.keys():
		if CrateManager.has_crate(crate_id):
			owned_crates[crate_id] = int(crates[crate_id])

	var loaded_missions: Dictionary = SaveManager.sanitize_missions_state(data.get("missions", {}))
	if not loaded_missions.is_empty():
		missions = loaded_missions
	var season: Dictionary = SaveManager.sanitize_gp_season_state(data.get("gp_season_state", {}))
	if not season.is_empty():
		gp_season_state = season
	saved_mid_race_gp = SaveManager.sanitize_mid_race_gp(data.get("saved_mid_race_gp", {}))
	if data.get("career_stats", null) is Dictionary:
		for key: String in ["total_races", "wins", "podiums", "total_overtakes"]:
			career_stats[key] = SaveManager.sanitize_int((data["career_stats"] as Dictionary).get(key, 0), 0, 0)
	if data.get("audio_settings", null) is Dictionary:
		var audio: Dictionary = data["audio_settings"]
		for key: String in ["master", "engine", "sfx", "ui"]:
			audio_settings[key] = SaveManager.sanitize_float(audio.get(key, audio_settings[key]), float(audio_settings[key]), 0.0, 1.0)
		audio_settings["muted"] = SaveManager.sanitize_bool(audio.get("muted", false), false)
		audio_settings["crash_style"] = SaveManager.sanitize_int(audio.get("crash_style", 0), 0, 0, SfxSynth.CRASH_STYLE_NAMES.size() - 1)
	display_settings = DisplayManager.sanitize_settings(data.get("display_settings", {}))
	ensure_missions_synced()
	_emit_full_refresh()
	EventBus.garage_updated.emit()
	EventBus.drivers_updated.emit()
	EventBus.driver_selected.emit(active_driver_id)
	EventBus.crates_updated.emit()
	EventBus.dev_mode_changed.emit(dev_mode_unlocked)


func export_save_json_string() -> String:
	return SaveManager.serialize_to_json(export_save_dictionary())


## Panodan / metinden yedek yükler. Geçersizse false (mevcut profil korunur).
func import_save_json_string(text: String) -> bool:
	var data: Dictionary = SaveManager.parse_from_json(text)
	if data.is_empty() or not data.has("coins") or not data.has("equipped_parts"):
		return false
	apply_save_dictionary(data)
	save_now()
	EventBus.notification_pushed.emit("Yedek yüklendi ve kaydedildi.", Color(0.25, 0.92, 0.5))
	return true


## Tüm kaydı siler ve profili sıfırlar (ses / ekran ayarları korunur).
func wipe_save_and_reset() -> void:
	var keep_audio: Dictionary = audio_settings.duplicate(true)
	var keep_display: Dictionary = display_settings.duplicate(true)
	SaveManager.delete_saves()
	reset_to_defaults(false)
	audio_settings = keep_audio
	display_settings = keep_display
	_emit_full_refresh()
	EventBus.garage_updated.emit()
	EventBus.drivers_updated.emit()
	EventBus.driver_selected.emit(active_driver_id)
	EventBus.crates_updated.emit()
	EventBus.dev_mode_changed.emit(dev_mode_unlocked)
	save_now()
	EventBus.notification_pushed.emit("Tüm kayıt silindi, profil sıfırlandı.", Color(1.0, 0.45, 0.35))


func update_display_settings(changes: Dictionary) -> void:
	var merged: Dictionary = display_settings.duplicate(true)
	for key: Variant in changes.keys():
		merged[key] = changes[key]
	display_settings = DisplayManager.sanitize_settings(merged)
	apply_display_settings()
	save_now()


## Otomatik yarış çizgisi (yarışta L tuşu). Pencere ayarlarını yeniden uygulamadan kaydeder.
func is_auto_racing_line_enabled() -> bool:
	return bool(display_settings.get("auto_racing_line", false))


func set_auto_racing_line(enabled: bool) -> void:
	if is_auto_racing_line_enabled() == enabled:
		return
	display_settings["auto_racing_line"] = enabled
	save_now()


func apply_display_settings() -> void:
	DisplayManager.apply_display_settings(display_settings, get_window())
	if _fps_label != null:
		_fps_label.visible = bool(display_settings.get("show_fps", false))


func _build_fps_label() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 95
	add_child(layer)
	_fps_label = Label.new()
	_fps_label.position = Vector2(8.0, 4.0)
	_fps_label.add_theme_font_size_override("font_size", 13)
	_fps_label.add_theme_color_override("font_color", Color(0.4, 1.0, 0.5))
	_fps_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_fps_label.add_theme_constant_override("outline_size", 4)
	_fps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fps_label.visible = false
	layer.add_child(_fps_label)


func _emit_full_refresh() -> void:
	EventBus.currencies_changed.emit(coins, diamonds)
	EventBus.vip_changed.emit(vip_level)
	EventBus.state_changed.emit()


## project.godot içindeki Input Map okunamazsa eylemleri çalışma zamanında ekler.
func _ensure_input_actions() -> void:
	for action_name: String in GameConstants.INPUT_ACTIONS.keys():
		if InputMap.has_action(action_name):
			continue
		InputMap.add_action(action_name)
		var keys: Array = GameConstants.INPUT_ACTIONS[action_name]
		for key_code: int in keys:
			var key_event: InputEventKey = InputEventKey.new()
			key_event.physical_keycode = key_code as Key
			InputMap.action_add_event(action_name, key_event)


## Oyun arayüzü: "Nasıl İlerlerim" tanıtımı görüldü (ilk açılışta bir kez gösterilir).
func mark_progress_intro_seen() -> void:
	if progress_intro_seen:
		return
	progress_intro_seen = true
	save_now()


## Öğretici tamamlandı: ilk seferde ödül verir (+500 Para, +10 Elmas). Döndürür: ödül verildi mi.
const TUTORIAL_REWARD_COINS: int = 500
const TUTORIAL_REWARD_DIAMONDS: int = 10


func complete_tutorial() -> bool:
	mission_progress_enabled = true
	if tutorial_completed:
		save_now()
		return false
	tutorial_completed = true
	add_coins(TUTORIAL_REWARD_COINS)
	add_diamonds(TUTORIAL_REWARD_DIAMONDS)
	EventBus.state_changed.emit()
	save_now()
	return true


## Öğretici yarış ayarı (Red Bull Ring, oyuncu + 2 park edilmiş yardımcı araç, uzun tur sayısı; director bitirir).
func make_tutorial_race_config() -> Dictionary:
	return {"mode": "normal", "race_type": "tutorial", "track_id": "red_bull_ring", "car_count": 3, "total_laps": 30}


# ==============================================================================
# ZAMANA KARŞI (gamepad-hayalet dalı)
# ==============================================================================
## Zamana karşı yarış ayarı: tek araç, seçilen pist, sınırsız tur (oyuncu menüden çıkar).
func make_time_trial_race_config(track_id: String) -> Dictionary:
	return {"mode": "normal", "race_type": "time_trial", "track_id": track_id, "car_count": 1, "total_laps": 999}


## Pistteki en iyi zamana karşı turu (sn); yoksa 0.
func get_time_trial_best(track_id: String) -> float:
	var record: Variant = time_trial_records.get(track_id, null)
	if record is Dictionary:
		return float((record as Dictionary).get("time", 0.0))
	return 0.0


## Yeni tur rekorsa kaydeder. Döndürür: rekor kırıldı mı.
func submit_time_trial_lap(track_id: String, lap_time: float) -> bool:
	if lap_time <= 0.0 or track_id.is_empty():
		return false
	var best: float = get_time_trial_best(track_id)
	if best > 0.0 and lap_time >= best:
		return false
	time_trial_records[track_id] = {
		"time": lap_time,
		"date": int(Time.get_unix_time_from_system()),
		"driver": String(get_active_driver_data().get("id", "")),
	}
	save_now()
	return true


func _sanitize_time_trial_records(value: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not (value is Dictionary):
		return out
	for key: Variant in (value as Dictionary).keys():
		var entry: Variant = (value as Dictionary)[key]
		if not (entry is Dictionary):
			continue
		var time: float = SaveManager.sanitize_float((entry as Dictionary).get("time", 0.0), 0.0, 0.0, 3600.0)
		if time <= 0.0:
			continue
		out[String(key)] = {
			"time": time,
			"date": SaveManager.sanitize_int((entry as Dictionary).get("date", 0), 0, 0),
			"driver": SaveManager.sanitize_string((entry as Dictionary).get("driver", ""), ""),
		}
	return out
