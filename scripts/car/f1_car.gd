class_name F1Car
extends Node3D
## F1 AutoRace PC — Oyuncu ve AI araçları için ortak F1 araç kontrolcüsü.
##
## Araç TrackSpline üzerinde ilerler (distance_on_track) ve -1.0 (sol kenar) .. +1.0 (sağ kenar)
## arasında serbest, şeritsiz yatay konuma sahiptir (lateral_pos).
##
## GÜNCELLEME SIRASI (sahne/yarış yöneticisi her karede):
##   1) tüm araçlar için process_car_interactions(cars, delta)
##   2) tüm araçlar için physics_step(delta, cars)
## Araç kendi _process'ini kullanmaz; böylece 22 araçta sıra deterministik ve hızlıdır.
##
## GERÇEKÇİ F1 DEĞERLERİ:
##   Seviye 1 araç düzlükte ~315 km/s, Overtake/DRS ile ~332 km/s, hava koridorunda +%3.
##   Viraj hızları pist geometrisinden (v = sqrt(tutuş · yarıçap)) gelir; tutuş her pist için
##   Seviye 1 aracın pistin hedef tur süresini (60–90 sn) tutturacağı şekilde kalibre edilir.
##
## AŞAMA 5 — YETENEK KARTLARI:
##   card_manager (yalnızca oyuncu) her karede güncellenir; çarpanları gerçekçi F1 tavanlarıyla
##   uygulanır. Kart + hava koridoru + DRS toplam dinamik hız çarpanı en fazla 1.16x,
##   mutlak azami hız 362 km/s'dir.
##
## AŞAMA 6 — PARÇALAR:
##   Oyuncu aracı setup() içinde GameState.calculate_base_car_stats() (PartManager) çarpanlarını yükler:
##   top_speed_mult (0.970 → 1.055), accel_mult, corner_grip_mult, late_braking_bonus,
##   lateral_agility_mult, ers_duration/power/cooldown_mult, slipstream_mult, contact_loss_mult,
##   tire_wear_mult, kerb_loss_mult. AI araçları nötr (1.0) orta sıra referansıdır.
##
## AŞAMA 7 — PİLOTLAR:
##   Pilotun genel bonusu + stat eklemeleri GameState tarafından _part_* çarpanlarına katılır.
##   Özel pasifler (driver_*): temiz hava temposu, start kalkışı, sollama sonrası ivme, bordür/temas,
##   koridor, Overtake süresi/beklemesi, lastik. Geç frenleme fren gücünü artırır; fren bölgesi
##   bitince 1.2 sn viraj çıkışı ivmesi verir. Viraj çarpanı toplamı 1.18x, hız tavanı 362 km/s.
##   Parça hızı kalibre azami hıza çarpılır; kart + DRS + koridor tavanı (1.16x / 362 km/s) aynen geçerlidir.

signal lap_completed(car: F1Car, completed_lap: int, lap_time: float)
signal overtake_completed(car: F1Car, target_car: F1Car)
signal overtake_mode_triggered(car: F1Car)

# ==============================================================================
# FİZİK SABİTLERİ (gerçek F1 oranları)
# ==============================================================================
const BASE_TOP_SPEED_KMH: float = 315.0
const MIN_TOP_SPEED_KMH: float = 300.0
const MAX_TOP_SPEED_KMH: float = 328.0
const BASE_LAUNCH_ACCEL: float = 11.5          # m/sn² — 0-100 km/s ≈ 2.6 sn
const ACCEL_CURVE_EXPONENT: float = 2.2
const DRAG_ASYMPTOTE_FACTOR: float = 1.06       # ivme eğrisinin sıfırlandığı hız / azami hız
const MIN_ACCEL: float = 0.35
const COAST_DECEL: float = 3.5                  # azami hızın üstünde (hava koridoru bitince) sürtünme
const BASE_BRAKE_DECEL: float = 41.0           # m/sn² ≈ 4.2 g
const MIN_CORNER_SPEED: float = 22.0           # m/sn ≈ 79 km/s (en yavaş firkete)
const FLAT_OUT_SPEED: float = 999.0
## Viraj tutuşu: a_yanal(v) = MEKANİK + aero · v² (gerçek F1 gibi hızla artan yere basma kuvveti).
## Yavaş virajlar ~2.8 g mekanik tutuşla, hızlı virajlar 4.5–5 g aero tutuşla alınır.
const MECHANICAL_GRIP: float = 27.0            # m/sn²
const AERO_MAX: float = 0.03
const GRIP_MIN: float = 8.0
const GRIP_MAX: float = 95.0
const BRAKE_LOOKAHEAD: float = 270.0
const FINISHED_PACE_FACTOR: float = 0.72       # soğuma turu temposu

const CAR_LENGTH: float = 5.4
const KERB_THRESHOLD: float = 0.92
const KERB_SPEED_FACTOR: float = 0.985
const KERB_DRAG: float = 1.2

# Yatay sürüş (metre/sn)
const LATERAL_SPEED_LOW: float = 3.2            # düşük hızda azami yanal hız
const LATERAL_SPEED_HIGH: float = 8.5           # yüksek hızda azami yanal hız
const LATERAL_SPEED_REF: float = 45.0           # bu hızdan sonra tam yanal hız
const LATERAL_ACCEL: float = 24.0
const LATERAL_RELEASE_DECEL: float = 30.0

# Etkileşimler
const INTERACTION_RANGE: float = 35.0
const SLIP_MIN_GAP: float = 6.0
const SLIP_MAX_GAP: float = 30.0
const SLIP_LATERAL: float = 2.3
const SLIP_TOP_BONUS: float = 0.03
const SLIP_ACCEL_BONUS: float = 0.05
const OVERTAKE_MIN_GAP: float = 4.5
const OVERTAKE_MAX_GAP: float = 16.0
const OVERTAKE_LATERAL: float = 3.0
const OVERTAKE_MAX_CURVATURE: float = 0.35
const OVERTAKE_CHARGE_TIME: float = 0.65
const OVERTAKE_DURATION: float = 3.0
const OVERTAKE_TOP_BONUS: float = 0.055
const OVERTAKE_ACCEL_BONUS: float = 0.09
const OVERTAKE_COOLDOWN: float = 5.0
const BLOCK_MIN_GAP: float = 0.5
const BLOCK_MAX_GAP: float = 5.5
const BLOCK_LATERAL: float = 2.05
const CONTACT_LONG: float = 4.5
const CONTACT_LATERAL: float = 2.05
const CONTACT_SPEED_LOSS: float = 0.22          # temas süresince saniyede hız kaybı oranı
const OVERTAKE_DETECT_MARGIN: float = 3.0       # sollama sayımı için önde/arkada kesinlik payı

