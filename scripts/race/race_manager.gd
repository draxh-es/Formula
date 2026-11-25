class_name RaceManager
extends Node3D
## F1 AutoRace PC — Ana yarış sahnesi yöneticisi (Aşama 4 + Aşama 5 yetenek kartları).
##
## Akış: KURULUM -> 5 IŞIK START -> YARIŞ -> BİTİŞ (sonuç ekranı).
## Aşama 5 kart akışı:
##   • Normal yarış: her turda pistin her kart kapısında (card_gate_ratios) bir kez seçim açılır.
##   • Gerçek GP: yalnızca 5., 10., 15. ... turlarda ilk kapıda açılır; diğer turlarda
##     3D kapı kemerleri gizlidir.
##   • Seçim sırasında get_tree().paused = true (ESC duraklatma menüsü açılmaz). Simülasyon
##     _process içinde min(delta, 0.05) ile ilerlediği ve duraklatmada hiç çalışmadığı için
##     kronometreler ve fizik delta'sı sıçramaz.
## Sonraki aşamaların bağlanma noktaları:
##   • Aşama 12–13 pit / bayraklar: race_state ve _process içindeki güncelleme sırası.
##   • Görevler / ödüller: race_finished sinyali (sonuç tablosu ile).
##
## Duraklatma: get_tree().paused = true. Yönetici PROCESS_MODE_ALWAYS'tir ve simülasyonu
## duraklatılmışken kendisi durdurur; böylece duraklatma, kart ve sonuç panelleri çalışmaya devam eder.

signal race_started_signal()
signal race_lap_completed(car: F1Car, completed_lap: int, lap_time: float)
signal race_finished(results: Array[Dictionary])
signal card_gate_reached(gate_index: int, lap: int)
signal card_chosen(card: Dictionary)

enum RaceState { SETUP, LIGHTS, RACING, FINISHED }

const MAIN_MENU_SCENE: String = "res://scenes/main.tscn"
const DEFAULT_CAR_COUNT: int = 8
const DEFAULT_LAPS: int = 5
const LIGHTS_INITIAL_DELAY: float = 1.2
const LIGHT_INTERVAL: float = 0.7
const LIGHTS_OUT_MIN: float = 0.4
const LIGHTS_OUT_MAX: float = 1.0
const TOWER_UPDATE_INTERVAL: float = 0.1
const MINIMAP_UPDATE_INTERVAL: float = 1.0 / 30.0
const TOWER_COMPACT_TOP: int = 3
const TOWER_COMPACT_WINDOW: int = 6
const RESULTS_DELAY: float = 2.0
const DEFAULT_GP_CARD_INTERVAL: int = 5
const CARD_CHOICE_COUNT: int = 3
const SKILL_BADGE_LIMIT: int = 8
const TIMED_ROW_POOL: int = 4

const PODIUM_COLORS: Array[Color] = [Color(1.0, 0.82, 0.2), Color(0.80, 0.82, 0.86), Color(0.80, 0.52, 0.28)]

var race_state: int = RaceState.SETUP
var race_config: Dictionary = {}
var track_data: Dictionary = {}
var spline: TrackSpline = null
var builder: TrackBuilder3D = null
var cars: Array[F1Car] = []
var standings: Array[F1Car] = []
var player: F1Car = null
var camera: ChaseCamera = null
var total_laps: int = DEFAULT_LAPS
var race_time: float = 0.0

var _original_config: Dictionary = {}
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _lights_timer: float = 0.0
var _lights_lit: int = 0
var _lights_out_delay: float = 0.7
var _fastest_lap: float = 0.0
var _fastest_lap_car: F1Car = null
var _results: Array[Dictionary] = []
var _tower_timer: float = 0.0
var _minimap_timer: float = 0.0

# Yetenek kartları (Aşama 5)
var card_manager: CardEffectManager = null
var remaining_rerolls: int = 0
var triggered_gates_this_lap: Array[int] = []
var _is_gp: bool = false
var _gp_card_interval: int = DEFAULT_GP_CARD_INTERVAL
var _gate_ratios: Array[float] = []
var _prev_player_ratio: float = 0.0
var _card_selection_open: bool = false
var _current_choices: Array[Dictionary] = []
var _current_lap_info: String = ""
var _card_overlay: CardSelectionOverlay
var _skills_panel: PanelContainer
var _gp_card_label: Label
var _card_count_label: Label
var _card_badges_row: HBoxContainer
var _card_empty_hint: Label
var _timed_rows: Array[Dictionary] = []
var _shown_card_count: int = -1

# HUD
var _hud_root: Control
var _position_label: Label
var _position_total_label: Label
var _lap_label: Label
var _lap_timer_label: Label
var _tower_rows: Array[Dictionary] = []
var _tower_separator: Control
var _track_info_label: Label
# Pilot (Aşama 7)
var _driver_data: Dictionary = {}
# Yarış sonu ödülleri (Aşama 8) — yalnızca 1 kez hesaplanır.
var rewards_claimed: bool = false
var _rewards: Dictionary = {}
# Aşama 10: bu yarışta tamamlanan görevler.
var completed_missions_this_race: Array[Dictionary] = []
# Aşama 11: kariyer / lig seçenekleri ve yarış sonu ilerleme özeti.
var _grid_options: Dictionary = {}
var _career_stage_data: Dictionary = {}
var _progression: Dictionary = {}
var _driver_passive_label: Label
var _driver_passive_tween: Tween
var _minimap: RaceMiniMap
var _telemetry: CarTelemetryPanel
var _flash_box: VBoxContainer
var _lights_panel: PanelContainer
var _light_bulbs: Array[Panel] = []
var _pause_panel: Control
var _results_panel: Control
var _style_row_normal: StyleBoxFlat
var _style_row_player: StyleBoxFlat
var _style_bulb_off: StyleBoxFlat
var _style_bulb_on: StyleBoxFlat


# ==============================================================================
# YAŞAM DÖNGÜSÜ
# ==============================================================================
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	_read_config()

	builder = TrackBuilder3D.new()
	builder.name = "TrackBuilder"
	add_child(builder)
	spline = builder.build_track(track_data)
	if spline == null:
		push_error("RaceManager: pist oluşturulamadı.")
		return
	_gate_ratios = spline.get_card_gate_ratios()

	camera = ChaseCamera.new()
	add_child(camera)
	camera.make_current()

	# Yetenek kartı motoru ve VIP yenileme hakları (yarış başına).
	card_manager = CardEffectManager.new()
	remaining_rerolls = int(GameState.get_vip_bonuses().get("card_rerolls", 0))

	_create_grid()
	camera.set_target(player)
	_build_hud()
	EventBus.mission_completed.connect(_on_mission_completed)
	_update_card_gate_visibility()
	_update_standings()
	_refresh_tower()
	_begin_lights()
	print("[Yarış] %s • %d araç • %d tur • mod: %s • kart kapısı: %d • yenileme: %d" % [
		String(track_data.get("name", "")), cars.size(), total_laps, String(race_config.get("mode", "")), _gate_ratios.size(), remaining_rerolls])


func _process(delta: float) -> void:
	if spline == null or get_tree().paused:
		return
	var dt: float = minf(delta, 0.05)

	if race_state == RaceState.LIGHTS:
		_update_lights(dt)
	elif race_state == RaceState.RACING or race_state == RaceState.FINISHED:
		race_time += dt

	for car: F1Car in cars:
		car.process_car_interactions(cars, dt)
	for car: F1Car in cars:
		car.physics_step(dt, cars)
	camera.update_camera(dt)

	_update_standings()
	_update_hud(dt)
	_check_card_gates()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause_race"):
		get_viewport().set_input_as_handled()
		if _results_panel != null and _results_panel.visible:
			return
		# Kart seçimi açıkken duraklatma menüsü açılmaz.
		if _card_selection_open:
			return
		_set_paused(not get_tree().paused)


