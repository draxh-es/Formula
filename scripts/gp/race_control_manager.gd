class_name RaceControlManager
extends RefCounted
## F1 AutoRace PC — Yarış Kontrol: kazalar, Sarı Bayrak, VSC, Güvenlik Aracı, Kırmızı Bayrak (Aşama 13).
## Yalnızca Gerçek GP'de ve yalnızca AI araçlarında olay üretir. update() olay listesi döndürür;
## RaceManager bunları HUD / ses / kırmızı bayrak akışına çevirir.
##   {"type": "flag", "flag": int, "message": String}
##   {"type": "retire", "car": F1Car, "reason": String}
##   {"type": "incident", "message": String}
##   {"type": "red_flag"}

const YELLOW_DURATION_MIN: float = 10.0
const YELLOW_DURATION_MAX: float = 14.0
const VSC_DURATION_MIN: float = 22.0
const VSC_DURATION_MAX: float = 32.0
const YELLOW_CAP: float = 0.82
const VSC_CAP: float = 0.64
const SC_SPEED_MULT: float = 0.52
const SC_LAPS: int = 2
const NO_MAJOR_START_SEC: float = 25.0
const CONVOY_FIRST_GAP: float = 30.0
const CONVOY_SPACING: float = 7.5
## Olay karışımı: %42 savrulma/sarı, %28 mekanik DNF + VSC, %20 kaza DNF + Güvenlik Aracı, %10 ağır kaza + Kırmızı.
const MIX_YELLOW: float = 0.42
const MIX_VSC: float = 0.70
const MIX_SC: float = 0.90

const MECHANICAL_REASONS: Array[String] = ["Motor arızası", "Hidrolik arızası", "Şanzıman arızası", "ERS arızası", "Fren arızası"]
const CRASH_REASONS: Array[String] = ["Bariyere çarptı", "Ön kanat koptu, kaza", "Viraj çıkışında kaza", "Temas sonrası hasar"]

var current_flag: int = GameConstants.FlagState.GREEN
var flag_timer: float = 0.0
var yellow_sector: int = -1
var sc_laps_remaining: int = 0
var sc_in_this_lap: bool = false
var incident_cooldown: float = 40.0
var total_incidents_this_race: int = 0
var max_incidents_this_race: int = 3
var last_incident_text: String = ""
var race_elapsed: float = 0.0
var safety_car: SafetyCar3D = null

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _leader_lap_seen: int = 1
var _sc_start_total: float = 0.0
var _events: Array[Dictionary] = []


func _init() -> void:
	_rng.randomize()
	max_incidents_this_race = _rng.randi_range(2, 4)
	incident_cooldown = _rng.randf_range(35.0, 60.0)


func get_flag_name(flag: int) -> String:
	return String((GameConstants.FLAG_DATA.get(flag, {}) as Dictionary).get("name", ""))


func get_flag_color(flag: int) -> Color:
	return (GameConstants.FLAG_DATA.get(flag, GameConstants.FLAG_DATA[GameConstants.FlagState.GREEN]) as Dictionary)["color"]


## Her kare. Dönen olaylar RaceManager tarafından işlenir.
func update(delta: float, all_cars: Array[F1Car], player_car: F1Car, total_laps: int, spline: TrackSpline) -> Array[Dictionary]:
	_events.clear()
	race_elapsed += delta
	var leader: F1Car = _get_leader(all_cars)
	if leader == null:
		return _events

	# 1) Aktif bayrağın süresi / Güvenlik Aracı turları
	match current_flag:
		GameConstants.FlagState.YELLOW, GameConstants.FlagState.VSC:
			flag_timer -= delta
			if flag_timer <= 0.0:
				_set_flag(GameConstants.FlagState.GREEN, "YEŞİL BAYRAK — PİST TEMİZ, YARIŞ DEVAM EDİYOR" if current_flag == GameConstants.FlagState.YELLOW else "VSC SONA ERDİ — YEŞİL BAYRAK!")
		GameConstants.FlagState.SAFETY_CAR:
			_update_safety_car(delta, all_cars, leader, spline)

	# 2) Lider tur tamamladıkça olay zarı (tur başına)
	if leader.current_lap != _leader_lap_seen:
		_leader_lap_seen = leader.current_lap
	incident_cooldown -= delta
	if current_flag == GameConstants.FlagState.GREEN and incident_cooldown <= 0.0 and total_incidents_this_race < max_incidents_this_race:
		# Beklenen: yarış boyunca max_incidents kadar olay → saniye başına olasılık.
		var lap_estimate: float = maxf(leader.last_lap_time, 70.0)
		var race_seconds: float = lap_estimate * float(maxi(total_laps, 1))
		var chance: float = float(max_incidents_this_race) / maxf(race_seconds * 0.8, 60.0) * delta
		if _rng.randf() < chance:
			var laps_left: int = total_laps - leader.current_lap + 1
			_trigger_random_incident(all_cars, player_car, spline, laps_left)

	# 3) Kısıtları araçlara uygula
	_apply_constraints(all_cars, spline)
	return _events