# Yetenek kartı tavanları ve hava durumu bayrakları (Aşama 5)
const MAX_DYNAMIC_SPEED_MULT: float = 1.16     # kart + hava koridoru + DRS toplamı
const ABSOLUTE_MAX_TOP_SPEED_KMH: float = 362.0
const CLEAN_AIR_RANGE: float = 25.0             # önünde bu mesafede araç yoksa "temiz hava"
const CLOSE_FOLLOW_RANGE: float = 20.0          # önündeki araca bu mesafede "yakın takip"
const AIR_LANE_LATERAL: float = 4.5             # "önünde" sayılması için yanal fark (m)

# Zamanlama (canlı fark hesabı için kontrol noktaları)
const TIMING_SPACING: float = 10.0
const TIMING_OFFSET: float = 400.0

## Parça + pilot (genel bonus) birleşik fizik çarpanlarının güvenlik sınırları (Aşama 6–7).
## GameState gerçekçi aralık üretir; bu sınırlar bozuk/elle girilmiş veriye karşı son korumadır.
## Sv.1 Sıradan + Bearman ≈ 0.972x düzlük (~306 km/s) … Sv.13 Efsanevi + Verstappen ≈ 1.09x (~343 km/s);
## kart + DRS + koridor dahil mutlak tavan yine 362 km/s.
const PART_LIMITS: Dictionary = {
	"top_speed_mult": [0.95, 1.12],
	"accel_mult": [0.92, 1.22],
	"corner_grip_mult": [0.97, 1.12],
	"late_braking_bonus": [-0.05, 0.40],
	"lateral_agility_mult": [0.88, 1.32],
	"ers_duration_mult": [0.90, 1.27],
	"ers_power_mult": [0.92, 1.20],
	"ers_cooldown_mult": [0.80, 1.10],
	"slipstream_mult": [0.92, 1.15],
	"contact_loss_mult": [0.65, 1.15],
	"tire_wear_mult": [0.75, 1.10],
	"kerb_loss_mult": [0.65, 1.15],
}
## Viraj hızı çarpanlarının toplam tavanı (parça × pilot × kart × temiz hava): gerçekçi F1 sınırı.
const MAX_TOTAL_CORNER_MULT: float = 1.18
## Geç frenleme sonrası viraj çıkışı: süre ve ivme katsayısı (ivme × (1 + pilot geç fren × katsayı)).
const CORNER_EXIT_TIME: float = 1.2
const CORNER_EXIT_ACCEL_FACTOR: float = 0.25
## Pilot pasif bildirimlerinin (telemetri etiketi) en kısa tekrar aralığı.
const DRIVER_PASSIVE_NOTIFY_INTERVAL: float = 6.0

static var _calibration_cache: Dictionary = {}

# ==============================================================================
# KİMLİK
# ==============================================================================
var car_id: String = ""
var driver_name: String = ""
var short_name: String = ""
var team_name: String = ""
var team_color: Color = Color(0.88, 0.02, 0.0)
var grid_position: int = 0
var is_player: bool = false
var ai_driver: F1AIDriver = null

# ==============================================================================
# DURUM
# ==============================================================================
var distance_on_track: float = 0.0
var total_distance: float = 0.0
var current_lap: int = 1
var lateral_pos: float = 0.0
var lateral_velocity: float = 0.0               # m/sn (pozitif = sağa)
var current_speed: float = 0.0                  # m/sn (HUD: current_speed * 3.6 km/s)
var steer_input: float = 0.0

var is_braking: bool = false
var is_on_kerb: bool = false
var is_blocked: bool = false
var is_in_slipstream: bool = false
var slipstream_intensity: float = 0.0
var is_in_contact: bool = false
## Önünde 25 m içinde (aynı hatta) araç yok.
var is_clean_air: bool = true
## Önündeki araca 20 m içinde (aynı hatta) yakın takip.
var is_close_following: bool = false

var overtake_charge: float = 0.0
var is_overtake_mode: bool = false
var overtake_timer: float = 0.0
var overtake_cooldown: float = 0.0
var overtakes_made: int = 0

var race_started: bool = false
var has_finished: bool = false
var finish_time: float = 0.0
var race_clock: float = 0.0
var current_lap_time: float = 0.0
var last_lap_time: float = 0.0
var best_lap_time: float = 0.0

## Oyuncu girişini geçici olarak kapatmak için (ör. sonuç ekranı).
var input_enabled: bool = true

# ==============================================================================
# STAT / MODIFIER ALTYAPISI (Aşama 5 kartlar, Aşama 6 parçalar, Aşama 7 pilotlar)
# ==============================================================================
## Aşama 6: PartManager.calculate_car_stats() çıktısı (oyuncu) veya nötr statlar (AI).
var base_stats: Dictionary = {}
## {id, stat_key, multiplier, duration, remaining} — duration <= 0: kalıcı (kaldırılana dek).
var active_modifiers: Array[Dictionary] = []
## Pilot pasifi (Aşama 7 Max Verstappen): fren noktasını geciktirir, viraj hızını hafif korur.
## Parçaların late_braking_bonus'u ve kartlarınki ile toplanır.
var late_braking_bonus: float = 0.0
## AI tempo çarpanı (0.975–1.020). Oyuncu için 1.0.
var pace_multiplier: float = 1.0
## AI viraj becerisi (0.97–1.03) — viraj hızına çok küçük etki.
var cornering_multiplier: float = 1.0
## Yetenek kartı etki motoru (Aşama 5). AI araçlarında null.
var card_manager: CardEffectManager = null

# Kart çarpanları (her karede card_manager'dan okunur; kartsız araçta nötr).
var _card_top_mult: float = 1.0
var _card_corner_mult: float = 1.0
var _card_accel_mult: float = 1.0
var _card_late_braking: float = 0.0
var _card_slip_mult: float = 1.0
var _card_overtake_duration_add: float = 0.0
var _card_cooldown_mult: float = 1.0
var _card_charge_mult: float = 1.0
var _card_drs_power_mult: float = 1.0
var _card_kerb_loss_mult: float = 1.0
var _card_agility_mult: float = 1.0
var _card_contact_loss_mult: float = 1.0
var _card_tire_wear_mult: float = 1.0
var _card_boosting: bool = false
var _overtake_duration_total: float = OVERTAKE_DURATION

# Parça fizik çarpanları (Aşama 6). AI ve parçasız araçta nötr (1.0 / 0.0).
var _part_top_mult: float = 1.0
var _part_accel_mult: float = 1.0
var _part_corner_mult: float = 1.0
var _part_late_braking: float = 0.0
var _part_agility_mult: float = 1.0
var _part_ers_duration_mult: float = 1.0
var _part_ers_power_mult: float = 1.0
var _part_ers_cooldown_mult: float = 1.0
var _part_slip_mult: float = 1.0
var _part_contact_loss_mult: float = 1.0
var _part_tire_wear_mult: float = 1.0
var _part_kerb_loss_mult: float = 1.0