# ==============================================================================
# KURULUM
# ==============================================================================
func _read_config() -> void:
	var config: Dictionary = GameState.get_pending_race()
	_original_config = config.duplicate(true)
	var mode: String = String(config.get("mode", "normal"))
	var mode_enum: int = GameConstants.RaceMode.GRAND_PRIX if mode == "grand_prix" else GameConstants.RaceMode.NORMAL
	var mode_config: Dictionary = GameConstants.get_race_mode_config(mode_enum)

	var car_count: int = int(config.get("car_count", int(mode_config.get("car_count", DEFAULT_CAR_COUNT))))
	car_count = clampi(car_count, 2, 22)

	# Aşama 11: rastgele pist (25 pist), üst üste aynı pist gelmez.
	var track_id: String = String(config.get("track_id", "random"))
	if track_id.is_empty() or track_id == "random" or not TrackDatabase.has_track(track_id):
		track_data = TrackDatabase.get_random_track(GameState.last_track_id)
	else:
		track_data = TrackDatabase.get_track_by_id(track_id)
	GameState.last_track_id = String(track_data.get("id", ""))

	var laps: int = int(config.get("total_laps", DEFAULT_LAPS if mode == "normal" else -1))
	if laps <= 0:
		laps = int(track_data.get("gp_laps", 50))
	total_laps = maxi(laps, 1)

	_is_gp = mode_enum == GameConstants.RaceMode.GRAND_PRIX
	_gp_card_interval = maxi(int(mode_config.get("card_interval_laps", DEFAULT_GP_CARD_INTERVAL)), 1) if _is_gp else 1

	# Aşama 11: yarış türü (career / league / gp) ve AI tempo / boss seçenekleri.
	var race_type: String = String(config.get("race_type", "gp" if _is_gp else "league"))
	race_config = {
		"mode": mode,
		"race_type": race_type,
		"career_stage": int(config.get("career_stage", 0)),
		"track_id": String(track_data.get("id", "")),
		"car_count": car_count,
		"total_laps": total_laps,
	}
	_grid_options = {}
	if race_type == "career":
		_career_stage_data = CareerDatabase.get_stage(int(race_config["career_stage"]))
		_grid_options = {
			"ai_pace_min": float(_career_stage_data["ai_pace_min"]),
			"ai_pace_max": float(_career_stage_data["ai_pace_max"]),
			"boss_driver_id": String(_career_stage_data["boss_driver_id"]),
		}
	elif race_type == "league":
		_grid_options = LeagueManager.get_league_ai_pace_range(GameState.get_current_league_index())


func _create_grid() -> void:
	# Aşama 7: oyuncu aktif pilotun kimliği ve (ayar açıksa) takım renkleriyle; aynı pilot AI gridinde olmaz.
	_driver_data = GameState.get_active_driver_data()
	var grid: Array[Dictionary] = RaceGridData.build_grid(int(race_config["car_count"]), GameState.player_name, _driver_data, _grid_options)
	for entry: Dictionary in grid:
		var car: F1Car = F1Car.new()
		add_child(car)
		var is_player_entry: bool = bool(entry.get("is_player", false))
		car.configure_identity(String(entry["id"]), String(entry["name"]), String(entry["short_name"]), String(entry["team_name"]),
			entry["primary_color"], entry["secondary_color"], entry["helmet_color"])
		car.grid_position = int(entry["grid_position"])
		car.setup(spline, track_data, is_player_entry)
		if not is_player_entry:
			car.set_ai_driver(F1AIDriver.from_grid_entry(entry))
		var slot: Vector2 = TrackBuilder3D.get_grid_slot(car.grid_position)
		car.set_grid_start(slot.x, slot.y)
		car.lap_completed.connect(_on_car_lap_completed)
		if is_player_entry:
			player = car
			car.set_card_manager(card_manager)
			car.overtake_completed.connect(_on_player_overtake)
			car.overtake_mode_triggered.connect(_on_player_overtake_mode)
			car.driver_passive_triggered.connect(_on_driver_passive_triggered)
		cars.append(car)


# ==============================================================================
# 5 IŞIKLI START
# ==============================================================================
func _begin_lights() -> void:
	race_state = RaceState.LIGHTS
	_lights_timer = 0.0
	_lights_lit = 0
	_lights_out_delay = _rng.randf_range(LIGHTS_OUT_MIN, LIGHTS_OUT_MAX)
	_set_lights(0)


func _update_lights(dt: float) -> void:
	_lights_timer += dt
	var should_be_lit: int = clampi(int(floor((_lights_timer - LIGHTS_INITIAL_DELAY) / LIGHT_INTERVAL)) + 1, 0, 5)
	if should_be_lit != _lights_lit:
		_lights_lit = should_be_lit
		_set_lights(_lights_lit)
	var all_lit_time: float = LIGHTS_INITIAL_DELAY + LIGHT_INTERVAL * 4.0
	if _lights_lit == 5 and _lights_timer >= all_lit_time + LIGHT_INTERVAL + _lights_out_delay:
		_lights_out()


func _lights_out() -> void:
	_set_lights(0)
	race_state = RaceState.RACING
	race_time = 0.0
	triggered_gates_this_lap.clear()
	_prev_player_ratio = _get_player_ratio()
	for car: F1Car in cars:
		car.start_race()
	UiKit.flash_message(_flash_box, "IŞIKLAR SÖNDÜ!", UiKit.COLOR_SUCCESS, 1.2)
	var tween: Tween = _lights_panel.create_tween()
	tween.tween_interval(1.2)
	tween.tween_property(_lights_panel, "modulate:a", 0.0, 0.5)
	tween.tween_callback(func() -> void: _lights_panel.visible = false)
	race_started_signal.emit()


func _set_lights(count: int) -> void:
	builder.set_start_lights(count)
	for i: int in range(_light_bulbs.size()):
		_light_bulbs[i].add_theme_stylebox_override("panel", _style_bulb_on if i < count else _style_bulb_off)


# ==============================================================================
# YARIŞ OLAYLARI
# ==============================================================================
func _on_car_lap_completed(car: F1Car, completed_lap: int, lap_time: float) -> void:
	race_lap_completed.emit(car, completed_lap, lap_time)
	if car == player and race_state == RaceState.RACING:
		GameState.record_mission_progress("laps_completed", 1)
		if _is_gp:
			GameState.record_mission_progress("gp_laps_completed", 1)
	if race_state == RaceState.SETUP or race_state == RaceState.LIGHTS:
		return

	var new_fastest: bool = _fastest_lap <= 0.0 or lap_time < _fastest_lap
	if new_fastest:
		_fastest_lap = lap_time
		_fastest_lap_car = car

	if completed_lap >= total_laps and not car.has_finished:
		car.mark_finished(race_time)
		if car == player:
			_on_player_finished()
			return

	if car == player:
		if new_fastest:
			UiKit.flash_message(_flash_box, "EN HIZLI TUR  %s" % UiKit.format_lap_time(lap_time), Color(0.75, 0.35, 1.0))
		elif completed_lap + 1 == total_laps:
			UiKit.flash_message(_flash_box, "SON TUR", UiKit.COLOR_PLAYER)
		else:
			UiKit.flash_message(_flash_box, "YENİ TUR  %d/%d" % [completed_lap + 1, total_laps], UiKit.COLOR_TEXT)
		_on_player_new_lap()


## Oyuncu yeni bir tura başladı: kapı listesi sıfırlanır, Yarış Ritmi kademesi artar,
## GP modunda kapı kemerlerinin görünürlüğü yeni tura göre güncellenir.
func _on_player_new_lap() -> void:
	triggered_gates_this_lap.clear()
	if card_manager != null and card_manager.on_player_lap_completed(player):
		UiKit.flash_message(_flash_box, "YARIŞ RİTMİ  x%d" % card_manager.get_rhythm_stacks(), SkillCardDatabase.get_category_color(SkillCardDatabase.CATEGORY_CUMULATIVE), 0.8)
	_update_card_gate_visibility()


func _on_player_overtake(_car: F1Car, _target: F1Car) -> void:
	UiKit.flash_message(_flash_box, "+1 SOLLAMA", UiKit.COLOR_SUCCESS)
	if card_manager != null and card_manager.on_player_overtake(player):
		UiKit.flash_message(_flash_box, "SOLLAMA İVMESİ!", SkillCardDatabase.get_category_color(SkillCardDatabase.CATEGORY_TRIGGER), 0.7)
	# Aşama 10: sollama görevleri (toplam + tek yarıştaki en yüksek).
	GameState.record_mission_progress("overtakes", 1)
	GameState.record_mission_progress("single_race_overtakes", player.overtakes_made, true)


## Aşama 10: görev tamamlandığında oyunu bozmayan kısa HUD bildirimi.
func _on_mission_completed(mission: Dictionary) -> void:
	completed_missions_this_race.append(mission.duplicate(true))
	if _flash_box != null:
		UiKit.flash_message(_flash_box, "★ GÖREV TAMAMLANDI: %s" % String(mission.get("title", "")), MissionDatabase.get_mission_color(mission), 1.1)


## Sonuç ekranı: TAMAMLANAN GÖREVLER (X) + Görevlere Git.
func _build_completed_missions_row() -> Control:
	var panel: PanelContainer = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.make_style(Color(0.05, 0.14, 0.08), 8, UiKit.COLOR_SUCCESS, 1, 12, 6))
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	panel.add_child(row)
	var titles: PackedStringArray = PackedStringArray()
	for mission: Dictionary in completed_missions_this_race:
		titles.append(String(mission.get("title", "")))
	var label: Label = UiKit.make_label("TAMAMLANAN GÖREVLER (%d):  %s" % [completed_missions_this_race.size(), "  •  ".join(titles)], 13, UiKit.COLOR_SUCCESS, true)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.clip_text = true
	row.add_child(label)
	var button: Button = UiKit.make_button("Görevlere Git", _go_to_missions, false, 13, 32.0)
	button.custom_minimum_size.x = 150.0
	row.add_child(button)
	return panel