func _get_leader(all_cars: Array[F1Car]) -> F1Car:
	var best: F1Car = null
	for car: F1Car in all_cars:
		if car.is_retired:
			continue
		if best == null or car.total_distance > best.total_distance:
			best = car
	return best


func _set_flag(flag: int, message: String) -> void:
	current_flag = flag
	if flag == GameConstants.FlagState.GREEN:
		yellow_sector = -1
		flag_timer = 0.0
	_events.append({"type": "flag", "flag": flag, "message": message})


func _pick_victim(all_cars: Array[F1Car], player_car: F1Car) -> F1Car:
	var candidates: Array[F1Car] = []
	for car: F1Car in all_cars:
		if car == player_car or car.is_player or car.is_retired or car.has_finished or car.is_in_pit():
			continue
		candidates.append(car)
	if candidates.is_empty():
		return null
	return candidates[_rng.randi_range(0, candidates.size() - 1)]


func _trigger_random_incident(all_cars: Array[F1Car], player_car: F1Car, spline: TrackSpline, laps_left: int) -> void:
	var roll: float = _rng.randf()
	var major_allowed: bool = race_elapsed >= NO_MAJOR_START_SEC and laps_left > 2
	if laps_left <= 2:
		roll = minf(roll, MIX_YELLOW - 0.01)   # son 2 turda yalnızca sarı bayrak
	var kind: int = GameConstants.FlagState.YELLOW
	if roll >= MIX_SC:
		kind = GameConstants.FlagState.RED if major_allowed else GameConstants.FlagState.VSC
	elif roll >= MIX_VSC:
		kind = GameConstants.FlagState.SAFETY_CAR if major_allowed else GameConstants.FlagState.VSC
	elif roll >= MIX_YELLOW:
		kind = GameConstants.FlagState.VSC
	if trigger_incident(kind, all_cars, player_car, spline):
		total_incidents_this_race += 1
		incident_cooldown = _rng.randf_range(60.0, 120.0)


## Olay üretir (rastgele veya geliştirici komutu). Kurban her zaman bir AI aracı.
func trigger_incident(kind: int, all_cars: Array[F1Car], player_car: F1Car, spline: TrackSpline) -> bool:
	var victim: F1Car = _pick_victim(all_cars, player_car)
	match kind:
		GameConstants.FlagState.YELLOW:
			if victim == null:
				return false
			victim.current_speed = minf(victim.current_speed, 12.0)
			victim.lateral_pos = clampf(victim.lateral_pos + (0.6 if victim.lateral_pos <= 0.0 else -0.6), -1.0, 1.0)
			yellow_sector = spline.get_sector_at(victim.distance_on_track)
			flag_timer = _rng.randf_range(YELLOW_DURATION_MIN, YELLOW_DURATION_MAX)
			last_incident_text = "%s savruldu — Sektör %d" % [victim.driver_name, yellow_sector + 1]
			_set_flag(GameConstants.FlagState.YELLOW, "SARI BAYRAK — SEKTÖR %d • %s SAVRULDU • SOLLAMA YASAK" % [yellow_sector + 1, _upper(victim.driver_name)])
		GameConstants.FlagState.VSC:
			if victim != null:
				var reason: String = MECHANICAL_REASONS[_rng.randi_range(0, MECHANICAL_REASONS.size() - 1)]
				_retire(victim, reason)
				last_incident_text = "%s — %s (DNF)" % [victim.driver_name, reason]
			flag_timer = _rng.randf_range(VSC_DURATION_MIN, VSC_DURATION_MAX)
			_set_flag(GameConstants.FlagState.VSC, "SANAL GÜVENLİK ARACI (VSC) — HIZ %%64 • SOLLAMA YASAK")
		GameConstants.FlagState.SAFETY_CAR:
			if victim != null:
				var crash: String = CRASH_REASONS[_rng.randi_range(0, CRASH_REASONS.size() - 1)]
				_retire(victim, crash)
				last_incident_text = "%s — %s (DNF)" % [victim.driver_name, crash]
			_deploy_safety_car(all_cars, spline)
		GameConstants.FlagState.RED:
			if victim != null:
				_retire(victim, "Ağır kaza — bariyer hasarı")
				last_incident_text = "%s — ağır kaza (DNF)" % victim.driver_name
			_set_flag(GameConstants.FlagState.RED, "KIRMIZI BAYRAK — YARIŞ DURDURULDU • %s" % _upper(last_incident_text))
			_events.append({"type": "red_flag"})
		_:
			return false
	_events.append({"type": "incident", "message": last_incident_text})
	return true


