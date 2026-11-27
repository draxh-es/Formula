extends Node3D
## F1 AutoRace PC — Aşama 3 sürüş testi.
##
## Oyuncu aracı + 4 test aracı (3'ü önde %2–4 daha yavaş, 1'i arkada %2.5 daha hızlı).
## Hava koridoru, otomatik Overtake/DRS, savunma/bloklama ve yan yana teması denemek içindir.
## Kontroller: A/D veya Sol/Sağ Ok (serbest sürüş) • R: Turu sıfırla • ESC: Ana menü.
## Manuel boost tuşu YOKTUR.

const MAIN_MENU_SCENE: String = "res://scenes/main.tscn"

## Test araçları: offset = oyuncuya göre başlangıç mesafesi (metre), pace = tempo çarpanı.
const TEST_CARS: Array[Dictionary] = [
	{"id": "test_1", "name": "Antrenman Aracı 1", "short": "A01", "offset": 45.0, "lateral": -0.35, "pace": 0.97,
		"primary": Color(0.10, 0.35, 0.90), "secondary": Color(0.95, 0.95, 0.97), "helmet": Color(0.95, 0.95, 0.97)},
	{"id": "test_2", "name": "Antrenman Aracı 2", "short": "A02", "offset": 95.0, "lateral": 0.30, "pace": 0.98,
		"primary": Color(1.0, 0.50, 0.0), "secondary": Color(0.08, 0.09, 0.11), "helmet": Color(0.1, 0.1, 0.12)},
	{"id": "test_3", "name": "Antrenman Aracı 3", "short": "A03", "offset": 150.0, "lateral": 0.0, "pace": 0.96,
		"primary": Color(0.0, 0.42, 0.30), "secondary": Color(0.8, 0.95, 0.2), "helmet": Color(0.95, 0.95, 0.97)},
	{"id": "test_4", "name": "Antrenman Aracı 4 (Hızlı)", "short": "A04", "offset": -40.0, "lateral": 0.0, "pace": 1.025,
		"primary": Color(0.72, 0.74, 0.78), "secondary": Color(0.0, 0.82, 0.74), "helmet": Color(0.1, 0.1, 0.12)},
]

var _builder: TrackBuilder3D = null
var _spline: TrackSpline = null
var _track_data: Dictionary = {}
var _track_ids: Array[String] = []
var _track_index: int = 0

var _player: F1Car = null
var _cars: Array[F1Car] = []
var _camera: ChaseCamera = null
var _overtakes: int = 0

# HUD
var _lap_label: Label
var _timer_label: Label
var _last_lap_label: Label
var _best_lap_label: Label
var _overtake_count_label: Label
var _track_label: Label
var _badge_slip: PanelContainer
var _badge_overtake: PanelContainer
var _badge_brake: PanelContainer
var _badge_blocked: PanelContainer
var _telemetry: CarTelemetryPanel
var _minimap: RaceMiniMap
var _flash_box: VBoxContainer
var _minimap_timer: float = 0.0
## ses-efekt: görsel hız efekti + pist kenarı referansları (Ayarlar → "Hız & Ses Efektleri").
var _speed_fx: SpeedFX = null
var _markers: TracksideMarkers = null


func _ready() -> void:
	_track_ids = TrackDatabase.get_track_ids()
	_track_index = maxi(_track_ids.find(TrackDatabase.DEFAULT_TRACK_ID), 0)

	_builder = TrackBuilder3D.new()
	_builder.name = "TrackBuilder"
	add_child(_builder)

	_camera = ChaseCamera.new()
	add_child(_camera)
	_camera.make_current()

	_build_hud()
	_load_track(_track_index)


func _process(delta: float) -> void:
	if _spline == null or _player == null:
		return
	# turn-physics: fizik _physics_process'te; burada interpolasyonlu görsel.
	for car: F1Car in _cars:
		car.update_visual(delta)
	_camera.update_camera(delta)
	_update_hud(delta)


func _physics_process(delta: float) -> void:
	if _spline == null or _player == null:
		return
	for car: F1Car in _cars:
		car.process_car_interactions(_cars, delta)
	for car: F1Car in _cars:
		car.physics_step(delta, _cars)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause_race") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		get_tree().change_scene_to_file(MAIN_MENU_SCENE)
		return
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if key_event.pressed and not key_event.echo and key_event.physical_keycode == KEY_R:
			get_viewport().set_input_as_handled()
			_reset_positions()
			UiKit.flash_message(_flash_box, "TUR SIFIRLANDI", UiKit.COLOR_TEXT)


# ==============================================================================
# PİST VE ARAÇLAR
# ==============================================================================
func _load_track(index: int) -> void:
	_track_index = posmod(index, _track_ids.size())
	_track_data = TrackDatabase.get_track_by_id(_track_ids[_track_index])
	_spline = _builder.build_track(_track_data)
	if _spline == null:
		return
	_builder.set_card_gates_visible(false)
	# ses-efekt: pist kenarı hız referansları (efekt bayrağı açıksa).
	if _markers != null:
		_markers.queue_free()
		_markers = null
	if bool(GameState.display_settings.get("effects", true)):
		_markers = TracksideMarkers.new()
		add_child(_markers)
		_markers.build(_spline)
	_create_cars()
	_reset_positions()
	_minimap.set_track(_spline)
	_track_label.text = "%s  •  %s" % [String(_track_data.get("name", "")), String(_track_data.get("country", ""))]