func _go_to_missions() -> void:
	GameState.requested_menu_tab = "missions"
	_go_to_menu()


## Pilot özel pasifi tetiklendi: hız göstergesinin üstünde kısa telemetri etiketi.
func _on_driver_passive_triggered(_car: F1Car, passive_id: String) -> void:
	var texts: Dictionary = {
		"late_braking": "GEÇ FRENLEME",
		"overtake_boost": "SOĞUKKANLI GEÇİŞ  +İVME",
		"start_launch": "START KALKIŞI",
		"clean_air": "TEMİZ HAVA TEMPOSU",
	}
	var text: String = String(texts.get(passive_id, "PİLOT YETENEĞİ"))
	var special: String = String(_driver_data.get("special_name", ""))
	if not special.is_empty() and passive_id == "late_braking":
		text = "%s  •  %s" % [text, special]
	_driver_passive_label.text = "▸ " + text
	var color: Color = GameConstants.get_rarity_color(int(_driver_data.get("rarity", 0)))
	_driver_passive_label.add_theme_color_override("font_color", color)
	_driver_passive_label.add_theme_color_override("font_outline_color", color)
	if _driver_passive_tween != null and _driver_passive_tween.is_valid():
		_driver_passive_tween.kill()
	_driver_passive_label.modulate = Color(1.0, 1.0, 1.0, 1.0)
	_driver_passive_tween = _driver_passive_label.create_tween()
	_driver_passive_tween.tween_interval(1.1)
	_driver_passive_tween.tween_property(_driver_passive_label, "modulate:a", 0.0, 0.4)


func _on_player_overtake_mode(_car: F1Car) -> void:
	UiKit.flash_message(_flash_box, "OVERTAKE / DRS", UiKit.COLOR_OVERTAKE, 0.7)


func _on_player_finished() -> void:
	race_state = RaceState.FINISHED
	_update_card_gate_visibility()
	# Oyuncu aracı soğuma turunda AI kontrolüne geçer.
	player.input_enabled = false
	player.set_ai_driver(F1AIDriver.new(1.0, 1.0, 0.3, 0.2, 0.0, 1))
	_results = _compute_results()
	var player_position: int = 0
	for result: Dictionary in _results:
		if result["car"] == player:
			player_position = int(result["position"])
	# Kariyer istatistikleri (total_races, wins, podiums, total_overtakes) + Aşama 8 ödülleri (1 kez).
	if not rewards_claimed:
		GameState.record_race_result(player_position, player.overtakes_made)
	_claim_race_rewards(player_position)
	UiKit.flash_message(_flash_box, "YARIŞ BİTTİ  •  P%d" % player_position, UiKit.COLOR_PLAYER, 1.6)
	race_finished.emit(_results)
	var tween: Tween = create_tween()
	tween.tween_interval(RESULTS_DELAY)
	tween.tween_callback(_show_results)


## Bitirenler gerçek süreleriyle, bitirmeyenler kalan mesafe / mevcut ortalama hızla tahmin edilir.
func _compute_results() -> Array[Dictionary]:
	var track_length: float = spline.get_total_length()
	var race_distance: float = float(total_laps) * track_length
	var results: Array[Dictionary] = []
	for car: F1Car in cars:
		var time: float = car.finish_time
		var estimated: bool = false
		if not car.has_finished:
			var remaining: float = maxf(race_distance - car.total_distance, 0.0)
			var average_speed: float = 0.0
			if car.last_lap_time > 0.0:
				average_speed = track_length / car.last_lap_time
			elif race_time > 0.0:
				average_speed = maxf(car.total_distance, 1.0) / race_time
			average_speed = maxf(average_speed, 20.0)
			time = race_time + remaining / average_speed
			estimated = true
		results.append({
			"car": car,
			"time": time,
			"estimated": estimated,
			"best_lap": car.best_lap_time,
			"overtakes": car.overtakes_made,
		})
	results.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["time"]) < float(b["time"]))
	for i: int in range(results.size()):
		results[i]["position"] = i + 1
	return results


# ==============================================================================
# YETENEK KARTLARI (Aşama 5)
# ==============================================================================
func _get_player_ratio() -> float:
	if player == null or spline == null:
		return 0.0
	return clampf(player.distance_on_track / maxf(spline.get_total_length(), 1.0), 0.0, 1.0)


## Bu turda kart kapısı açılır mı? Normal: her tur. GP: yalnızca 5'in katı turlar.
func _is_card_lap(lap: int) -> bool:
	if not _is_gp:
		return true
	return lap > 0 and lap % _gp_card_interval == 0


## Bu tur ve bu kapı için seçim açılabilir mi?
func _is_gate_active(gate_index: int, lap: int) -> bool:
	if gate_index < 0 or gate_index >= _gate_ratios.size():
		return false
	if triggered_gates_this_lap.has(gate_index):
		return false
	if lap > total_laps:
		return false
	if _is_gp:
		return gate_index == 0 and _is_card_lap(lap)
	return true


func _update_card_gate_visibility() -> void:
	if builder == null:
		return
	var lap: int = player.current_lap if player != null else 1
	var show_gates: bool = not _gate_ratios.is_empty() and _is_card_lap(lap) and lap <= total_laps
	if player != null and player.has_finished:
		show_gates = false
	builder.set_card_gates_visible(show_gates)


## Her karede: oyuncunun pist oranı önceki kareyle karşılaştırılır; kapı çizgisi geçildiyse seçim açılır.
func _check_card_gates() -> void:
	var curr_ratio: float = _get_player_ratio()
	var prev_ratio: float = _prev_player_ratio
	_prev_player_ratio = curr_ratio
	if race_state != RaceState.RACING or _card_selection_open or player == null:
		return
	if player.has_finished or not player.race_started or player.total_distance < 0.0:
		return
	if _gate_ratios.is_empty() or is_equal_approx(prev_ratio, curr_ratio):
		return

	var lap: int = player.current_lap
	for gate_index: int in range(_gate_ratios.size()):
		if not _is_gate_active(gate_index, lap):
			continue
		var gate_ratio: float = _gate_ratios[gate_index]
		var crossed: bool = false
		if curr_ratio >= prev_ratio:
			crossed = prev_ratio < gate_ratio and gate_ratio <= curr_ratio
		else:
			# Start/bitiş çizgisinden sarma (aynı karede): kapı oranı ya eski tur sonunda ya yeni tur başında.
			crossed = gate_ratio > prev_ratio or gate_ratio <= curr_ratio
		if crossed:
			triggered_gates_this_lap.append(gate_index)
			card_gate_reached.emit(gate_index, lap)
			_open_card_selection(gate_index, lap)
			return


func _open_card_selection(gate_index: int, lap: int) -> void:
	_card_selection_open = true
	_current_choices = SkillCardDatabase.roll_card_choices(CARD_CHOICE_COUNT, GameState.vip_level)
	if _is_gp:
		_current_lap_info = "TUR %d • GP KART TURU • 3 KARTTAN 1'İNİ SEÇ" % lap
	elif _gate_ratios.size() > 1:
		_current_lap_info = "TUR %d • KAPI %d/%d • 3 KARTTAN 1'İNİ SEÇ" % [lap, gate_index + 1, _gate_ratios.size()]
	else:
		_current_lap_info = "TUR %d • 3 KARTTAN 1'İNİ SEÇ" % lap
	get_tree().paused = true
	_card_overlay.open_choices(_current_choices, remaining_rerolls, _current_lap_info)


func _on_card_selected(card: Dictionary) -> void:
	if not _card_selection_open:
		return
	_card_selection_open = false
	card_manager.apply_card(card, player)
	_card_overlay.close()
	_current_choices.clear()
	get_tree().paused = false
	var color: Color = card.get("rarity_color", UiKit.COLOR_TEXT)
	UiKit.flash_message(_flash_box, "%s: %s Aktif!" % [String(card.get("rarity_label", "")), String(card.get("name", ""))], color, 1.3)
	card_chosen.emit(card)
	GameState.record_mission_progress("cards_selected", 1)
	_refresh_card_badges()


func _on_reroll_requested() -> void:
	if not _card_selection_open or remaining_rerolls <= 0:
		return
	remaining_rerolls -= 1
	var exclude: Array[String] = []
	for card: Dictionary in _current_choices:
		exclude.append(String(card.get("id", "")))
	_current_choices = SkillCardDatabase.roll_card_choices(CARD_CHOICE_COUNT, GameState.vip_level, exclude)
	_card_overlay.open_choices(_current_choices, remaining_rerolls, _current_lap_info)