# Pilot özel pasifleri (Aşama 7, yalnızca oyuncu; base_stats içindeki driver_* anahtarlarından).
# Pilotun genel bonusu ve stat eklemeleri zaten _part_* çarpanlarına katılmıştır (çift sayılmaz).
# late_braking_bonus (yukarıda) = pilotun geç frenleme payı: telemetri + viraj çıkışı ivmesi için.
var driver_id: String = ""
var _drv_clean_air_add: float = 0.0
var _drv_slip_mult: float = 1.0
var _drv_overtake_duration_add: float = 0.0
var _drv_cooldown_mult: float = 1.0
var _drv_contact_loss_mult: float = 1.0
var _drv_tire_wear_mult: float = 1.0
var _drv_kerb_loss_mult: float = 1.0
var _drv_launch_mult: float = 1.0
var _drv_launch_time: float = 0.0
var _drv_overtake_boost_pct: float = 0.0
var _overtake_boost_timer: float = 0.0
var _corner_exit_timer: float = 0.0
var _was_braking: bool = false
var _passive_notify_cooldown: float = 0.0

## Pilot özel pasifi tetiklendi ("late_braking", "overtake_boost", "start_launch", "clean_air").
signal driver_passive_triggered(car: F1Car, passive_id: String)

var visual: F1CarVisual = null
var spline: TrackSpline = null
var track_data: Dictionary = {}

var _calibration: Dictionary = {}
var _corner_speeds: PackedFloat32Array = PackedFloat32Array()
var _relative_order: Dictionary = {}
var _timing: PackedFloat32Array = PackedFloat32Array()
var _block_speed: float = INF
var _start_delay: float = 0.0
var _contact_timer: float = 0.0
var _usable_half_width: float = 7.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init() -> void:
	_rng.randomize()
	visual = F1CarVisual.new()
	visual.name = "Visual"
	add_child(visual)


# ==============================================================================
# KURULUM
# ==============================================================================
func setup(track_spline: TrackSpline, data: Dictionary, player_controlled: bool) -> void:
	spline = track_spline
	track_data = data
	is_player = player_controlled
	_calibration = get_track_calibration(spline, data)
	_corner_speeds = _calibration["corner_speeds"]
	_usable_half_width = maxf(spline.get_half_width() - TrackSpline.CAR_TRACK_MARGIN, 0.5)
	# Oyuncu: 6 parça + aktif pilot (genel bonus + özel pasif, ustalık dahil) + VIP — tek sözlük.
	# AI: nötr orta sıra referans aracı (pist kalibrasyonu bunu hedefler).
	if is_player:
		base_stats = GameState.calculate_base_car_stats()
	elif base_stats.is_empty():
		base_stats = PartManager.get_neutral_car_stats()
	_refresh_stat_multipliers()
	_update_transform()


## base_stats içindeki driver_* anahtarlarından pilot özel pasiflerini yükler (eksikse nötr).
## Gerçekçi F1 sınırları içinde kırpılır.
func _apply_driver_passives() -> void:
	driver_id = String(base_stats.get("driver_id", ""))
	late_braking_bonus = clampf(float(base_stats.get("driver_late_braking_bonus", 0.0)), 0.0, 0.35)
	_drv_clean_air_add = clampf(float(base_stats.get("driver_clean_air_add", 0.0)), 0.0, 0.025)
	_drv_slip_mult = 1.0 + clampf(float(base_stats.get("driver_slipstream_mult_add", 0.0)), 0.0, 0.30)
	_drv_overtake_duration_add = clampf(float(base_stats.get("driver_overtake_duration_add", 0.0)), 0.0, 1.0)
	_drv_cooldown_mult = clampf(float(base_stats.get("driver_overtake_cooldown_mult", 1.0)), 0.75, 1.0)
	_drv_contact_loss_mult = clampf(float(base_stats.get("driver_contact_loss_mult", 1.0)), 0.40, 1.0)
	_drv_tire_wear_mult = clampf(float(base_stats.get("driver_tire_wear_mult", 1.0)), 0.70, 1.0)
	_drv_kerb_loss_mult = clampf(float(base_stats.get("driver_kerb_loss_mult", 1.0)), 0.50, 1.0)
	_drv_launch_mult = clampf(float(base_stats.get("driver_start_launch_mult", 1.0)), 1.0, 1.10)
	_drv_launch_time = DriverDatabase.START_LAUNCH_TIME if _drv_launch_mult > 1.0 else 0.0
	_drv_overtake_boost_pct = clampf(float(base_stats.get("driver_on_overtake_boost_pct", 0.0)), 0.0, 0.06)


## Start kalkışı (Antonelli / Hülkenberg / Stroll / Lindblad): yarışın ilk saniyelerinde ek ivme.
func _get_launch_mult() -> float:
	if _drv_launch_time > 0.0 and race_clock < _drv_launch_time:
		return _drv_launch_mult
	return 1.0


## Hamilton "Lastik Fısıldayan": önünde 25 m içinde araç yokken temiz hava temposu (düzlük + viraj).
func _get_clean_air_mult() -> float:
	if _drv_clean_air_add > 0.0 and is_clean_air and race_started:
		return 1.0 + _drv_clean_air_add
	return 1.0


## Pilot ivme pasifleri: geç frenleme sonrası viraj çıkışı + sollama sonrası (Piastri) + start.
func _get_driver_accel_mult() -> float:
	var mult: float = _get_launch_mult()
	if _corner_exit_timer > 0.0:
		mult *= 1.0 + late_braking_bonus * CORNER_EXIT_ACCEL_FACTOR
	if _overtake_boost_timer > 0.0:
		mult *= 1.0 + _drv_overtake_boost_pct
	return mult


func _notify_driver_passive(passive_id: String) -> void:
	if not is_player or _passive_notify_cooldown > 0.0:
		return
	_passive_notify_cooldown = DRIVER_PASSIVE_NOTIFY_INTERVAL
	driver_passive_triggered.emit(self, passive_id)


func configure_identity(id: String, full_name: String, short_code: String, team: String, primary: Color, secondary: Color, helmet: Color) -> void:
	car_id = id
	driver_name = full_name
	short_name = short_code
	team_name = team
	team_color = primary
	name = "Car_%s" % short_code
	visual.set_livery(primary, secondary, helmet)


func set_base_stats(stats: Dictionary) -> void:
	base_stats = stats.duplicate(true)
	_refresh_stat_multipliers()


func set_ai_driver(driver: F1AIDriver) -> void:
	ai_driver = driver
	if driver != null:
		pace_multiplier = driver.skill_pace
		cornering_multiplier = driver.cornering_skill


## Aracı start çizgisinin gerisindeki grid cebine, hızı 0 olacak şekilde yerleştirir.
func set_grid_start(start_distance: float, start_lateral: float) -> void:
	place_at(start_distance, start_lateral, 0.0)
	race_started = false