func _create_cars() -> void:
	for car: F1Car in _cars:
		car.queue_free()
	_cars.clear()

	_player = F1Car.new()
	add_child(_player)
	_player.configure_identity("player", GameState.player_name, "OYN", "AutoRace Takımı",
		CarDesignDatabase.get_color(GameState.car_design, "primary"), CarDesignDatabase.get_color(GameState.car_design, "secondary"),
		CarDesignDatabase.get_color(GameState.car_design, "helmet"))
	# Görsel paket 3: Tasarım Stüdyosu tasarımı.
	_player.visual.set_design(GameState.car_design.get("design", {}))
	_player.visual.mat_accent.albedo_color = CarDesignDatabase.get_color(GameState.car_design, "accent")
	_player.setup(_spline, _track_data, true)
	_player.lap_completed.connect(_on_player_lap_completed)
	_player.overtake_completed.connect(_on_player_overtake)
	_player.overtake_mode_triggered.connect(_on_overtake_mode)
	_cars.append(_player)

	for entry: Dictionary in TEST_CARS:
		var car: F1Car = F1Car.new()
		add_child(car)
		car.configure_identity(String(entry["id"]), String(entry["name"]), String(entry["short"]), "Antrenman",
			entry["primary"], entry["secondary"], entry["helmet"])
		car.setup(_spline, _track_data, false)
		var driver: F1AIDriver = F1AIDriver.new(1.0, 1.0, 0.45, 0.35, float(entry["lateral"]) * 0.5, hash(String(entry["id"])))
		car.set_ai_driver(driver)
		car.pace_multiplier = float(entry["pace"])   # test için AI aralığı dışında olabilir (1.025)
		_cars.append(car)

	_camera.set_target(_player)
	_setup_speed_fx()


func _reset_positions() -> void:
	_overtakes = 0
	_player.place_at(0.0, 0.0, 0.0)
	_player.start_race(0.0)
	for i: int in range(TEST_CARS.size()):
		var entry: Dictionary = TEST_CARS[i]
		var car: F1Car = _cars[i + 1]
		car.place_at(float(entry["offset"]), float(entry["lateral"]), 0.0)
		car.start_race(0.05)
	_camera.snap()
	_overtake_count_label.text = "0"
	_last_lap_label.text = UiKit.format_lap_time(0.0)
	_best_lap_label.text = UiKit.format_lap_time(0.0)


func _on_player_lap_completed(car: F1Car, completed_lap: int, lap_time: float) -> void:
	_last_lap_label.text = UiKit.format_lap_time(lap_time)
	_best_lap_label.text = UiKit.format_lap_time(car.best_lap_time)
	var is_best: bool = is_equal_approx(lap_time, car.best_lap_time) and completed_lap > 1
	UiKit.flash_message(_flash_box, "EN HIZLI TUR  %s" % UiKit.format_lap_time(lap_time) if is_best else "TUR %d  %s" % [completed_lap, UiKit.format_lap_time(lap_time)], UiKit.COLOR_PLAYER)


func _on_player_overtake(_car: F1Car, _target: F1Car) -> void:
	_overtakes += 1
	_overtake_count_label.text = "%d" % _overtakes
	UiKit.flash_message(_flash_box, "+1 SOLLAMA", UiKit.COLOR_SUCCESS)


func _on_overtake_mode(_car: F1Car) -> void:
	UiKit.flash_message(_flash_box, "OVERTAKE / DRS AKTİF", UiKit.COLOR_OVERTAKE, 0.8)