## GP modu sayaç metni: "Sonraki Kart: Tur 5" veya "BU TUR KART KAPISI AKTİF!".
func _get_gp_card_text() -> String:
	if player == null or _gate_ratios.is_empty():
		return ""
	var lap: int = player.current_lap
	if player.has_finished:
		return "Yarış tamamlandı"
	if _is_gate_active(0, lap):
		return "BU TUR KART KAPISI AKTİF!"
	var next_lap: int = (floori(float(lap) / float(_gp_card_interval)) + 1) * _gp_card_interval
	if next_lap > total_laps:
		return "Kart kapısı kalmadı"
	return "Sonraki Kart: Tur %d" % next_lap


# ==============================================================================
# SIRALAMA VE FARKLAR
# ==============================================================================
func _update_standings() -> void:
	standings = cars.duplicate()
	standings.sort_custom(_compare_standing)


func _compare_standing(a: F1Car, b: F1Car) -> bool:
	if a.has_finished and b.has_finished:
		return a.finish_time < b.finish_time
	if a.has_finished != b.has_finished:
		return a.has_finished
	if is_equal_approx(a.total_distance, b.total_distance):
		return a.grid_position < b.grid_position
	return a.total_distance > b.total_distance


func get_player_position() -> int:
	return standings.find(player) + 1


## Liderle zaman farkı: "LİDER", "+0.4", "+1 TUR".
func _gap_text(car: F1Car, index: int) -> String:
	if index == 0:
		return "LİDER"
	if race_state == RaceState.SETUP or race_state == RaceState.LIGHTS:
		return "GRID %d" % car.grid_position
	var leader: F1Car = standings[0]
	if car.has_finished and leader.has_finished:
		return "+%.1f" % maxf(car.finish_time - leader.finish_time, 0.0)
	var track_length: float = spline.get_total_length()
	var leader_distance: float = leader.total_distance
	if leader.has_finished:
		leader_distance = minf(leader_distance, float(total_laps) * track_length)
	var laps_down: int = int(floor((leader_distance - car.total_distance) / track_length))
	if laps_down >= 1:
		return "+%d TUR" % laps_down
	var leader_time: float = leader.get_time_at_distance(car.total_distance)
	if leader_time < 0.0:
		return "+0.0"
	return "+%.1f" % maxf(car.race_clock - leader_time, 0.0)


# ==============================================================================
# DURAKLATMA
# ==============================================================================
func _set_paused(paused: bool) -> void:
	get_tree().paused = paused
	_pause_panel.visible = paused


func _restart_race() -> void:
	# Aynı pistte yeniden başlat (rastgele seçimin kökenini koru). Kartlar/yenilemeler sıfırlanır.
	var config: Dictionary = _original_config.duplicate(true)
	config["origin_track_id"] = String(_original_config.get("origin_track_id", _original_config.get("track_id", "random")))
	config["track_id"] = String(track_data.get("id", "random"))
	GameState.set_pending_race(config)
	get_tree().paused = false
	get_tree().reload_current_scene()


func _race_again() -> void:
	# Yeni yarış: ilk seçim (rastgele ise yeni rastgele pist).
	var config: Dictionary = _original_config.duplicate(true)
	if config.has("origin_track_id"):
		config["track_id"] = config["origin_track_id"]
		config.erase("origin_track_id")
	GameState.set_pending_race(config)
	get_tree().paused = false
	get_tree().reload_current_scene()


func _go_to_menu() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)


# ==============================================================================
# HUD
# ==============================================================================
func _build_hud() -> void:
	_style_row_normal = UiKit.make_style(Color(0.08, 0.09, 0.12, 0.88), 4, UiKit.COLOR_TRANSPARENT, 0, 6, 2)
	_style_row_player = UiKit.make_style(UiKit.COLOR_PLAYER, 4, UiKit.COLOR_TRANSPARENT, 0, 6, 2)
	_style_bulb_off = UiKit.make_style(Color(0.18, 0.02, 0.02), 20, Color(0.05, 0.05, 0.05), 2, 0, 0)
	_style_bulb_on = UiKit.make_style(Color(1.0, 0.06, 0.03), 20, Color(1.0, 0.5, 0.4), 2, 0, 0)
	_style_bulb_on.shadow_color = Color(1.0, 0.1, 0.05, 0.7)
	_style_bulb_on.shadow_size = 10

	var layer: CanvasLayer = CanvasLayer.new()
	layer.name = "HUD"
	add_child(layer)
	_hud_root = UiKit.make_full_rect_root()
	layer.add_child(_hud_root)

	_build_left_panel()
	_build_minimap_panel()
	_build_lights_panel()

	_telemetry = CarTelemetryPanel.new(true)
	_hud_root.add_child(_telemetry)
	_telemetry.anchor_bottom_center(14.0)

	# Pilot pasifi telemetri etiketi (hız göstergesinin hemen üstünde, kısa ve sade).
	_driver_passive_label = UiKit.make_label("", 13, UiKit.COLOR_TEXT, true)
	_driver_passive_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_driver_passive_label.set_anchor(SIDE_LEFT, 0.5)
	_driver_passive_label.set_anchor(SIDE_RIGHT, 0.5)
	_driver_passive_label.set_anchor(SIDE_TOP, 1.0)
	_driver_passive_label.set_anchor(SIDE_BOTTOM, 1.0)
	_driver_passive_label.offset_left = -200.0
	_driver_passive_label.offset_right = 200.0
	_driver_passive_label.offset_top = -176.0
	_driver_passive_label.offset_bottom = -156.0
	_driver_passive_label.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_hud_root.add_child(_driver_passive_label)

	var hint: Label = UiKit.make_label("A/D veya ←/→: Serbest Sürüş  |  TAB: Tam Sıralama  |  ESC: Duraklat", 12, UiKit.COLOR_TEXT_DIM)
	hint.set_anchor(SIDE_TOP, 1.0)
	hint.set_anchor(SIDE_BOTTOM, 1.0)
	hint.offset_left = 18.0
	hint.offset_right = 520.0
	hint.offset_top = -34.0
	hint.offset_bottom = -12.0
	_hud_root.add_child(hint)

	_build_skills_panel()

	_flash_box = UiKit.make_flash_container()
	_hud_root.add_child(_flash_box)

	_pause_panel = _build_pause_panel()
	_hud_root.add_child(_pause_panel)
	_results_panel = Control.new()
	_results_panel.visible = false
	_hud_root.add_child(_results_panel)

	# Kart seçim ekranı HUD'un üstündeki ayrı katmanda (duraklatılmışken de çalışır).
	var card_layer: CanvasLayer = CanvasLayer.new()
	card_layer.name = "CardSelectionLayer"
	card_layer.layer = 10
	add_child(card_layer)
	_card_overlay = CardSelectionOverlay.new()
	_card_overlay.name = "CardSelectionOverlay"
	card_layer.add_child(_card_overlay)
	_card_overlay.card_selected.connect(_on_card_selected)
	_card_overlay.reroll_requested.connect(_on_reroll_requested)