## Aracı verilen konuma ve hıza yerleştirir (test sürüşü / yeniden başlatma).
func place_at(start_distance: float, start_lateral: float, speed: float) -> void:
	total_distance = start_distance
	distance_on_track = spline.wrap_distance(start_distance) if spline != null else start_distance
	lateral_pos = clampf(start_lateral, -1.0, 1.0)
	lateral_velocity = 0.0
	current_speed = maxf(speed, 0.0)
	current_lap = 1
	current_lap_time = 0.0
	last_lap_time = 0.0
	best_lap_time = 0.0
	race_clock = 0.0
	has_finished = false
	finish_time = 0.0
	overtake_charge = 0.0
	is_overtake_mode = false
	overtake_timer = 0.0
	overtake_cooldown = 0.0
	overtakes_made = 0
	is_blocked = false
	is_in_slipstream = false
	is_clean_air = true
	is_close_following = false
	_overtake_duration_total = OVERTAKE_DURATION
	_overtake_boost_timer = 0.0
	_corner_exit_timer = 0.0
	_was_braking = false
	_passive_notify_cooldown = 0.0
	_relative_order.clear()
	_timing = PackedFloat32Array()
	_update_transform()


## Işıklar söndü: araç kalkar. AI'da gerçekçi küçük tepki süresi farkı (0.05–0.22 sn).
func start_race(reaction_delay: float = -1.0) -> void:
	race_started = true
	race_clock = 0.0
	current_lap_time = 0.0
	if reaction_delay >= 0.0:
		_start_delay = reaction_delay
	elif is_player:
		_start_delay = 0.08
	else:
		_start_delay = _rng.randf_range(0.05, 0.22)
	if _drv_launch_mult > 1.0:
		_notify_driver_passive("start_launch")


## Yarışı bitiren araç soğuma turu temposunda pistte akmaya devam eder (AI kontrolünde).
func mark_finished(race_elapsed_time: float) -> void:
	if has_finished:
		return
	has_finished = true
	finish_time = race_elapsed_time
	is_overtake_mode = false
	overtake_timer = 0.0


# ==============================================================================
# MODIFIER API (manuel tuş yok — kartlar/pilotlar/parçalar çağırır)
# ==============================================================================
func add_modifier(id: String, stat_key: String, multiplier: float, duration: float) -> void:
	for modifier: Dictionary in active_modifiers:
		if String(modifier["id"]) == id:
			modifier["stat_key"] = stat_key
			modifier["multiplier"] = multiplier
			modifier["duration"] = duration
			modifier["remaining"] = duration
			return
	active_modifiers.append({
		"id": id,
		"stat_key": stat_key,
		"multiplier": multiplier,
		"duration": duration,
		"remaining": duration,
	})


func remove_modifier(id: String) -> void:
	for i: int in range(active_modifiers.size() - 1, -1, -1):
		if String(active_modifiers[i]["id"]) == id:
			active_modifiers.remove_at(i)


func clear_modifiers() -> void:
	active_modifiers.clear()


func has_modifier(id: String) -> bool:
	for modifier: Dictionary in active_modifiers:
		if String(modifier["id"]) == id:
			return true
	return false


func get_modifier_multiplier(stat_key: String) -> float:
	var result: float = 1.0
	for modifier: Dictionary in active_modifiers:
		if String(modifier["stat_key"]) == stat_key:
			result *= float(modifier["multiplier"])
	return result


## Süreli bir hız/ivme kartı aktif mi (görsel ERS vurgusu için).
func is_card_boosting() -> bool:
	if _card_boosting:
		return true
	for modifier: Dictionary in active_modifiers:
		var key: String = String(modifier["stat_key"])
		if float(modifier["duration"]) > 0.0 and float(modifier["multiplier"]) > 1.0 and (key == "top_speed" or key == "acceleration"):
			return true
	return false


# ==============================================================================
# YETENEK KARTLARI (Aşama 5)
# ==============================================================================
func set_card_manager(manager: CardEffectManager) -> void:
	card_manager = manager
	refresh_card_multipliers()


## Kart çarpanlarını hemen yeniden okur (kart seçildiğinde / buff tetiklendiğinde).
func refresh_card_multipliers() -> void:
	if card_manager == null:
		_apply_card_multipliers(CardEffectManager.NEUTRAL_MULTIPLIERS)
	else:
		_apply_card_multipliers(card_manager.get_combined_multipliers(is_clean_air, is_close_following))


## O anki kart çarpanları (HUD / hata ayıklama için).
func get_card_multipliers() -> Dictionary:
	return {
		"top_speed_mult": _card_top_mult,
		"corner_speed_mult": _card_corner_mult,
		"accel_mult": _card_accel_mult,
		"late_braking_bonus": _card_late_braking,
		"slipstream_mult": _card_slip_mult,
		"overtake_duration_add": _card_overtake_duration_add,
		"overtake_cooldown_mult": _card_cooldown_mult,
		"overtake_charge_mult": _card_charge_mult,
		"overtake_power_mult": _card_drs_power_mult,
		"kerb_loss_mult": _card_kerb_loss_mult,
		"lateral_agility_mult": _card_agility_mult,
		"contact_loss_mult": _card_contact_loss_mult,
		"tire_wear_mult": _card_tire_wear_mult,
		"is_card_boosting": _card_boosting,
	}


## Lastik aşınma çarpanı = Teker parçası × Lastik Yönetimi kartı (Aşama 12 GP lastikleri okuyacak).
func get_tire_wear_multiplier() -> float:
	return _part_tire_wear_mult * _card_tire_wear_mult * _drv_tire_wear_mult


func _apply_card_multipliers(multipliers: Dictionary) -> void:
	_card_top_mult = clampf(float(multipliers.get("top_speed_mult", 1.0)), 1.0, CardEffectManager.MAX_TOP_SPEED_MULT)
	_card_corner_mult = clampf(float(multipliers.get("corner_speed_mult", 1.0)), 1.0, CardEffectManager.MAX_CORNER_SPEED_MULT)
	_card_accel_mult = clampf(float(multipliers.get("accel_mult", 1.0)), 1.0, CardEffectManager.MAX_ACCEL_MULT)
	_card_late_braking = clampf(float(multipliers.get("late_braking_bonus", 0.0)), 0.0, CardEffectManager.MAX_LATE_BRAKING)
	_card_slip_mult = clampf(float(multipliers.get("slipstream_mult", 1.0)), 1.0, CardEffectManager.MAX_SLIPSTREAM_MULT)
	_card_overtake_duration_add = clampf(float(multipliers.get("overtake_duration_add", 0.0)), 0.0, CardEffectManager.MAX_OVERTAKE_DURATION_ADD)
	_card_cooldown_mult = clampf(float(multipliers.get("overtake_cooldown_mult", 1.0)), CardEffectManager.MIN_OVERTAKE_COOLDOWN_MULT, 1.0)
	_card_charge_mult = clampf(float(multipliers.get("overtake_charge_mult", 1.0)), 1.0, CardEffectManager.MAX_OVERTAKE_CHARGE_MULT)
	_card_drs_power_mult = clampf(float(multipliers.get("overtake_power_mult", 1.0)), 1.0, CardEffectManager.MAX_DRS_POWER_MULT)
	_card_kerb_loss_mult = clampf(float(multipliers.get("kerb_loss_mult", 1.0)), CardEffectManager.MIN_KERB_LOSS_MULT, 1.0)
	_card_agility_mult = clampf(float(multipliers.get("lateral_agility_mult", 1.0)), 1.0, CardEffectManager.MAX_LATERAL_AGILITY_MULT)
	_card_contact_loss_mult = clampf(float(multipliers.get("contact_loss_mult", 1.0)), CardEffectManager.MIN_CONTACT_LOSS_MULT, 1.0)
	_card_tire_wear_mult = clampf(float(multipliers.get("tire_wear_mult", 1.0)), CardEffectManager.MIN_TIRE_WEAR_MULT, 1.0)
	_card_boosting = bool(multipliers.get("is_card_boosting", false))


