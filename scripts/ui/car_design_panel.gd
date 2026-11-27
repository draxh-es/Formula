class_name CarDesignPanel
extends Control
## F1 AutoRace PC — Tasarım Stüdyosu (Görsel paket 3).
##
##   • Solda: kendi 3B dünyasında dönen F1 aracı önizlemesi (ışıklı stüdyo, sürüklenerek döndürülebilir).
##   • Sağda: 12 hazır tasarım, parça parça seçenekler (ön kanat, burun, sidepod, arka kanat, motor kapağı,
##     jant kapağı, Halo, desen) ve 4 renk (ana / ikincil / vurgu / kask).
## Tasarım saf görseldir (statlara etkisi yok); GameState.car_design'a kaydedilir, yarışta oyuncu aracına uygulanır.
## "Pilotun takım renkleri" açıkken yarışta renkler pilottan gelir, şekil ve desen yine bu tasarımdan.
## Panel kendi kendini yeniler (yalnızca kendi değişikliklerini uygular; state_changed ile yeniden kurulmaz).

const PREVIEW_SIZE: Vector2 = Vector2(500.0, 330.0)
const PART_LABELS: Dictionary = {
	"front_wing": "Ön Kanat", "nose": "Burun", "sidepod": "Sidepod", "rear_wing": "Arka Kanat",
	"engine_cover": "Motor Kapağı", "wheel_cover": "Jant Kapağı", "halo": "Halo", "pattern": "Desen",
}
const COLOR_LABELS: Dictionary = {"primary": "Ana Renk", "secondary": "İkincil", "accent": "Vurgu (Desen)", "helmet": "Kask"}

var _root: HBoxContainer
var _viewport: SubViewport
var _car: F1CarVisual
var _turntable: Node3D
var _spin: float = 0.6
var _auto_spin: bool = true
var _dragging: bool = false
var _option_labels: Dictionary = {}     # part_key → [isim Label, açıklama Label]
var _color_buttons: Dictionary = {}     # renk anahtarı → ColorPickerButton
var _preset_buttons: Array[Button] = []
var _status_label: Label
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _working: Dictionary = {}


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS
	_rng.randomize()
	_working = CarDesignDatabase.sanitize_car_design(GameState.car_design)
	_root = HBoxContainer.new()
	_root.add_theme_constant_override("separation", 16)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.minimum_size_changed.connect(update_minimum_size)
	add_child(_root)
	_root.add_child(_build_preview_column())
	_root.add_child(_build_options_column())
	_apply_to_preview()
	_refresh_labels()


func _get_minimum_size() -> Vector2:
	if _root == null:
		return Vector2.ZERO
	return _root.get_combined_minimum_size()


func _process(delta: float) -> void:
	if _turntable == null:
		return
	if _auto_spin and not _dragging:
		_spin += delta * 0.35
	_turntable.rotation.y = _spin