func _build_left_panel() -> void:
	var panel: PanelContainer = UiKit.make_panel(UiKit.COLOR_PANEL, 10, 10, 10)
	panel.position = Vector2(14.0, 14.0)
	panel.custom_minimum_size = Vector2(286.0, 0.0)
	_hud_root.add_child(panel)
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	panel.add_child(vbox)

	# Büyük sıralama: "5 / 8"
	var position_row: HBoxContainer = HBoxContainer.new()
	position_row.add_theme_constant_override("separation", 6)
	var p_label: Label = UiKit.make_label("P", 22, UiKit.COLOR_TEXT_DIM, true)
	p_label.size_flags_vertical = Control.SIZE_SHRINK_END
	position_row.add_child(p_label)
	_position_label = UiKit.make_label("-", 44, UiKit.COLOR_PLAYER, true)
	position_row.add_child(_position_label)
	_position_total_label = UiKit.make_label("/ %d" % cars.size(), 22, UiKit.COLOR_TEXT_DIM, true)
	_position_total_label.size_flags_vertical = Control.SIZE_SHRINK_END
	position_row.add_child(_position_total_label)
	vbox.add_child(position_row)

	# Tur | süre barı
	var lap_bar: PanelContainer = PanelContainer.new()
	lap_bar.add_theme_stylebox_override("panel", UiKit.make_style(Color(0.04, 0.05, 0.07, 0.9), 5, UiKit.COLOR_ACCENT, 0, 10, 4))
	var lap_row: HBoxContainer = HBoxContainer.new()
	lap_row.add_theme_constant_override("separation", 10)
	_lap_label = UiKit.make_label("TUR 1/%d" % total_laps, 16, UiKit.COLOR_TEXT, true)
	_lap_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lap_row.add_child(_lap_label)
	lap_row.add_child(UiKit.make_label("|", 16, UiKit.COLOR_TEXT_DIM))
	_lap_timer_label = UiKit.make_label("0:00.00", 16, UiKit.COLOR_PLAYER, true)
	lap_row.add_child(_lap_timer_label)
	lap_bar.add_child(lap_row)
	vbox.add_child(lap_bar)

	# Canlı sıralama kulesi (tüm satırlar önceden oluşturulur, yalnızca içerik güncellenir).
	var tower: VBoxContainer = VBoxContainer.new()
	tower.add_theme_constant_override("separation", 2)
	vbox.add_child(tower)
	for i: int in range(cars.size()):
		if i == TOWER_COMPACT_TOP:
			_tower_separator = UiKit.make_label("· · ·", 11, UiKit.COLOR_TEXT_DIM, true)
			_tower_separator.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			tower.add_child(_tower_separator)
		tower.add_child(_create_tower_row())

	# Pist bilgisi + aktif pilot rozeti (ör. "EFSANEVİ • M. Verstappen")
	var info_row: HBoxContainer = HBoxContainer.new()
	info_row.add_theme_constant_override("separation", 6)
	_track_info_label = UiKit.make_label("%s  •  %s" % [String(track_data.get("name", "")), String(track_data.get("country", ""))], 12, UiKit.COLOR_TEXT_DIM, true)
	_track_info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_track_info_label.clip_text = true
	info_row.add_child(_track_info_label)
	if not _driver_data.is_empty():
		var rarity: int = int(_driver_data.get("rarity", 0))
		var badge: PanelContainer = PanelContainer.new()
		badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		badge.add_theme_stylebox_override("panel", UiKit.make_style(GameConstants.get_rarity_color(rarity), 4, UiKit.COLOR_TRANSPARENT, 0, 6, 1))
		badge.add_child(UiKit.make_label("%s • %s" % [SkillCardDatabase.get_rarity_label(rarity), DriverDatabase.get_short_display_name(_driver_data)], 10, Color(0.05, 0.05, 0.07), true))
		info_row.add_child(badge)
	vbox.add_child(info_row)
	var mode_label: Label = _make_mode_badge_label()
	if mode_label != null:
		vbox.add_child(mode_label)


func _create_tower_row() -> PanelContainer:
	var row: PanelContainer = PanelContainer.new()
	row.add_theme_stylebox_override("panel", _style_row_normal)
	row.custom_minimum_size = Vector2(0.0, 22.0)
	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 6)
	row.add_child(hbox)
	var position_label: Label = UiKit.make_label("1", 13, UiKit.COLOR_TEXT, true)
	position_label.custom_minimum_size = Vector2(22.0, 0.0)
	position_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hbox.add_child(position_label)
	var strip: ColorRect = ColorRect.new()
	strip.custom_minimum_size = Vector2(4.0, 16.0)
	strip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hbox.add_child(strip)
	var name_label: Label = UiKit.make_label("", 13, UiKit.COLOR_TEXT, true)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.clip_text = true
	hbox.add_child(name_label)
	var gap_label: Label = UiKit.make_label("", 12, UiKit.COLOR_TEXT_DIM, true)
	gap_label.custom_minimum_size = Vector2(66.0, 0.0)
	gap_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hbox.add_child(gap_label)
	_tower_rows.append({
		"row": row, "position": position_label, "strip": strip, "name": name_label, "gap": gap_label, "player_style": false,
	})
	return row


func _build_minimap_panel() -> void:
	var map_panel: PanelContainer = PanelContainer.new()
	map_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_panel.set_anchor(SIDE_LEFT, 1.0)
	map_panel.set_anchor(SIDE_RIGHT, 1.0)
	map_panel.offset_left = -266.0
	map_panel.offset_right = -14.0
	map_panel.offset_top = 14.0
	map_panel.offset_bottom = 266.0
	map_panel.add_theme_stylebox_override("panel", UiKit.make_style(Color(0.06, 0.07, 0.09, 0.85), 14, UiKit.COLOR_BORDER, 2, 6, 6))
	_minimap = RaceMiniMap.new()
	_minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_minimap.custom_minimum_size = Vector2(238.0, 238.0)
	map_panel.add_child(_minimap)
	_hud_root.add_child(map_panel)
	_minimap.set_track(spline)


func _build_lights_panel() -> void:
	_lights_panel = PanelContainer.new()
	_lights_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lights_panel.set_anchor(SIDE_LEFT, 0.5)
	_lights_panel.set_anchor(SIDE_RIGHT, 0.5)
	_lights_panel.offset_left = -150.0
	_lights_panel.offset_right = 150.0
	_lights_panel.offset_top = 18.0
	_lights_panel.offset_bottom = 90.0
	_lights_panel.add_theme_stylebox_override("panel", UiKit.make_style(Color(0.03, 0.03, 0.04, 0.92), 10, UiKit.COLOR_BORDER, 1, 14, 12))
	var row: HBoxContainer = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	_lights_panel.add_child(row)
	for i: int in range(5):
		var bulb: Panel = Panel.new()
		bulb.custom_minimum_size = Vector2(40.0, 40.0)
		bulb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bulb.add_theme_stylebox_override("panel", _style_bulb_off)
		row.add_child(bulb)
		_light_bulbs.append(bulb)
	_hud_root.add_child(_lights_panel)


## Alt sağ: Aktif Yetenekler Paneli (GP sayacı, kart sayısı, nadirlik rozetleri, süreli buff barları).
func _build_skills_panel() -> void:
	_skills_panel = PanelContainer.new()
	_skills_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skills_panel.set_anchor(SIDE_LEFT, 1.0)
	_skills_panel.set_anchor(SIDE_RIGHT, 1.0)
	_skills_panel.set_anchor(SIDE_TOP, 1.0)
	_skills_panel.set_anchor(SIDE_BOTTOM, 1.0)
	_skills_panel.offset_left = -268.0
	_skills_panel.offset_right = -14.0
	_skills_panel.offset_top = -60.0
	_skills_panel.offset_bottom = -14.0
	_skills_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_skills_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_skills_panel.add_theme_stylebox_override("panel", UiKit.make_style(Color(0.06, 0.07, 0.09, 0.84), 10, UiKit.COLOR_BORDER, 1, 10, 8))
	_hud_root.add_child(_skills_panel)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 5)
	_skills_panel.add_child(vbox)

	_gp_card_label = UiKit.make_label("", 12, UiKit.COLOR_PLAYER, true)
	_gp_card_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gp_card_label.visible = _is_gp
	vbox.add_child(_gp_card_label)

	var header: HBoxContainer = HBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(header)
	var title: Label = UiKit.make_label("AKTİF YETENEKLER", 11, UiKit.COLOR_TEXT_DIM, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_card_count_label = UiKit.make_label("KARTLAR: 0", 12, UiKit.COLOR_TEXT, true)
	header.add_child(_card_count_label)

	_card_badges_row = HBoxContainer.new()
	_card_badges_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_badges_row.add_theme_constant_override("separation", 3)
	vbox.add_child(_card_badges_row)
	_card_empty_hint = UiKit.make_label("Kart kapısından geç, yetenek seç", 11, UiKit.COLOR_TEXT_DIM)
	vbox.add_child(_card_empty_hint)

	# Süreli buff satır havuzu (her karede yeniden oluşturulmaz).
	for i: int in range(TIMED_ROW_POOL):
		var row: VBoxContainer = VBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 1)
		row.visible = false
		var label: Label = UiKit.make_label("", 11, UiKit.COLOR_TEXT, true)
		row.add_child(label)
		var fill: StyleBoxFlat = UiKit.make_style(UiKit.COLOR_OVERTAKE, 2, UiKit.COLOR_TRANSPARENT, 0, 0, 0)
		var bar: ProgressBar = ProgressBar.new()
		bar.min_value = 0.0
		bar.max_value = 1.0
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0.0, 4.0)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.add_theme_stylebox_override("background", UiKit.make_style(Color(0.0, 0.0, 0.0, 0.55), 2, UiKit.COLOR_TRANSPARENT, 0, 0, 0))
		bar.add_theme_stylebox_override("fill", fill)
		row.add_child(bar)
		vbox.add_child(row)
		_timed_rows.append({"row": row, "label": label, "bar": bar, "fill": fill, "text": ""})
	_refresh_card_badges()