# ==============================================================================
# SORGULAR
# ==============================================================================
func get_speed_kmh() -> float:
	return current_speed * 3.6


func get_usable_half_width() -> float:
	return _usable_half_width


func get_lateral_meters() -> float:
	return lateral_pos * _usable_half_width


## Bu aracın, kendi statları ve aktif etkileriyle o anki azami hızı (m/sn).
func get_effective_top_speed() -> float:
	var top: float = float(_calibration.get("top_speed", BASE_TOP_SPEED_KMH / 3.6))
	top *= _part_top_mult * _get_clean_air_mult() * pace_multiplier * get_modifier_multiplier("top_speed")
	var bonus: float = 0.0
	if is_in_slipstream:
		bonus += SLIP_TOP_BONUS * slipstream_intensity * _card_slip_mult * _part_slip_mult * _drv_slip_mult
	if is_overtake_mode:
		bonus += OVERTAKE_TOP_BONUS * _part_ers_power_mult * get_modifier_multiplier("ers_power") * _card_drs_power_mult
	# Gerçekçi F1 tavanı: kart + hava koridoru + DRS toplamı en fazla 1.16x, mutlak 362 km/s.
	var dynamic_mult: float = minf(_card_top_mult * (1.0 + bonus), MAX_DYNAMIC_SPEED_MULT)
	top = minf(top * dynamic_mult, ABSOLUTE_MAX_TOP_SPEED_KMH / 3.6)
	if is_on_kerb:
		top *= 1.0 - (1.0 - KERB_SPEED_FACTOR) * _card_kerb_loss_mult * _part_kerb_loss_mult * _drv_kerb_loss_mult
	return top


## Pistin bu araç için kalibre edilmiş referans azami hızı (bonuslar hariç, km/s).
func get_reference_top_speed_kmh() -> float:
	return float(_calibration.get("top_speed", BASE_TOP_SPEED_KMH / 3.6)) * _part_top_mult * pace_multiplier * 3.6


func get_overtake_bar_value() -> float:
	if is_overtake_mode:
		return clampf(overtake_timer / maxf(_overtake_duration_total, 0.01), 0.0, 1.0)
	return overtake_charge


## Yarışta kat edilen mesafeye ulaştığı yarış saati (canlı fark hesabı). Ulaşmadıysa -1.
func get_time_at_distance(race_distance: float) -> float:
	var f: float = (race_distance + TIMING_OFFSET) / TIMING_SPACING
	if f < 0.0:
		return -1.0
	var index: int = int(floor(f))
	if index + 1 < _timing.size():
		return lerpf(_timing[index], _timing[index + 1], f - float(index))
	if index < _timing.size():
		return _timing[index]
	return -1.0


# ==============================================================================
# KARE GÜNCELLEMESİ
# ==============================================================================
func physics_step(delta: float, all_cars: Array[F1Car]) -> void:
	if spline == null:
		return
	var dt: float = minf(delta, 0.05)
	# Kart etkileri: süreli buff'lar aynı sınırlandırılmış dt ile ilerler (duraklatma sonrası sıçrama yok).
	if card_manager != null:
		card_manager.update(dt)
		_apply_card_multipliers(card_manager.get_combined_multipliers(is_clean_air, is_close_following))
	_update_modifiers(dt)
	if _overtake_boost_timer > 0.0:
		_overtake_boost_timer -= dt
	if _corner_exit_timer > 0.0:
		_corner_exit_timer -= dt
	if _passive_notify_cooldown > 0.0:
		_passive_notify_cooldown -= dt
	_update_overtake_state(dt)
	if _contact_timer > 0.0:
		_contact_timer -= dt
	is_in_contact = _contact_timer > 0.0

	# Direksiyon: oyuncu girişi veya AI komutu.
	var steer: float = 0.0
	if is_player and not has_finished and input_enabled:
		steer = Input.get_axis("move_left", "move_right")
	elif ai_driver != null:
		steer = ai_driver.compute_steer_input(self, all_cars, spline, dt)
	steer_input = clampf(steer, -1.0, 1.0)
	_apply_steering(dt)

	if race_started:
		race_clock += dt
		if _start_delay > 0.0:
			_start_delay -= dt
		else:
			_update_speed(dt)
		_advance(dt)
	else:
		current_speed = 0.0
		is_braking = false

	_update_transform()
	visual.set_kerb_vibration(1.0 if is_on_kerb and current_speed > 5.0 else 0.0)
	# multipliers.is_card_boosting (+ süreli add_modifier hız etkileri) -> arka ERS ışığı.
	visual.update_visuals(dt, current_speed, steer_input, is_braking, is_overtake_mode, is_card_boosting())