# ==============================================================================
# ÖNİZLEME (kendi 3B dünyası)
# ==============================================================================
func _build_preview_column() -> Control:
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	var frame: PanelContainer = PanelContainer.new()
	frame.add_theme_stylebox_override("panel", UiKit.make_style(Color(0.05, 0.055, 0.07), 10, UiKit.COLOR_BORDER, 1, 4, 4))
	column.add_child(frame)
	var container: SubViewportContainer = SubViewportContainer.new()
	container.custom_minimum_size = PREVIEW_SIZE
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_STOP
	container.gui_input.connect(_on_preview_input)
	frame.add_child(container)
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(int(PREVIEW_SIZE.x), int(PREVIEW_SIZE.y))
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	container.add_child(_viewport)

	var env: WorldEnvironment = WorldEnvironment.new()
	var environment: Environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.07, 0.08, 0.10)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.55, 0.58, 0.65)
	environment.ambient_light_energy = 0.55
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = environment
	_viewport.add_child(env)

	var key_light: DirectionalLight3D = DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-48.0, 35.0, 0.0)
	key_light.light_energy = 1.25
	key_light.shadow_enabled = true
	_viewport.add_child(key_light)
	var rim_light: DirectionalLight3D = DirectionalLight3D.new()
	rim_light.rotation_degrees = Vector3(-20.0, 200.0, 0.0)
	rim_light.light_energy = 0.55
	rim_light.light_color = Color(0.75, 0.85, 1.0)
	_viewport.add_child(rim_light)

	# Döner platform: koyu disk + ince ışıklı halka.
	var floor_mesh: MeshInstance3D = MeshInstance3D.new()
	var disc: CylinderMesh = CylinderMesh.new()
	disc.top_radius = 3.4
	disc.bottom_radius = 3.4
	disc.height = 0.04
	disc.radial_segments = 64
	floor_mesh.mesh = disc
	var floor_mat: StandardMaterial3D = StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.11, 0.12, 0.15)
	floor_mat.metallic = 0.1
	floor_mat.roughness = 0.7
	floor_mesh.material_override = floor_mat
	floor_mesh.position = Vector3(0.0, -0.02, 0.0)
	_viewport.add_child(floor_mesh)
	var ring: MeshInstance3D = MeshInstance3D.new()
	var torus: TorusMesh = TorusMesh.new()
	torus.inner_radius = 3.38
	torus.outer_radius = 3.46
	ring.mesh = torus
	var ring_mat: StandardMaterial3D = StandardMaterial3D.new()
	ring_mat.albedo_color = UiKit.COLOR_ACCENT
	ring_mat.emission_enabled = true
	ring_mat.emission = UiKit.COLOR_ACCENT
	ring_mat.emission_energy_multiplier = 1.6
	ring.material_override = ring_mat
	_viewport.add_child(ring)

	_turntable = Node3D.new()
	_viewport.add_child(_turntable)
	_car = F1CarVisual.new()
	_turntable.add_child(_car)

	var camera: Camera3D = Camera3D.new()
	camera.fov = 34.0
	camera.position = Vector3(4.3, 2.1, 5.0)
	_viewport.add_child(camera)
	camera.look_at_from_position(camera.position, Vector3(0.0, 0.45, 0.0), Vector3.UP)
	camera.current = true

	var hint: Label = UiKit.make_label("Sürükleyerek döndür  •  Tasarım saf görseldir, araç performansını etkilemez", 11, UiKit.COLOR_TEXT_DIM)
	column.add_child(hint)
	var view_row: HBoxContainer = HBoxContainer.new()
	view_row.add_theme_constant_override("separation", 8)
	view_row.add_child(UiKit.make_button("Önden", func() -> void: _set_view(PI), false, 12, 30.0))
	view_row.add_child(UiKit.make_button("Yandan", func() -> void: _set_view(PI * 0.5), false, 12, 30.0))
	view_row.add_child(UiKit.make_button("Arkadan", func() -> void: _set_view(0.0), false, 12, 30.0))
	view_row.add_child(UiKit.make_button("Döndür", func() -> void: _auto_spin = not _auto_spin, false, 12, 30.0))
	column.add_child(view_row)
	_status_label = UiKit.make_label("", 12, UiKit.COLOR_SUCCESS)
	column.add_child(_status_label)
	return column


func _set_view(angle: float) -> void:
	_auto_spin = false
	_spin = angle + 0.55


func _on_preview_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_dragging = (event as InputEventMouseButton).pressed
		if _dragging:
			_auto_spin = false
	elif event is InputEventMouseMotion and _dragging:
		_spin += (event as InputEventMouseMotion).relative.x * 0.01