func _retire(car: F1Car, reason: String) -> void:
	car.retire_car(reason)
	_events.append({"type": "retire", "car": car, "reason": reason})


func _deploy_safety_car(all_cars: Array[F1Car], spline: TrackSpline) -> void:
	var leader: F1Car = _get_leader(all_cars)
	sc_laps_remaining = SC_LAPS
	sc_in_this_lap = false
	if safety_car != null and leader != null:
		safety_car.activate_ahead_of(spline, leader.distance_on_track, TrackSpline.REFERENCE_TOP_SPEED * SC_SPEED_MULT)
		_sc_start_total = safety_car.total_distance
	_set_flag(GameConstants.FlagState.SAFETY_CAR, "GÜVENLİK ARACI PİSTTE — SOLLAMA YASAK • KONVOYU KORU")


func _update_safety_car(delta: float, all_cars: Array[F1Car], _leader: F1Car, spline: TrackSpline) -> void:
	if safety_car == null:
		return
	safety_car.update_movement(delta)
	if safety_car.has_entered_pit or not safety_car.is_active:
		for car: F1Car in all_cars:
			car.clear_safety_car_target()
		sc_in_this_lap = false
		_set_flag(GameConstants.FlagState.GREEN, "YEŞİL BAYRAK — GÜVENLİK ARACI PİTTE, YARIŞ YENİDEN BAŞLADI!")
		return
	# Güvenlik aracı her tam tur attığında sayaç düşer; 0'da "bu tur pite giriyor".
	var laps_done: int = int(floor((safety_car.total_distance - _sc_start_total) / spline.get_total_length()))
	var remaining: int = SC_LAPS - laps_done
	if remaining != sc_laps_remaining:
		sc_laps_remaining = maxi(remaining, 0)
	if sc_laps_remaining <= 1 and not sc_in_this_lap:
		sc_in_this_lap = true
		safety_car.begin_pit_in()
		_events.append({"type": "flag", "flag": GameConstants.FlagState.SAFETY_CAR, "message": "GÜVENLİK ARACI BU TUR PİTE GİRİYOR — YENİDEN START İÇİN HAZIRLAN!"})


## Kısıtlar: Sarı yalnızca ilgili sektörde, VSC her yerde, Güvenlik Aracı konvoy hedefi ile.
func _apply_constraints(all_cars: Array[F1Car], spline: TrackSpline) -> void:
	var convoy: Array[F1Car] = []
	for car: F1Car in all_cars:
		if car.is_retired or car.has_finished:
			car.apply_flag_constraints(1.0, true, true)
			car.clear_safety_car_target()
			continue
		var rules: Dictionary = get_flag_rules_for_car(car, spline.get_sector_at(car.distance_on_track))
		car.apply_flag_constraints(float(rules["cap"]), bool(rules["overtake"]), bool(rules["drs"]))
		if current_flag == GameConstants.FlagState.SAFETY_CAR and not car.is_in_pit():
			convoy.append(car)
		else:
			car.clear_safety_car_target()
	if current_flag != GameConstants.FlagState.SAFETY_CAR or safety_car == null or not safety_car.is_active:
		return
	# Konvoy sırası: güvenlik aracının arkasındaki pist mesafesine göre (tur farkından bağımsız).
	var sc_dist: float = safety_car.get_distance()
	convoy.sort_custom(func(a: F1Car, b: F1Car) -> bool:
		return spline.wrap_distance(sc_dist - a.distance_on_track) < spline.wrap_distance(sc_dist - b.distance_on_track))
	for i: int in range(convoy.size()):
		var target: float = spline.wrap_distance(sc_dist - CONVOY_FIRST_GAP - CONVOY_SPACING * float(i))
		convoy[i].set_safety_car_target(target, safety_car.get_speed())