## Hava koridoru, otomatik Overtake (DRS+ERS), savunma/bloklama ve yan yana temas.
## Öncelik: önce tüm araçlar için bu fonksiyon, ardından physics_step çağrılır.
func process_car_interactions(other_cars: Array[F1Car], delta: float) -> void:
	if spline == null:
		return
	var track_length: float = spline.get_total_length()
	is_in_slipstream = false
	slipstream_intensity = 0.0
	is_blocked = false
	_block_speed = INF
	var overtake_candidate: bool = false
	var clean_air: bool = true
	var close_following: bool = false

	for other: F1Car in other_cars:
		if other == self:
			continue
		var long_diff: float = spline.distance_delta(distance_on_track, other.distance_on_track)
		var key: int = other.get_instance_id()
		# 22 araç optimizasyonu: uzaktaki araçları hemen atla.
		if absf(long_diff) > INTERACTION_RANGE:
			_relative_order.erase(key)
			continue

		var lat_diff_m: float = (other.lateral_pos - lateral_pos) * _usable_half_width
		var abs_lat: float = absf(lat_diff_m)

		# Sollama tespiti (histerezisli): rakip en az OVERTAKE_DETECT_MARGIN öndeyken
		# en az aynı mesafe arkaya düştüğünde sayılır; yan yana salınımlar sayılmaz.
		var order_state: int = 0
		if long_diff > OVERTAKE_DETECT_MARGIN:
			order_state = 1
		elif long_diff < -OVERTAKE_DETECT_MARGIN:
			order_state = -1
		if _relative_order.has(key):
			var previous_state: int = _relative_order[key]
			if order_state == 0:
				order_state = previous_state
			elif previous_state == 1 and order_state == -1 and race_started and not has_finished:
				if absf(total_distance - other.total_distance) < track_length * 0.5:
					overtakes_made += 1
					overtake_completed.emit(self, other)
					if _drv_overtake_boost_pct > 0.0:
						_overtake_boost_timer = DriverDatabase.ON_OVERTAKE_BOOST_TIME
						_passive_notify_cooldown = 0.0
						_notify_driver_passive("overtake_boost")
		_relative_order[key] = order_state

		# 0) Temiz hava / yakın takip (aynı döngüde, ek maliyetsiz)
		if long_diff > 0.0 and abs_lat < AIR_LANE_LATERAL:
			if long_diff <= CLEAN_AIR_RANGE:
				clean_air = false
			if long_diff <= CLOSE_FOLLOW_RANGE:
				close_following = true

		# 1) Hava koridoru
		if long_diff >= SLIP_MIN_GAP and long_diff <= SLIP_MAX_GAP and abs_lat < SLIP_LATERAL:
			var intensity: float = lerpf(1.0, 0.55, (long_diff - SLIP_MIN_GAP) / (SLIP_MAX_GAP - SLIP_MIN_GAP))
			if intensity > slipstream_intensity:
				slipstream_intensity = intensity
				is_in_slipstream = true

		# 2) Overtake modu yaklaşma koşulu
		if long_diff >= OVERTAKE_MIN_GAP and long_diff <= OVERTAKE_MAX_GAP and abs_lat < OVERTAKE_LATERAL:
			overtake_candidate = true

		# 3) Savunma / bloklama: öndeki aracın içinden geçilemez.
		if long_diff >= BLOCK_MIN_GAP and long_diff <= BLOCK_MAX_GAP and abs_lat < BLOCK_LATERAL:
			if current_speed >= other.current_speed:
				is_blocked = true
				_block_speed = minf(_block_speed, other.current_speed)
			if long_diff < CAR_LENGTH and absf(long_diff) >= CONTACT_LONG:
				_shift_distance(-(CAR_LENGTH - long_diff))

		# 4) Yan yana temas: yumuşak yana itme, iç içe geçme yok.
		if absf(long_diff) < CONTACT_LONG and abs_lat < CONTACT_LATERAL:
			var penetration: float = CONTACT_LATERAL - abs_lat
			var direction: float = -signf(lat_diff_m)
			if direction == 0.0:
				direction = 1.0 if get_instance_id() > key else -1.0
			# Rakip pist kenarına sıkıştıysa (kendi tarafına itilemiyorsa) payın tamamını üstlen.
			var share: float = 0.5
			if absf(other.lateral_pos) >= 0.999 and signf(other.lateral_pos) == -direction:
				share = 1.0
			lateral_pos = clampf(lateral_pos + direction * penetration * share / _usable_half_width, -1.0, 1.0)
			if signf(lateral_velocity) != direction:
				lateral_velocity = direction * 1.2
			_contact_timer = 0.3
			var loss: float = CONTACT_SPEED_LOSS * _part_contact_loss_mult * _card_contact_loss_mult * _drv_contact_loss_mult
			current_speed = maxf(current_speed * (1.0 - loss * delta), 0.0)

	is_clean_air = clean_air
	is_close_following = close_following

	# Otomatik Overtake modu şarjı (virajda değilken, bekleme süresi bittiyse).
	if not is_overtake_mode and not has_finished:
		var straight_enough: bool = spline.get_curvature_at(distance_on_track) < OVERTAKE_MAX_CURVATURE
		if overtake_candidate and straight_enough and overtake_cooldown <= 0.0 and race_started:
			overtake_charge = minf(overtake_charge + delta / OVERTAKE_CHARGE_TIME * _card_charge_mult, 1.0)
			if overtake_charge >= 1.0:
				_activate_overtake_mode()
		else:
			overtake_charge = maxf(overtake_charge - delta / 1.2, 0.0)


# ==============================================================================
# İÇ MANTIK
# ==============================================================================
func _activate_overtake_mode() -> void:
	is_overtake_mode = true
	overtake_charge = 0.0
	_overtake_duration_total = OVERTAKE_DURATION * _part_ers_duration_mult * get_modifier_multiplier("ers_power") + _card_overtake_duration_add + _drv_overtake_duration_add
	overtake_timer = _overtake_duration_total
	overtake_mode_triggered.emit(self)


func _update_overtake_state(dt: float) -> void:
	if is_overtake_mode:
		overtake_timer -= dt
		if overtake_timer <= 0.0:
			overtake_timer = 0.0
			is_overtake_mode = false
			overtake_cooldown = OVERTAKE_COOLDOWN
	elif overtake_cooldown > 0.0:
		# MGU-K kartı: bekleme sayacı daha hızlı akar (gerçek süre = OVERTAKE_COOLDOWN · çarpan).
		# Böylece HUD'daki "BEKLEME" barı (overtake_cooldown / OVERTAKE_COOLDOWN) doğru kalır.
		overtake_cooldown = maxf(overtake_cooldown - dt / maxf(_card_cooldown_mult * _part_ers_cooldown_mult * _drv_cooldown_mult, 0.1), 0.0)


func _update_modifiers(dt: float) -> void:
	for i: int in range(active_modifiers.size() - 1, -1, -1):
		var modifier: Dictionary = active_modifiers[i]
		if float(modifier["duration"]) <= 0.0:
			continue
		modifier["remaining"] = float(modifier["remaining"]) - dt
		if float(modifier["remaining"]) <= 0.0:
			active_modifiers.remove_at(i)


func _apply_steering(dt: float) -> void:
	var speed_ratio: float = clampf(current_speed / LATERAL_SPEED_REF, 0.0, 1.0)
	var max_lateral: float = lerpf(LATERAL_SPEED_LOW, LATERAL_SPEED_HIGH, speed_ratio) * _card_agility_mult * _part_agility_mult
	if current_speed < 1.0:
		max_lateral = 0.0
	if absf(steer_input) > 0.02:
		lateral_velocity = move_toward(lateral_velocity, steer_input * max_lateral, LATERAL_ACCEL * _card_agility_mult * _part_agility_mult * dt)
	else:
		# Tuş bırakıldığında araç olduğu yerde kalır (şeride/merkeze çekilmez).
		lateral_velocity = move_toward(lateral_velocity, 0.0, LATERAL_RELEASE_DECEL * _card_agility_mult * _part_agility_mult * dt)
	var lateral_cap: float = LATERAL_SPEED_HIGH * 1.2 * _card_agility_mult * _part_agility_mult
	lateral_velocity = clampf(lateral_velocity, -lateral_cap, lateral_cap)

	lateral_pos += lateral_velocity / _usable_half_width * dt
	if lateral_pos > 1.0:
		lateral_pos = 1.0
		lateral_velocity = minf(lateral_velocity, 0.0)
	elif lateral_pos < -1.0:
		lateral_pos = -1.0
		lateral_velocity = maxf(lateral_velocity, 0.0)
	is_on_kerb = absf(lateral_pos) > KERB_THRESHOLD