# ==============================================================================
# SEÇENEKLER
# ==============================================================================
func _build_options_column() -> Control:
	var column: VBoxContainer = VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 10)

	# Hazır tasarımlar
	var presets_card: PanelContainer = UiKit.make_panel(UiKit.COLOR_PANEL, 10, 14, 12)
	var presets_box: VBoxContainer = VBoxContainer.new()
	presets_box.add_theme_constant_override("separation", 8)
	presets_card.add_child(presets_box)
	presets_box.add_child(UiKit.make_label("HAZIR TASARIMLAR", 14, UiKit.COLOR_TEXT, true))
	var grid: GridContainer = GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	for i: int in range(CarDesignDatabase.PRESETS.size()):
		grid.add_child(_make_preset_button(i))
	presets_box.add_child(grid)
	column.add_child(presets_card)

	# Parça seçenekleri
	var parts_card: PanelContainer = UiKit.make_panel(UiKit.COLOR_PANEL, 10, 14, 12)
	var parts_box: VBoxContainer = VBoxContainer.new()
	parts_box.add_theme_constant_override("separation", 6)
	parts_card.add_child(parts_box)
	parts_box.add_child(UiKit.make_label("PARÇA TASARIMLARI", 14, UiKit.COLOR_TEXT, true))
	for key: String in CarDesignDatabase.PART_KEYS:
		parts_box.add_child(_make_option_row(key))
	column.add_child(parts_card)

	# Renkler
	var colors_card: PanelContainer = UiKit.make_panel(UiKit.COLOR_PANEL, 10, 14, 12)
	var colors_box: VBoxContainer = VBoxContainer.new()
	colors_box.add_theme_constant_override("separation", 6)
	colors_card.add_child(colors_box)
	colors_box.add_child(UiKit.make_label("RENKLER", 14, UiKit.COLOR_TEXT, true))
	var color_row: HBoxContainer = HBoxContainer.new()
	color_row.add_theme_constant_override("separation", 10)
	for key: String in CarDesignDatabase.COLOR_KEYS:
		var cell: VBoxContainer = VBoxContainer.new()
		cell.add_child(UiKit.make_label(String(COLOR_LABELS[key]), 11, UiKit.COLOR_TEXT_DIM))
		var picker: ColorPickerButton = ColorPickerButton.new()
		picker.custom_minimum_size = Vector2(86.0, 30.0)
		picker.edit_alpha = false
		picker.focus_mode = Control.FOCUS_NONE
		picker.color = CarDesignDatabase.get_color(_working, key)
		picker.color_changed.connect(func(color: Color) -> void:
			_working[key] = color.to_html(false)
			_working["preset"] = -1
			_commit())
		cell.add_child(picker)
		_color_buttons[key] = picker
		color_row.add_child(cell)
	colors_box.add_child(color_row)
	var livery_note: Label = UiKit.make_label("", 11, UiKit.COLOR_TEXT_DIM)
	livery_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	livery_note.text = "Not: Pilotlar ekranındaki \"Pilotun Takım Renklerini Aracımda Kullan\" açıksa yarışta renkler pilottan gelir; şekiller ve desen her zaman bu tasarımdandır."
	colors_box.add_child(livery_note)
	var livery_toggle: CheckButton = CheckButton.new()
	livery_toggle.text = "Pilotun takım renklerini kullan"
	livery_toggle.focus_mode = Control.FOCUS_NONE
	livery_toggle.button_pressed = GameState.use_driver_livery
	livery_toggle.toggled.connect(func(pressed: bool) -> void:
		AudioManager.play_ui_click()
		GameState.set_use_driver_livery(pressed))
	colors_box.add_child(livery_toggle)
	column.add_child(colors_card)

	var actions: HBoxContainer = HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	actions.add_child(UiKit.make_button("Rastgele Tasarım", func() -> void:
		_working = CarDesignDatabase.random_car_design(_rng)
		_commit(true), true, 13, 34.0))
	actions.add_child(UiKit.make_button("Varsayılana Dön", func() -> void:
		_working = CarDesignDatabase.default_car_design()
		_commit(true), false, 13, 34.0))
	column.add_child(actions)
	return column