# ==============================================================================
# HUD
# ==============================================================================
func _build_hud() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.name = "HUD"
	add_child(layer)
	var root: Control = UiKit.make_full_rect_root()
	layer.add_child(root)

	# ---------------- Sol üst ----------------
	var panel: PanelContainer = UiKit.make_panel()
	panel.position = Vector2(16.0, 16.0)
	panel.custom_minimum_size = Vector2(330.0, 0.0)
	root.add_child(panel)
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	panel.add_child(vbox)

	vbox.add_child(UiKit.make_label("SERBEST ANTRENMAN", 11, UiKit.COLOR_TEXT_DIM, true))
	var lap_row: HBoxContainer = HBoxContainer.new()
	lap_row.add_theme_constant_override("separation", 14)
	_lap_label = UiKit.make_label("TUR 1", 26, UiKit.COLOR_TEXT, true)
	lap_row.add_child(_lap_label)
	_timer_label = UiKit.make_label("0:00.00", 26, UiKit.COLOR_PLAYER, true)
	lap_row.add_child(_timer_label)
	vbox.add_child(lap_row)

	_last_lap_label = _add_info_row(vbox, "Son Tur")
	_best_lap_label = _add_info_row(vbox, "En İyi Tur")
	_overtake_count_label = _add_info_row(vbox, "Sollama")
	_track_label = UiKit.make_label("", 13, UiKit.COLOR_TEXT, true)
	_track_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_track_label)

	var selector: HBoxContainer = HBoxContainer.new()
	selector.add_theme_constant_override("separation", 6)
	selector.add_child(UiKit.make_button("< Önceki Pist", func() -> void: _load_track(_track_index - 1)))
	selector.add_child(UiKit.make_button("Sonraki Pist >", func() -> void: _load_track(_track_index + 1)))
	vbox.add_child(selector)

	var badges: GridContainer = GridContainer.new()
	badges.columns = 2
	badges.add_theme_constant_override("h_separation", 6)
	badges.add_theme_constant_override("v_separation", 6)
	_badge_slip = UiKit.make_badge("HAVA KORİDORU")
	_badge_overtake = UiKit.make_badge("OVERTAKE / DRS")
	_badge_brake = UiKit.make_badge("FREN")
	_badge_blocked = UiKit.make_badge("BLOKLANDI")
	for badge: PanelContainer in [_badge_slip, _badge_overtake, _badge_brake, _badge_blocked]:
		badges.add_child(badge)
	vbox.add_child(badges)

	# ---------------- Sağ üst mini harita ----------------
	root.add_child(_make_minimap_panel())

	# ---------------- Alt orta hız ----------------
	_telemetry = CarTelemetryPanel.new(false)
	root.add_child(_telemetry)
	_telemetry.anchor_bottom_center(16.0)

	# ---------------- Alt sol kontrol rehberi ----------------
	var hint: Label = UiKit.make_label("A/D veya ←/→: Serbest Sürüş  |  S / ↓: Yavaşla (düzlükte)  |  R: Turu Sıfırla  |  ESC: Ana Menü", 12, UiKit.COLOR_TEXT_DIM)
	hint.set_anchor(SIDE_TOP, 1.0)
	hint.set_anchor(SIDE_BOTTOM, 1.0)
	hint.offset_left = 18.0
	hint.offset_right = 600.0
	hint.offset_top = -34.0
	hint.offset_bottom = -12.0
	root.add_child(hint)

	_flash_box = UiKit.make_flash_container()
	root.add_child(_flash_box)


func _make_minimap_panel() -> Control:
	var map_panel: PanelContainer = PanelContainer.new()
	map_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_panel.set_anchor(SIDE_LEFT, 1.0)
	map_panel.set_anchor(SIDE_RIGHT, 1.0)
	map_panel.offset_left = -266.0
	map_panel.offset_right = -16.0
	map_panel.offset_top = 16.0
	map_panel.offset_bottom = 266.0
	map_panel.add_theme_stylebox_override("panel", UiKit.make_style(Color(0.06, 0.07, 0.09, 0.85), 14, UiKit.COLOR_BORDER, 2, 6, 6))
	_minimap = RaceMiniMap.new()
	_minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_minimap.custom_minimum_size = Vector2(236.0, 236.0)
	map_panel.add_child(_minimap)
	return map_panel


func _add_info_row(parent: VBoxContainer, title: String) -> Label:
	var row: HBoxContainer = HBoxContainer.new()
	var key_label: Label = UiKit.make_label(title, 13, UiKit.COLOR_TEXT_DIM)
	key_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(key_label)
	var value_label: Label = UiKit.make_label("-", 13, UiKit.COLOR_TEXT, true)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value_label)
	parent.add_child(row)
	return value_label


func _update_hud(delta: float) -> void:
	_lap_label.text = "TUR %d" % _player.current_lap
	_timer_label.text = UiKit.format_race_time(_player.current_lap_time)
	_telemetry.update_from_car(_player)
	UiKit.set_badge_active(_badge_slip, _player.is_in_slipstream, UiKit.COLOR_SLIPSTREAM)
	UiKit.set_badge_active(_badge_overtake, _player.is_overtake_mode, UiKit.COLOR_OVERTAKE)
	UiKit.set_badge_active(_badge_brake, _player.is_braking, UiKit.COLOR_BRAKE)
	UiKit.set_badge_active(_badge_blocked, _player.is_blocked, UiKit.COLOR_BLOCKED)

	_minimap_timer -= delta
	if _minimap_timer <= 0.0:
		_minimap_timer = 1.0 / 30.0
		var markers: Array[Dictionary] = []
		for car: F1Car in _cars:
			markers.append({
				"point": _spline.world_to_map_point(car.global_position),
				"color": Color.WHITE,
				"radius": 6.0 if car.is_player else 4.0,
				"player": car.is_player,
			})
		_minimap.set_markers(markers)


## ses-efekt: test sürüşünde de görsel hız efekti (FOV / kenar shader / titreşim). Bayrak kapalıysa kurulmaz.
func _setup_speed_fx() -> void:
	if not bool(GameState.display_settings.get("effects", true)):
		_camera.speed_fx = null
		return
	if _speed_fx == null:
		_speed_fx = SpeedFX.new()
		add_child(_speed_fx)
	_speed_fx.setup(_player, _camera, int(GameState.display_settings.get("speed_fx_style", 0)))