func _update_speed(dt: float) -> void:
	var top: float = get_effective_top_speed()
	# Fren: pilot pasifi + Karbon Fren Diskleri kartı fren noktasını geciktirir.
	var decel: float = BASE_BRAKE_DECEL * get_modifier_multiplier("braking") * (1.0 + _part_late_braking + _card_late_braking)
	var corner_scale: float = minf(_part_corner_mult * _card_corner_mult * _get_clean_air_mult(), MAX_TOTAL_CORNER_MULT) * get_modifier_multiplier("cornering") * pace_multiplier * cornering_multiplier
	var target: float = _compute_target_speed(top, corner_scale, decel)
	if has_finished:
		target *= FINISHED_PACE_FACTOR

	if current_speed > target + 0.05:
		var corner_limited: bool = target < top - 0.5
		if corner_limited:
			current_speed = maxf(target, current_speed - decel * dt)
			is_braking = true
		else:
			current_speed = maxf(target, current_speed - COAST_DECEL * dt)
			is_braking = false
	else:
		is_braking = false
		var accel_bonus: float = 0.0
		if is_in_slipstream:
			accel_bonus += SLIP_ACCEL_BONUS * slipstream_intensity * _card_slip_mult * _part_slip_mult * _drv_slip_mult
		if is_overtake_mode:
			accel_bonus += OVERTAKE_ACCEL_BONUS * _part_ers_power_mult
		var launch: float = BASE_LAUNCH_ACCEL * _part_accel_mult * get_modifier_multiplier("acceleration") * (1.0 + accel_bonus) * _card_accel_mult * _get_driver_accel_mult()
		current_speed = minf(target, current_speed + _accel_at(current_speed, top, launch) * dt)

	if is_on_kerb and current_speed > 0.0:
		current_speed = maxf(current_speed - KERB_DRAG * _card_kerb_loss_mult * _part_kerb_loss_mult * _drv_kerb_loss_mult * dt, 0.0)
	if is_blocked and current_speed > _block_speed:
		current_speed = _block_speed

	# Pilot geç frenlemesi (Verstappen, Leclerc, Sainz, Tsunoda...): fren bölgesi başlangıcı telemetriye,
	# fren bölgesi bitişi viraj çıkışı ivmesine bağlanır (gerçekçi küçük ek ivme, 1.2 sn).
	if late_braking_bonus >= 0.05:
		if is_braking and not _was_braking and current_speed > 30.0:
			_notify_driver_passive("late_braking")
		elif not is_braking and _was_braking:
			_corner_exit_timer = CORNER_EXIT_TIME
	_was_braking = is_braking


## Mevcut nokta + ileri bakışlı fren zarfı: v_izin = sqrt(v_viraj² + 2·a_fren·s)
func _compute_target_speed(top: float, corner_scale: float, decel: float) -> float:
	var count: int = _corner_speeds.size()
	if count == 0:
		return top
	var spacing: float = spline.get_sample_spacing()
	var f: float = distance_on_track / spacing
	var index: int = int(floor(f)) % count
	var frac: float = f - floor(f)
	var own: float = lerpf(_corner_speeds[index], _corner_speeds[(index + 1) % count], frac) * corner_scale
	var target: float = minf(top, own)
	var steps: int = int(ceil(BRAKE_LOOKAHEAD / spacing))
	var two_decel: float = 2.0 * decel
	for step: int in range(1, steps + 1):
		var corner: float = minf(_corner_speeds[(index + step) % count] * corner_scale, top)
		if corner >= target:
			continue
		var distance_ahead: float = float(step) * spacing - frac * spacing
		var allowed: float = sqrt(corner * corner + two_decel * maxf(distance_ahead, 0.0))
		if allowed < target:
			target = allowed
	return target


static func _accel_at(speed: float, top: float, launch_accel: float) -> float:
	var ratio: float = speed / maxf(top * DRAG_ASYMPTOTE_FACTOR, 1.0)
	return maxf(launch_accel * (1.0 - pow(ratio, ACCEL_CURVE_EXPONENT)), MIN_ACCEL)


func _advance(dt: float) -> void:
	var move: float = current_speed * dt
	distance_on_track = spline.wrap_distance(distance_on_track + move)
	total_distance += move
	current_lap_time += dt
	_record_timing()

	var track_length: float = spline.get_total_length()
	while total_distance >= float(current_lap) * track_length:
		var overshoot: float = total_distance - float(current_lap) * track_length
		var overshoot_time: float = overshoot / maxf(current_speed, 1.0)
		var lap_time: float = maxf(current_lap_time - overshoot_time, 0.0)
		last_lap_time = lap_time
		if best_lap_time <= 0.0 or lap_time < best_lap_time:
			best_lap_time = lap_time
		var completed: int = current_lap
		current_lap += 1
		current_lap_time = overshoot_time
		lap_completed.emit(self, completed, lap_time)


func _record_timing() -> void:
	var target_index: int = int(floor((total_distance + TIMING_OFFSET) / TIMING_SPACING))
	while _timing.size() <= target_index:
		_timing.append(race_clock)


func _shift_distance(amount: float) -> void:
	distance_on_track = spline.wrap_distance(distance_on_track + amount)
	total_distance += amount


func _update_transform() -> void:
	if spline == null:
		return
	var forward: Vector3 = spline.get_forward_at(distance_on_track)
	var world_position: Vector3 = spline.get_world_position(distance_on_track, lateral_pos, TrackSpline.CAR_TRACK_MARGIN)
	var heading: float = clampf(atan2(lateral_velocity, maxf(current_speed, 6.0)), -0.3, 0.3)
	var orient: Basis = Basis(Vector3.UP, -heading) * Basis.looking_at(forward, Vector3.UP)
	if is_inside_tree():
		global_transform = Transform3D(orient, world_position)
	else:
		transform = Transform3D(orient, world_position)


# ==============================================================================
# STATLAR (Aşama 6 — parça fizik çarpanları)
# ==============================================================================
## base_stats içindeki PartManager çarpanlarını güvenlik sınırlarıyla fizik değişkenlerine aktarır.
## Eksik anahtar nötr kabul edilir (AI / eski stat sözlükleri).
func _refresh_stat_multipliers() -> void:
	_part_top_mult = _read_part_value("top_speed_mult", 1.0)
	_part_accel_mult = _read_part_value("accel_mult", 1.0)
	_part_corner_mult = _read_part_value("corner_grip_mult", 1.0)
	_part_late_braking = _read_part_value("late_braking_bonus", 0.0)
	_part_agility_mult = _read_part_value("lateral_agility_mult", 1.0)
	_part_ers_duration_mult = _read_part_value("ers_duration_mult", 1.0)
	_part_ers_power_mult = _read_part_value("ers_power_mult", 1.0)
	_part_ers_cooldown_mult = _read_part_value("ers_cooldown_mult", 1.0)
	_part_slip_mult = _read_part_value("slipstream_mult", 1.0)
	_part_contact_loss_mult = _read_part_value("contact_loss_mult", 1.0)
	_part_tire_wear_mult = _read_part_value("tire_wear_mult", 1.0)
	_part_kerb_loss_mult = _read_part_value("kerb_loss_mult", 1.0)
	_apply_driver_passives()