func _make_preset_button(index: int) -> Button:
	var preset: Dictionary = CarDesignDatabase.PRESETS[index]
	var button: Button = Button.new()
	button.text = String(preset["name"])
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(128.0, 34.0)
	button.add_theme_font_size_override("font_size", 12)
	var primary: Color = preset["primary"]
	var secondary: Color = preset["secondary"]
	var style: StyleBoxFlat = UiKit.make_style(primary.darkened(0.35), 6, secondary, 2, 8, 6)
	button.add_theme_stylebox_override("normal", style)
	button.add_theme_stylebox_override("hover", UiKit.make_style(primary.darkened(0.15), 6, secondary, 2, 8, 6))
	button.add_theme_stylebox_override("pressed", UiKit.make_style(primary, 6, UiKit.COLOR_PLAYER, 2, 8, 6))
	button.add_theme_color_override("font_color", Color.WHITE)
	button.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.8))
	button.add_theme_constant_override("outline_size", 3)
	button.pressed.connect(func() -> void:
		AudioManager.play_ui_click()
		_working = CarDesignDatabase.preset_car_design(index)
		_commit(true))
	_preset_buttons.append(button)
	return button


func _make_option_row(key: String) -> Control:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var caption: Label = UiKit.make_label(String(PART_LABELS.get(key, key)), 13, UiKit.COLOR_TEXT_DIM)
	caption.custom_minimum_size.x = 96.0
	row.add_child(caption)
	row.add_child(UiKit.make_button("◀", func() -> void: _cycle(key, -1), false, 13, 30.0))
	var info: VBoxContainer = VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 0)
	var name_label: Label = UiKit.make_label("", 13, UiKit.COLOR_TEXT, true)
	var desc_label: Label = UiKit.make_label("", 11, UiKit.COLOR_TEXT_DIM)
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_label.custom_minimum_size.x = 200.0
	info.add_child(name_label)
	info.add_child(desc_label)
	row.add_child(info)
	row.add_child(UiKit.make_button("▶", func() -> void: _cycle(key, 1), false, 13, 30.0))
	_option_labels[key] = [name_label, desc_label]
	return row


func _cycle(key: String, step: int) -> void:
	AudioManager.play_ui_click()
	var design: Dictionary = (_working["design"] as Dictionary).duplicate()
	var count: int = CarDesignDatabase.option_count(key)
	design[key] = posmod(int(design.get(key, 0)) + step, count)
	_working["design"] = design
	_working["preset"] = -1
	_commit()


# ==============================================================================
# UYGULAMA
# ==============================================================================
func _commit(refresh_colors: bool = false) -> void:
	GameState.set_car_design(_working)
	_working = CarDesignDatabase.sanitize_car_design(GameState.car_design)
	_apply_to_preview()
	_refresh_labels()
	if refresh_colors:
		for key: String in _color_buttons.keys():
			(_color_buttons[key] as ColorPickerButton).color = CarDesignDatabase.get_color(_working, key)
	var preset: int = int(_working.get("preset", -1))
	_status_label.text = ("Hazır tasarım: %s — kaydedildi" % String(CarDesignDatabase.PRESETS[preset]["name"])) if preset >= 0 else "Özel tasarım — kaydedildi"


func _apply_to_preview() -> void:
	if _car == null:
		return
	_car.set_design(_working.get("design", {}))
	_car.set_design_colors(CarDesignDatabase.get_color(_working, "primary"), CarDesignDatabase.get_color(_working, "secondary"),
		CarDesignDatabase.get_color(_working, "accent"), CarDesignDatabase.get_color(_working, "helmet"))


func _refresh_labels() -> void:
	var design: Dictionary = _working.get("design", {})
	for key: String in _option_labels.keys():
		var labels: Array = _option_labels[key]
		var index: int = int(design.get(key, 0))
		(labels[0] as Label).text = "%s  (%d/%d)" % [CarDesignDatabase.option_name(key, index), index + 1, CarDesignDatabase.option_count(key)]
		(labels[1] as Label).text = CarDesignDatabase.option_desc(key, index)