## Kart sayısı ve son seçilen kartların nadirlik renkli küçük rozetleri (yalnızca kart eklenince yenilenir).
func _refresh_card_badges() -> void:
	if card_manager == null or _card_badges_row == null:
		return
	if card_manager.get_card_count() == _shown_card_count:
		return
	var cards_collected: Array[Dictionary] = card_manager.get_collected_cards()
	_shown_card_count = cards_collected.size()
	_card_count_label.text = "KARTLAR: %d" % _shown_card_count
	_card_empty_hint.visible = _shown_card_count == 0
	_card_badges_row.visible = _shown_card_count > 0
	for child: Node in _card_badges_row.get_children():
		_card_badges_row.remove_child(child)
		child.queue_free()
	var start: int = maxi(cards_collected.size() - SKILL_BADGE_LIMIT, 0)
	for i: int in range(start, cards_collected.size()):
		var card: Dictionary = cards_collected[i]
		var color: Color = card.get("rarity_color", UiKit.COLOR_TEXT_DIM)
		var badge: PanelContainer = PanelContainer.new()
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.add_theme_stylebox_override("panel", UiKit.make_style(color, 4, UiKit.COLOR_TRANSPARENT, 0, 4, 1))
		badge.add_child(UiKit.make_label(String(card.get("short", "?")), 10, Color(0.05, 0.05, 0.07), true))
		_card_badges_row.add_child(badge)


func _update_skills_panel() -> void:
	if card_manager == null or _skills_panel == null:
		return
	_refresh_card_badges()   # yalnızca kart sayısı değiştiyse yeniden çizer
	if _is_gp:
		var gp_text: String = _get_gp_card_text()
		if _gp_card_label.text != gp_text:
			_gp_card_label.text = gp_text
			_gp_card_label.add_theme_color_override("font_color", UiKit.COLOR_SUCCESS if gp_text.begins_with("BU TUR") else UiKit.COLOR_PLAYER)

	var effects: Array[Dictionary] = card_manager.timed_effects
	for i: int in range(_timed_rows.size()):
		var row_data: Dictionary = _timed_rows[i]
		var row: VBoxContainer = row_data["row"]
		if i >= effects.size():
			if row.visible:
				row.visible = false
			continue
		var effect: Dictionary = effects[i]
		row.visible = true
		var remaining: float = maxf(float(effect["remaining"]), 0.0)
		var text: String = "%s • %.1fs" % [String(effect["label"]), remaining]
		if String(row_data["text"]) != text:
			row_data["text"] = text
			(row_data["label"] as Label).text = text
		var color: Color = effect.get("color", UiKit.COLOR_OVERTAKE)
		(row_data["fill"] as StyleBoxFlat).bg_color = color
		(row_data["bar"] as ProgressBar).value = remaining / maxf(float(effect["duration"]), 0.01)


func _build_pause_panel() -> Control:
	var overlay: ColorRect = ColorRect.new()
	overlay.color = Color(0.0, 0.0, 0.0, 0.55)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.visible = false

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	var panel: PanelContainer = UiKit.make_panel(UiKit.COLOR_PANEL_SOLID, 14, 28, 22)
	panel.custom_minimum_size = Vector2(340.0, 0.0)
	center.add_child(panel)
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)
	var title: Label = UiKit.make_label("DURAKLATILDI", 24, UiKit.COLOR_TEXT, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)
	var info: Label = UiKit.make_label("%s  •  %d tur" % [String(track_data.get("name", "")), total_laps], 12, UiKit.COLOR_TEXT_DIM)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(info)
	vbox.add_child(UiKit.make_button("Devam Et", func() -> void: _set_paused(false), true, 15, 42.0))
	vbox.add_child(UiKit.make_button("Yarışı Yeniden Başlat", _restart_race, false, 15, 42.0))
	vbox.add_child(UiKit.make_button("Ana Menüye Dön", _go_to_menu, false, 15, 42.0))
	return overlay


func _show_results() -> void:
	if _results_panel != null:
		_results_panel.queue_free()
	var overlay: ColorRect = ColorRect.new()
	overlay.color = Color(0.0, 0.0, 0.0, 0.6)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_results_panel = overlay
	_hud_root.add_child(overlay)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	var panel: PanelContainer = UiKit.make_panel(UiKit.COLOR_PANEL_SOLID, 14, 24, 18)
	panel.custom_minimum_size = Vector2(1060.0, 0.0)
	center.add_child(panel)
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	var title: Label = UiKit.make_label("YARIŞ SONUCU", 26, UiKit.COLOR_TEXT, true)
	vbox.add_child(title)
	vbox.add_child(UiKit.make_label("%s  •  %s  •  %d tur  •  %d araç" % [
		String(track_data.get("name", "")), String(track_data.get("country", "")), total_laps, cars.size()], 13, UiKit.COLOR_TEXT_DIM))

	var player_result: Dictionary = {}
	for result: Dictionary in _results:
		if result["car"] == player:
			player_result = result

	# Oyuncu özeti
	var summary: HBoxContainer = HBoxContainer.new()
	summary.add_theme_constant_override("separation", 10)
	var position_value: int = int(player_result.get("position", 0))
	summary.add_child(_make_summary_tile("BİTİŞ SIRASI", "P%d / %d" % [position_value, cars.size()], PODIUM_COLORS[position_value - 1] if position_value >= 1 and position_value <= 3 else UiKit.COLOR_PLAYER))
	summary.add_child(_make_summary_tile("TOPLAM SÜRE", UiKit.format_total_time(float(player_result.get("time", 0.0))), UiKit.COLOR_TEXT))
	summary.add_child(_make_summary_tile("EN İYİ TUR", UiKit.format_lap_time(player.best_lap_time), Color(0.75, 0.35, 1.0)))
	summary.add_child(_make_summary_tile("SOLLAMA", "%d" % player.overtakes_made, UiKit.COLOR_SUCCESS))
	var collected: Array[Dictionary] = []
	if card_manager != null:
		collected = card_manager.get_collected_cards()
	summary.add_child(_make_summary_tile("KARTLAR", "%d" % collected.size(), SkillCardDatabase.get_category_color(SkillCardDatabase.CATEGORY_CUMULATIVE)))
	if not _driver_data.is_empty():
		var driver_rarity: int = int(_driver_data.get("rarity", 0))
		summary.add_child(_make_summary_tile("PİLOT • %s" % SkillCardDatabase.get_rarity_label(driver_rarity),
			DriverDatabase.get_short_display_name(_driver_data), GameConstants.get_rarity_color(driver_rarity)))
	vbox.add_child(summary)

	# Tam sıralama tablosu (solda) + KAZANILAN ÖDÜLLER (sağda); 720p'ye sığar.
	var table_max_height: float = 250.0 if not collected.is_empty() else 310.0
	var middle: HBoxContainer = HBoxContainer.new()
	middle.add_theme_constant_override("separation", 12)
	vbox.add_child(middle)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0.0, minf(float(_results.size()) * 27.0 + 30.0, table_max_height))
	middle.add_child(scroll)
	middle.add_child(_build_rewards_box())
	if not completed_missions_this_race.is_empty():
		vbox.add_child(_build_completed_missions_row())
	var table: VBoxContainer = VBoxContainer.new()
	table.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	table.add_theme_constant_override("separation", 2)
	scroll.add_child(table)
	table.add_child(_make_result_row("P", "PİLOT", "TAKIM", "SÜRE / FARK", "EN İYİ TUR", UiKit.COLOR_TEXT_DIM, Color(0, 0, 0, 0), false, true))

	var winner_time: float = float(_results[0]["time"]) if not _results.is_empty() else 0.0
	for result: Dictionary in _results:
		var car: F1Car = result["car"]
		var position_number: int = int(result["position"])
		var time_text: String
		if position_number == 1:
			time_text = UiKit.format_total_time(float(result["time"]))
		else:
			time_text = "+%.3f" % (float(result["time"]) - winner_time)
		if bool(result["estimated"]):
			time_text += " (tah.)"
		var color: Color = UiKit.COLOR_TEXT
		if position_number <= 3:
			color = PODIUM_COLORS[position_number - 1]
		table.add_child(_make_result_row("%d" % position_number, "%s  %s" % [car.short_name, car.driver_name], car.team_name,
			time_text, UiKit.format_lap_time(float(result["best_lap"])), color, car.team_color, car == player, false))

	vbox.add_child(_build_card_summary(collected))

	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override("separation", 10)
	if bool(_progression.get("career_passed", false)) and int(_progression.get("next_stage", 0)) <= CareerDatabase.TOTAL_STAGES:
		var next_button: Button = UiKit.make_button("Sonraki Aşama (Aşama %d)" % int(_progression["next_stage"]), _start_next_stage, true, 15, 42.0)
		next_button.custom_minimum_size.x = 230.0
		buttons.add_child(next_button)
	var shop: Button = UiKit.make_button("Mağaza & Sandık'a Git", _go_to_shop, false, 15, 42.0)
	shop.custom_minimum_size.x = 230.0
	buttons.add_child(shop)
	var again: Button = UiKit.make_button("Tekrar Yarış", _race_again, true, 15, 42.0)
	again.custom_minimum_size.x = 180.0
	buttons.add_child(again)
	var menu: Button = UiKit.make_button("Ana Menü", _go_to_menu, false, 15, 42.0)
	menu.custom_minimum_size.x = 160.0
	buttons.add_child(menu)
	vbox.add_child(buttons)