func _read_part_value(key: String, neutral: float) -> float:
	var value: float = float(base_stats.get(key, neutral))
	var limits: Array = PART_LIMITS.get(key, [neutral, neutral])
	return clampf(value, float(limits[0]), float(limits[1]))


## O anki parça fizik çarpanları (HUD / test / hata ayıklama).
func get_part_multipliers() -> Dictionary:
	return {
		"top_speed_mult": _part_top_mult,
		"accel_mult": _part_accel_mult,
		"corner_grip_mult": _part_corner_mult,
		"late_braking_bonus": _part_late_braking,
		"lateral_agility_mult": _part_agility_mult,
		"ers_duration_mult": _part_ers_duration_mult,
		"ers_power_mult": _part_ers_power_mult,
		"ers_cooldown_mult": _part_ers_cooldown_mult,
		"slipstream_mult": _part_slip_mult,
		"contact_loss_mult": _part_contact_loss_mult,
		"tire_wear_mult": _part_tire_wear_mult,
		"kerb_loss_mult": _part_kerb_loss_mult,
	}


# ==============================================================================
# PİST KALİBRASYONU (her pist için bir kez, tüm araçlarca paylaşılır)
# ==============================================================================
## Seviye 1 referans aracın pistin hedef tur süresini tutturacağı aero katsayısını bulur.
## Dönen: {grip (mekanik), aero, top_speed (m/sn), corner_speeds (PackedFloat32Array,
##         azami hızla sınırsız), simulated_lap_time, target_lap_time}
static func get_track_calibration(track_spline: TrackSpline, data: Dictionary) -> Dictionary:
	var track_key: String = "%s_%d" % [String(data.get("id", "track")), track_spline.get_sample_count()]
	if _calibration_cache.has(track_key):
		return _calibration_cache[track_key]

	var kappas: PackedFloat32Array = track_spline.get_kappa_samples()
	var spacing: float = track_spline.get_sample_spacing()
	var target_time: float = clampf(float(data.get("target_lap_time_sec", 75.0)), 60.0, 90.0)
	var top: float = BASE_TOP_SPEED_KMH / 3.6
	var grip: float = MECHANICAL_GRIP
	var aero: float = 0.0

	if _simulate_lap(kappas, spacing, top, grip, 0.0) <= target_time:
		# Aero olmadan bile hızlı (dar, yavaş pist): mekanik tutuşu düşür.
		grip = _solve_mechanical_grip(kappas, spacing, top, target_time)
		if _simulate_lap(kappas, spacing, top, GRIP_MIN, 0.0) < target_time:
			grip = GRIP_MIN
			top = _solve_top_speed(kappas, spacing, grip, 0.0, target_time, MIN_TOP_SPEED_KMH / 3.6, BASE_TOP_SPEED_KMH / 3.6)
	elif _simulate_lap(kappas, spacing, top, grip, AERO_MAX) > target_time:
		# Tutuş yetmiyor: azami hızı gerçekçi sınır içinde artır.
		aero = AERO_MAX
		top = _solve_top_speed(kappas, spacing, grip, aero, target_time, BASE_TOP_SPEED_KMH / 3.6, MAX_TOP_SPEED_KMH / 3.6)
	else:
		aero = _solve_aero(kappas, spacing, top, grip, target_time)

	var corner_speeds: PackedFloat32Array = PackedFloat32Array()
	corner_speeds.resize(kappas.size())
	for i: int in range(kappas.size()):
		corner_speeds[i] = _corner_speed(kappas[i], grip, aero)

	var result: Dictionary = {
		"grip": grip,
		"aero": aero,
		"top_speed": top,
		"corner_speeds": corner_speeds,
		"simulated_lap_time": _simulate_lap(kappas, spacing, top, grip, aero),
		"target_lap_time": target_time,
	}
	_calibration_cache[track_key] = result
	return result


## v² = a_mek · R / (1 - aero · R). aero · R >= 0.98 ise viraj tam gaz alınır.
static func _corner_speed(kappa: float, grip: float, aero: float) -> float:
	var radius: float = 1.0 / maxf(kappa, 0.000001)
	var denominator: float = 1.0 - aero * radius
	if denominator <= 0.02:
		return FLAT_OUT_SPEED
	return maxf(sqrt(grip * radius / denominator), MIN_CORNER_SPEED)


static func _solve_aero(kappas: PackedFloat32Array, spacing: float, top: float, grip: float, target_time: float) -> float:
	var low: float = 0.0
	var high: float = AERO_MAX
	for _i: int in range(30):
		var mid: float = (low + high) * 0.5
		if _simulate_lap(kappas, spacing, top, grip, mid) > target_time:
			low = mid
		else:
			high = mid
	return (low + high) * 0.5


static func _solve_mechanical_grip(kappas: PackedFloat32Array, spacing: float, top: float, target_time: float) -> float:
	var low: float = GRIP_MIN
	var high: float = MECHANICAL_GRIP
	for _i: int in range(28):
		var mid: float = (low + high) * 0.5
		if _simulate_lap(kappas, spacing, top, mid, 0.0) > target_time:
			low = mid
		else:
			high = mid
	return (low + high) * 0.5


static func _solve_top_speed(kappas: PackedFloat32Array, spacing: float, grip: float, aero: float, target_time: float, low_speed: float, high_speed: float) -> float:
	var low: float = low_speed
	var high: float = high_speed
	for _i: int in range(24):
		var mid: float = (low + high) * 0.5
		if _simulate_lap(kappas, spacing, mid, grip, aero) > target_time:
			low = mid
		else:
			high = mid
	return (low + high) * 0.5


## Uçan tur simülasyonu: viraj limiti + ileri (ivme) + geri (fren) geçişleri.
static func _simulate_lap(kappas: PackedFloat32Array, spacing: float, top: float, grip: float, aero: float) -> float:
	var count: int = kappas.size()
	if count < 3:
		return 0.0
	var speeds: PackedFloat32Array = PackedFloat32Array()
	speeds.resize(count)
	for i: int in range(count):
		speeds[i] = minf(_corner_speed(kappas[i], grip, aero), top)
	for _pass: int in range(2):
		for i: int in range(count):
			var j: int = (i + 1) % count
			var v: float = speeds[i]
			var reachable: float = sqrt(v * v + 2.0 * _accel_at(v, top, BASE_LAUNCH_ACCEL) * spacing)
			if reachable < speeds[j]:
				speeds[j] = reachable
	for _pass: int in range(2):
		for i: int in range(count - 1, -1, -1):
			var j: int = (i + 1) % count
			var v_next: float = speeds[j]
			var allowed: float = sqrt(v_next * v_next + 2.0 * BASE_BRAKE_DECEL * spacing)
			if allowed < speeds[i]:
				speeds[i] = allowed
	var time: float = 0.0
	for i: int in range(count):
		var avg: float = (speeds[i] + speeds[(i + 1) % count]) * 0.5
		time += spacing / maxf(avg, 1.0)
	return time