func get_flag_rules_for_car(_car: F1Car, sector: int) -> Dictionary:
	match current_flag:
		GameConstants.FlagState.YELLOW:
			if sector == yellow_sector:
				return {"cap": YELLOW_CAP, "overtake": false, "drs": false}
			return {"cap": 1.0, "overtake": true, "drs": true}
		GameConstants.FlagState.VSC:
			return {"cap": VSC_CAP, "overtake": false, "drs": false}
		GameConstants.FlagState.SAFETY_CAR:
			return {"cap": 1.0, "overtake": false, "drs": false}
		GameConstants.FlagState.RED:
			return {"cap": 0.3, "overtake": false, "drs": false}
	return {"cap": 1.0, "overtake": true, "drs": true}


## Geliştirici / test: bayrağı zorla. YELLOW/VSC/SC/RED bir AI olayı üretir, GREEN temizler.
func force_flag(flag: int, all_cars: Array[F1Car], player_car: F1Car, spline: TrackSpline) -> Array[Dictionary]:
	_events.clear()
	if flag == GameConstants.FlagState.GREEN:
		clear_flag(all_cars)
	else:
		if current_flag == GameConstants.FlagState.SAFETY_CAR and flag != GameConstants.FlagState.SAFETY_CAR:
			clear_flag(all_cars)
			_events.clear()
		trigger_incident(flag, all_cars, player_car, spline)
		total_incidents_this_race += 1
	return _events.duplicate()


func clear_flag(all_cars: Array[F1Car]) -> void:
	if safety_car != null:
		safety_car.deactivate()
	for car: F1Car in all_cars:
		car.clear_safety_car_target()
		car.apply_flag_constraints(1.0, true, true)
	sc_in_this_lap = false
	sc_laps_remaining = 0
	_set_flag(GameConstants.FlagState.GREEN, "YEŞİL BAYRAK — YARIŞ DEVAM EDİYOR")


## Kırmızı bayrak yeniden start sonrası.
func on_red_flag_restart(all_cars: Array[F1Car]) -> void:
	clear_flag(all_cars)
	_events.clear()
	incident_cooldown = _rng.randf_range(60.0, 120.0)


func _upper(text: String) -> String:
	return text.replace("i", "İ").replace("ı", "I").to_upper()


## Yarış ortası kayıt (saf Dictionary). Güvenlik aracı konumu da saklanır.
func get_snapshot() -> Dictionary:
	return {
		"current_flag": current_flag, "flag_timer": flag_timer, "yellow_sector": yellow_sector,
		"sc_laps_remaining": sc_laps_remaining, "sc_in_this_lap": sc_in_this_lap, "incident_cooldown": incident_cooldown,
		"total_incidents_this_race": total_incidents_this_race, "max_incidents_this_race": max_incidents_this_race,
		"last_incident_text": last_incident_text, "race_elapsed": race_elapsed,
		"sc_active": safety_car != null and safety_car.is_active,
		"sc_distance": safety_car.distance if safety_car != null else 0.0,
		"sc_total": safety_car.total_distance if safety_car != null else 0.0,
		"sc_start_total": _sc_start_total,
		"sc_pitting": safety_car.is_pitting if safety_car != null else false,
	}


func apply_snapshot(snap: Dictionary, spline: TrackSpline) -> void:
	current_flag = int(snap.get("current_flag", GameConstants.FlagState.GREEN))
	if current_flag == GameConstants.FlagState.RED:
		current_flag = GameConstants.FlagState.GREEN
	flag_timer = float(snap.get("flag_timer", 0.0))
	yellow_sector = int(snap.get("yellow_sector", -1))
	sc_laps_remaining = int(snap.get("sc_laps_remaining", 0))
	sc_in_this_lap = bool(snap.get("sc_in_this_lap", false))
	incident_cooldown = float(snap.get("incident_cooldown", 60.0))
	total_incidents_this_race = int(snap.get("total_incidents_this_race", 0))
	max_incidents_this_race = int(snap.get("max_incidents_this_race", 3))
	last_incident_text = String(snap.get("last_incident_text", ""))
	race_elapsed = float(snap.get("race_elapsed", 0.0))
	_sc_start_total = float(snap.get("sc_start_total", 0.0))
	if bool(snap.get("sc_active", false)) and safety_car != null and current_flag == GameConstants.FlagState.SAFETY_CAR:
		safety_car.activate_ahead_of(spline, float(snap.get("sc_distance", 0.0)) - 140.0, TrackSpline.REFERENCE_TOP_SPEED * SC_SPEED_MULT)
		safety_car.total_distance = float(snap.get("sc_total", 0.0))
		safety_car.is_pitting = bool(snap.get("sc_pitting", false))
	elif current_flag == GameConstants.FlagState.SAFETY_CAR:
		current_flag = GameConstants.FlagState.GREEN