## Sonuç ekranı: KAZANILAN ÖDÜLLER (Para dökümü, Elmas, ücretsiz kutu rozetleri).
func _build_rewards_box() -> Control:
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(290.0, 0.0)
	var style: StyleBoxFlat = UiKit.make_style(Color(0.10, 0.09, 0.05), 10, UiKit.COLOR_PLAYER.darkened(0.2), 2, 14, 10)
	style.shadow_color = Color(1.0, 0.8, 0.2, 0.18)
	style.shadow_size = 8
	panel.add_theme_stylebox_override("panel", style)
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	panel.add_child(vbox)
	vbox.add_child(UiKit.make_label("KAZANILAN ÖDÜLLER", 14, UiKit.COLOR_PLAYER, true))
	if _rewards.is_empty():
		vbox.add_child(UiKit.make_label("Ödül hesaplanmadı.", 12, UiKit.COLOR_TEXT_DIM))
		return panel

	vbox.add_child(_make_reward_line("Sıralama (P%d)" % int(_rewards.get("finish_position", 0)), int(_rewards.get("base_coins", 0))))
	vbox.add_child(_make_reward_line("Sollama", int(_rewards.get("overtake_coins", 0))))
	if int(_rewards.get("fastest_lap_coins", 0)) > 0:
		vbox.add_child(_make_reward_line("En Hızlı Tur", int(_rewards.get("fastest_lap_coins", 0))))
	if int(_rewards.get("league_bonus_coins", 0)) != 0:
		vbox.add_child(_make_reward_line("Lig Bonusu (x%.2f)" % float(_rewards.get("league_multiplier", 1.0)), int(_rewards.get("league_bonus_coins", 0))))
	if int(_rewards.get("vip_bonus_coins", 0)) > 0:
		vbox.add_child(_make_reward_line("VIP Bonusu (x%.2f)" % float(_rewards.get("vip_multiplier", 1.0)), int(_rewards.get("vip_bonus_coins", 0))))
	var line: ColorRect = ColorRect.new()
	line.color = UiKit.COLOR_BORDER
	line.custom_minimum_size = Vector2(0.0, 1.0)
	vbox.add_child(line)

	var totals: HBoxContainer = HBoxContainer.new()
	totals.add_theme_constant_override("separation", 12)
	totals.add_child(UiKit.make_label("+%s Para" % UiKit.format_number(int(_rewards.get("total_coins", 0))), 20, Color(1.0, 0.78, 0.2), true))
	var diamonds: int = int(_rewards.get("diamonds", 0))
	if diamonds > 0:
		totals.add_child(UiKit.make_label("+%d Elmas" % diamonds, 20, Color(0.35, 0.8, 1.0), true))
	vbox.add_child(totals)

	for progress_line: Control in _build_progression_lines():
		vbox.add_child(progress_line)
	var crates: Array = _rewards.get("crates_earned", [])
	vbox.add_child(UiKit.make_label("ÜCRETSİZ KUTULAR (%d)" % crates.size(), 11, UiKit.COLOR_TEXT_DIM, true))
	if crates.is_empty():
		vbox.add_child(UiKit.make_label("Bu yarışta kutu çıkmadı.", 11, UiKit.COLOR_TEXT_DIM))
	else:
		var flow: HFlowContainer = HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 4)
		flow.add_theme_constant_override("v_separation", 4)
		for crate_id: Variant in crates:
			var crate: Dictionary = CrateManager.get_crate_by_id(String(crate_id))
			var accent: Color = crate.get("accent", UiKit.COLOR_TEXT)
			var chip: PanelContainer = PanelContainer.new()
			chip.add_theme_stylebox_override("panel", UiKit.make_style(Color(accent.r, accent.g, accent.b, 0.18), 4, accent, 1, 6, 2))
			chip.add_child(UiKit.make_label(String(crate.get("name", crate_id)), 11, UiKit.COLOR_TEXT, true))
			flow.add_child(chip)
		vbox.add_child(flow)
	return panel


func _make_reward_line(caption: String, amount: int) -> Control:
	var row: HBoxContainer = HBoxContainer.new()
	var label: Label = UiKit.make_label(caption, 12, UiKit.COLOR_TEXT)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	row.add_child(UiKit.make_label("+%s" % UiKit.format_number(amount), 12, Color(1.0, 0.78, 0.2), true))
	return row


## Yarış sonu ödülleri (yalnızca 1 kez): en hızlı tur tespiti, hesap, hesaba aktarma.
func _claim_race_rewards(player_position: int) -> void:
	if rewards_claimed:
		return
	rewards_claimed = true
	var player_best: float = player.best_lap_time
	var had_fastest_lap: bool = player_best > 0.0
	for car: F1Car in cars:
		if car != player and car.best_lap_time > 0.0 and car.best_lap_time < player_best:
			had_fastest_lap = false
	var summary: Dictionary = {
		"mode": "gp" if _is_gp else "normal",
		"finish_position": player_position,
		"car_count": cars.size(),
		"total_laps": total_laps,
		"overtake_count": player.overtakes_made,
		"had_fastest_lap": had_fastest_lap,
	}
	_rewards = RaceRewardCalculator.calculate_rewards(summary, GameState.get_vip_bonuses(), GameState.get_current_league())
	GameState.apply_race_rewards(_rewards)
	# Aşama 11: kupa, lig ve kariyer aşaması ilerlemesi.
	_progression = GameState.record_progression_after_race(race_config, player_position, cars.size())
	# Aşama 10: yarış sonu görev ilerlemesi (tek seferlik blok).
	GameState.record_mission_progress("races_completed", 1)
	if player_position == 1:
		GameState.record_mission_progress("races_won", 1)
	if player_position <= 3:
		GameState.record_mission_progress("podium_finishes", 1)
	if had_fastest_lap:
		GameState.record_mission_progress("fastest_laps", 1)


# ==============================================================================
# KARİYER & LİG (Aşama 11)
# ==============================================================================
## Sol üst HUD: "KARİYER AŞAMA X/30 • HEDEF: İLK Y", boss için altın, lig için "BRONZ LİGİ • 5 TUR".
func _make_mode_badge_label() -> Label:
	var race_type: String = String(race_config.get("race_type", ""))
	if race_type == "career" and not _career_stage_data.is_empty():
		if bool(_career_stage_data.get("is_boss", false)):
			var boss: Dictionary = DriverDatabase.get_driver_by_id(String(_career_stage_data["boss_driver_id"]))
			var boss_name: String = DriverDatabase.get_short_display_name(boss) if not boss.is_empty() else "Boss"
			return UiKit.make_label("★ BOSS: %s • HEDEF: 1. SIRA" % boss_name, 12, Color(1.0, 0.8, 0.18), true)
		return UiKit.make_label("KARİYER AŞAMA %d/%d • HEDEF: %s" % [int(_career_stage_data["stage"]), CareerDatabase.TOTAL_STAGES,
			CareerDatabase.get_pass_text(_career_stage_data)], 12, UiKit.COLOR_PLAYER, true)
	if race_type == "league":
		var league: Dictionary = GameState.get_current_league()
		return UiKit.make_label("%s LİGİ • %d TUR" % [_upper_tr(String(league.get("name", ""))), total_laps], 12, league.get("color", UiKit.COLOR_TEXT), true)
	return null


## Ödül kutusu: kupa değişimi, lig yükselme şeridi, kariyer sonucu.
func _build_progression_lines() -> Array[Control]:
	var lines: Array[Control] = []
	if _progression.is_empty():
		return lines
	var delta: int = int(_progression.get("trophy_delta", 0))
	var trophy_color: Color = UiKit.COLOR_SUCCESS if delta > 0 else (UiKit.COLOR_BRAKE if delta < 0 else UiKit.COLOR_TEXT_DIM)
	lines.append(UiKit.make_label("%+d Kupa  (toplam %d)" % [delta, int(_progression.get("new_trophies", 0))], 15, trophy_color, true))
	if bool(_progression.get("league_promoted", false)):
		var banner: PanelContainer = PanelContainer.new()
		banner.add_theme_stylebox_override("panel", UiKit.make_style(Color(1.0, 0.8, 0.18), 6, UiKit.COLOR_TRANSPARENT, 0, 8, 3))
		banner.add_child(UiKit.make_label("★ YENİ LİGE YÜKSELDİN: %s! ★" % _upper_tr(String(_progression.get("new_league_name", ""))), 12, Color(0.1, 0.07, 0.0), true))
		lines.append(banner)
	elif bool(_progression.get("league_demoted", false)):
		lines.append(UiKit.make_label("Lig düştü: %s" % String(_progression.get("new_league_name", "")), 12, UiKit.COLOR_BRAKE, true))
	if bool(_progression.get("is_career", false)):
		if bool(_progression.get("career_passed", false)):
			lines.append(UiKit.make_label("AŞAMA %d GEÇİLDİ!" % int(_progression.get("career_stage", 0)), 14, UiKit.COLOR_SUCCESS, true))
			if bool(_progression.get("career_first_clear", false)):
				var rewards_label: Label = UiKit.make_label("İlk geçiş: %s" % MissionDatabase.format_rewards(_progression.get("first_clear_rewards", {})), 11, UiKit.COLOR_PLAYER)
				rewards_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				lines.append(rewards_label)
		else:
			lines.append(UiKit.make_label("HEDEF KAÇIRILDI (Tekrar Dene)  •  Hedef: %s" % CareerDatabase.get_pass_text(_career_stage_data), 12, UiKit.COLOR_BRAKE, true))
	return lines


func _start_next_stage() -> void:
	GameState.launch_race(GameState.make_career_race_config(int(_progression.get("next_stage", 1))))


func _upper_tr(text: String) -> String:
	return text.replace("i", "İ").replace("ı", "I").to_upper()


func _go_to_shop() -> void:
	GameState.requested_menu_tab = "shop"
	_go_to_menu()


## Sonuç ekranı: bu yarışta toplanan kartlar (nadirlik renkli çipler).
func _build_card_summary(collected: Array[Dictionary]) -> Control:
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.add_child(UiKit.make_label("TOPLANAN YETENEK KARTLARI (%d)" % collected.size(), 12, UiKit.COLOR_TEXT_DIM, true))
	if collected.is_empty():
		box.add_child(UiKit.make_label("Bu yarışta kart seçilmedi.", 12, UiKit.COLOR_TEXT_DIM))
		return box

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0.0, 30.0 if collected.size() <= 4 else 64.0)
	box.add_child(scroll)
	var flow: HFlowContainer = HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	scroll.add_child(flow)
	for card: Dictionary in collected:
		var color: Color = card.get("rarity_color", UiKit.COLOR_TEXT)
		var chip: PanelContainer = PanelContainer.new()
		chip.tooltip_text = String(card.get("description", ""))
		chip.add_theme_stylebox_override("panel", UiKit.make_style(Color(color.r, color.g, color.b, 0.14), 5, color, 1, 8, 3))
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(UiKit.make_label(String(card.get("rarity_label", "")), 10, color, true))
		row.add_child(UiKit.make_label(String(card.get("name", "")), 12, UiKit.COLOR_TEXT, true))
		chip.add_child(row)
		flow.add_child(chip)
	return box


func _make_summary_tile(caption: String, value: String, color: Color) -> Control:
	var tile: PanelContainer = PanelContainer.new()
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.add_theme_stylebox_override("panel", UiKit.make_style(UiKit.COLOR_PANEL_LIGHT, 8, UiKit.COLOR_BORDER, 1, 12, 8))
	var box: VBoxContainer = VBoxContainer.new()
	box.add_child(UiKit.make_label(caption, 10, UiKit.COLOR_TEXT_DIM, true))
	box.add_child(UiKit.make_label(value, 20, color, true))
	tile.add_child(box)
	return tile


func _make_result_row(position_text: String, driver_text: String, team_text: String, time_text: String, best_text: String, color: Color, strip_color: Color, highlight: bool, header: bool) -> Control:
	var row: PanelContainer = PanelContainer.new()
	var bg: Color = UiKit.COLOR_PLAYER if highlight else (Color(0, 0, 0, 0) if header else Color(0.08, 0.09, 0.12))
	row.add_theme_stylebox_override("panel", UiKit.make_style(bg, 4, UiKit.COLOR_TRANSPARENT, 0, 8, 3))
	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 10)
	row.add_child(hbox)
	var text_color: Color = UiKit.COLOR_PLAYER_TEXT if highlight else color
	var size: int = 11 if header else 13
	var p: Label = UiKit.make_label(position_text, size, text_color, true)
	p.custom_minimum_size = Vector2(28.0, 0.0)
	p.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hbox.add_child(p)
	var strip: ColorRect = ColorRect.new()
	strip.color = strip_color
	strip.custom_minimum_size = Vector2(4.0, 16.0)
	strip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hbox.add_child(strip)
	var d: Label = UiKit.make_label(driver_text, size, text_color if highlight or header else UiKit.COLOR_TEXT, true)
	d.custom_minimum_size = Vector2(230.0, 0.0)
	d.clip_text = true
	hbox.add_child(d)
	var t: Label = UiKit.make_label(team_text, size, text_color if highlight else UiKit.COLOR_TEXT_DIM)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.clip_text = true
	hbox.add_child(t)
	var time_label: Label = UiKit.make_label(time_text, size, text_color if highlight or header else UiKit.COLOR_TEXT, true)
	time_label.custom_minimum_size = Vector2(150.0, 0.0)
	time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hbox.add_child(time_label)
	var best_label: Label = UiKit.make_label(best_text, size, text_color if highlight or header else UiKit.COLOR_TEXT_DIM)
	best_label.custom_minimum_size = Vector2(90.0, 0.0)
	best_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hbox.add_child(best_label)
	return row


func _update_hud(dt: float) -> void:
	if player == null:
		return
	var display_lap: int = mini(player.current_lap, total_laps)
	_lap_label.text = "TUR %d/%d" % [display_lap, total_laps]
	_lap_timer_label.text = UiKit.format_race_time(player.current_lap_time if race_state == RaceState.RACING else 0.0)
	_telemetry.update_from_car(player)
	_update_skills_panel()

	_tower_timer -= dt
	if _tower_timer <= 0.0:
		_tower_timer = TOWER_UPDATE_INTERVAL
		_refresh_tower()

	_minimap_timer -= dt
	if _minimap_timer <= 0.0:
		_minimap_timer = MINIMAP_UPDATE_INTERVAL
		var markers: Array[Dictionary] = []
		for car: F1Car in cars:
			markers.append({
				"point": spline.world_to_map_point(car.global_position),
				"color": car.team_color,
				"radius": 6.0 if car.is_player else 3.6,
				"player": car.is_player,
			})
		_minimap.set_markers(markers)


func _refresh_tower() -> void:
	if _tower_rows.is_empty() or standings.is_empty():
		return
	var player_index: int = standings.find(player)
	_position_label.text = "%d" % (player_index + 1)

	# Hangi sıralar gösterilecek: 8 araçta hepsi; 22'de ilk 3 + oyuncu çevresindeki 6 (TAB: tümü).
	var count: int = standings.size()
	var shown: Array[int] = []
	var compact: bool = count > TOWER_COMPACT_TOP + TOWER_COMPACT_WINDOW and not Input.is_physical_key_pressed(KEY_TAB)
	var window_start: int = 0
	if compact:
		for i: int in range(TOWER_COMPACT_TOP):
			shown.append(i)
		window_start = clampi(player_index - 2, TOWER_COMPACT_TOP, count - TOWER_COMPACT_WINDOW)
		for i: int in range(window_start, window_start + TOWER_COMPACT_WINDOW):
			shown.append(i)
	else:
		for i: int in range(count):
			shown.append(i)
	if _tower_separator != null:
		_tower_separator.visible = compact and window_start > TOWER_COMPACT_TOP

	for row_index: int in range(_tower_rows.size()):
		var row: Dictionary = _tower_rows[row_index]
		var panel: PanelContainer = row["row"]
		if row_index >= shown.size():
			panel.visible = false
			continue
		panel.visible = true
		var standing_index: int = shown[row_index]
		var car: F1Car = standings[standing_index]
		var is_player_row: bool = car == player
		(row["position"] as Label).text = "%d" % (standing_index + 1)
		(row["strip"] as ColorRect).color = car.team_color
		var surname: String = car.driver_name.get_slice(" ", car.driver_name.get_slice_count(" ") - 1)
		(row["name"] as Label).text = "%s  %s" % [car.short_name, surname]
		(row["gap"] as Label).text = _gap_text(car, standing_index)
		if bool(row["player_style"]) != is_player_row:
			row["player_style"] = is_player_row
			panel.add_theme_stylebox_override("panel", _style_row_player if is_player_row else _style_row_normal)
			var text_color: Color = UiKit.COLOR_PLAYER_TEXT if is_player_row else UiKit.COLOR_TEXT
			for key: String in ["position", "name", "gap"]:
				var label: Label = row[key]
				var final_color: Color = text_color if is_player_row or key != "gap" else UiKit.COLOR_TEXT_DIM
				label.add_theme_color_override("font_color", final_color)
				label.add_theme_color_override("font_outline_color", final_color)
