extends Node3D
## F1 AutoRace PC — Aşama 2 pist önizleme sahnesi.
##
## TEK KAMERA MODU: Oyundaki sabit araç arkası (chase) kamera. Kamera geçişi / kuşbakışı yoktur.
## Space: önizleme hızı 1x / 4x / 10x  •  ESC: Ana menüye dön

const MAIN_MENU_SCENE: String = "res://scenes/main.tscn"

## Chase kamera parametreleri (oyundaki kamerayla aynı).
const CAMERA_HEIGHT: float = 4.2
const CAMERA_BACK_DISTANCE: float = 8.5
const CAMERA_LOOK_AHEAD: float = 28.0
const CAMERA_FOV: float = 60.0

const PREVIEW_SPEEDS: Array[float] = [1.0, 4.0, 10.0]

const COLOR_PANEL: Color = Color(0.1059, 0.1216, 0.1647, 0.92)
const COLOR_PANEL_LIGHT: Color = Color(0.1412, 0.1608, 0.2118)
const COLOR_ACCENT: Color = Color(0.8824, 0.0235, 0.0)
const COLOR_TEXT: Color = Color(0.93, 0.94, 0.96)
const COLOR_TEXT_DIM: Color = Color(0.58, 0.62, 0.70)
const COLOR_BORDER: Color = Color(0.20, 0.23, 0.30)
const COLOR_GREEN: Color = Color(0.2, 0.85, 0.45)
const COLOR_BRAKE: Color = Color(1.0, 0.25, 0.2)
const COLOR_SECTOR: Array[Color] = [Color(0.88, 0.02, 0.0), Color(0.2, 0.6, 1.0), Color(1.0, 0.8, 0.15)]

var _builder: TrackBuilder3D = null
var _spline: TrackSpline = null
var _track_data: Dictionary = {}
var _track_ids: Array[String] = []
var _track_index: int = 0

var _distance: float = 0.0
var _speed_index: int = 0
var _top_speed: float = 80.0
var _lap_time: float = 0.0
var _last_lap_time: float = -1.0

var _camera: Camera3D = null
var _marker: Node3D = null

# HUD
var _name_label: Label
var _country_label: Label
var _info_labels: Dictionary = {}
var _sector_chip: PanelContainer
var _sector_label: Label
var _brake_chip: PanelContainer
var _brake_label: Label
var _speed_button: Button
var _gates_button: Button
var _minimap: TrackMiniMap


# ==============================================================================
# MİNİ HARİTA
# ==============================================================================
class TrackMiniMap extends Control:
	var outline: PackedVector2Array = PackedVector2Array()
	var gate_points: PackedVector2Array = PackedVector2Array()
	var start_point: Vector2 = Vector2(-1.0, -1.0)
	var marker_point: Vector2 = Vector2(-1.0, -1.0)
	var padding: float = 16.0

	func _map(point: Vector2) -> Vector2:
		var map_size: float = minf(size.x, size.y) - padding * 2.0
		var origin: Vector2 = (size - Vector2(map_size, map_size)) * 0.5
		return origin + point * map_size

	func _draw() -> void:
		if outline.size() < 3:
			return
		var points: PackedVector2Array = PackedVector2Array()
		for point: Vector2 in outline:
			points.append(_map(point))
		points.append(points[0])
		draw_polyline(points, Color(0.0, 0.0, 0.0, 0.55), 8.0, true)
		draw_polyline(points, Color(0.96, 0.96, 0.98), 4.5, true)
		for gate: Vector2 in gate_points:
			draw_circle(_map(gate), 4.5, Color(0.25, 0.65, 1.0))
		if start_point.x >= 0.0:
			var start: Vector2 = _map(start_point)
			draw_rect(Rect2(start - Vector2(4.0, 4.0), Vector2(8.0, 8.0)), Color(0.05, 0.05, 0.05))
			draw_rect(Rect2(start - Vector2(4.0, 4.0), Vector2(4.0, 4.0)), Color.WHITE)
			draw_rect(Rect2(start, Vector2(4.0, 4.0)), Color.WHITE)
		if marker_point.x >= 0.0:
			var marker: Vector2 = _map(marker_point)
			draw_circle(marker, 7.5, Color.WHITE)
			draw_circle(marker, 5.5, Color(0.88, 0.02, 0.0))


# ==============================================================================
# YAŞAM DÖNGÜSÜ
# ==============================================================================
func _ready() -> void:
	_track_ids = TrackDatabase.get_track_ids()
	_track_index = maxi(_track_ids.find(TrackDatabase.DEFAULT_TRACK_ID), 0)

	_builder = TrackBuilder3D.new()
	_builder.name = "TrackBuilder"
	add_child(_builder)

	_camera = Camera3D.new()
	_camera.name = "ChaseCamera"
	_camera.fov = CAMERA_FOV
	_camera.near = 0.1
	_camera.far = 4000.0
	add_child(_camera)
	_camera.make_current()

	_marker = _create_preview_marker()
	add_child(_marker)

	_build_hud()
	_load_track(_track_index)


func _process(delta: float) -> void:
	if _spline == null:
		return
	var multiplier: float = PREVIEW_SPEEDS[_speed_index]
	var speed: float = _spline.get_reference_speed(_distance, _top_speed)
	_distance += speed * multiplier * delta
	_lap_time += delta * multiplier
	if _distance >= _spline.get_total_length():
		_last_lap_time = _lap_time
		_lap_time = 0.0
	_distance = _spline.wrap_distance(_distance)

	_update_camera()
	_update_hud(speed)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause_race") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_return_to_menu()
		return
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if key_event.pressed and not key_event.echo and key_event.physical_keycode == KEY_SPACE:
			get_viewport().set_input_as_handled()
			_cycle_speed()


# ==============================================================================
# PİST YÜKLEME
# ==============================================================================
func _load_track(index: int) -> void:
	if _track_ids.is_empty():
		return
	_track_index = posmod(index, _track_ids.size())
	var data: Dictionary = TrackDatabase.get_track_by_id(_track_ids[_track_index])
	_spline = _builder.build_track(data)
	_track_data = data
	_distance = 0.0
	_lap_time = 0.0
	_last_lap_time = -1.0
	if _spline == null:
		return
	_top_speed = _spline.get_calibrated_top_speed(float(data.get("target_lap_time_sec", 75.0)))
	_refresh_track_info()
	_update_camera()
	print("[Pist Önizleme] %s oluşturuldu: %.0f m, %d örnek, %.1f ms" % [
		String(data.get("name", "")), _spline.get_total_length(), _spline.get_sample_count(), _builder.get_last_build_msec()
	])


func _load_random_track() -> void:
	var current_id: String = _track_ids[_track_index] if not _track_ids.is_empty() else ""
	var random_track: Dictionary = TrackDatabase.get_random_track(current_id)
	_load_track(_track_ids.find(String(random_track.get("id", ""))))


func _cycle_speed() -> void:
	_speed_index = (_speed_index + 1) % PREVIEW_SPEEDS.size()
	if _speed_button != null:
		_speed_button.text = "Önizleme Hızı: %dx  (Space)" % int(PREVIEW_SPEEDS[_speed_index])


func _toggle_card_gates() -> void:
	_builder.set_card_gates_visible(not _builder.are_card_gates_visible())
	_gates_button.text = "Kart Kapılarını Gizle" if _builder.are_card_gates_visible() else "Kart Kapılarını Göster"


func _return_to_menu() -> void:
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)


# ==============================================================================
# KAMERA (TEK MOD: ARAÇ ARKASI)
# ==============================================================================
func _update_camera() -> void:
	if _spline == null:
		return
	var camera_position: Vector3 = _spline.get_position_at(_distance - CAMERA_BACK_DISTANCE) + Vector3(0.0, CAMERA_HEIGHT, 0.0)
	var look_target: Vector3 = _spline.get_position_at(_distance + CAMERA_LOOK_AHEAD)
	_camera.global_position = camera_position
	_camera.look_at(look_target, Vector3.UP)

	_marker.global_transform = _spline.get_transform_at(_distance, 0.0)


func _create_preview_marker() -> Node3D:
	# Basit önizleme işaretçisi (gerçek araç modeli Aşama 3'te).
	var root: Node3D = Node3D.new()
	root.name = "PreviewMarker"
	var body_material: StandardMaterial3D = StandardMaterial3D.new()
	body_material.albedo_color = Color(0.88, 0.02, 0.0)
	var dark_material: StandardMaterial3D = StandardMaterial3D.new()
	dark_material.albedo_color = Color(0.08, 0.08, 0.1)
	_add_marker_box(root, Vector3(1.0, 0.45, 4.6), Vector3(0.0, 0.42, 0.0), body_material)
	_add_marker_box(root, Vector3(1.9, 0.12, 0.6), Vector3(0.0, 0.3, -2.5), body_material)
	_add_marker_box(root, Vector3(1.6, 0.12, 0.5), Vector3(0.0, 0.95, 2.1), body_material)
	for wheel_pos: Vector3 in [Vector3(-0.85, 0.33, -1.5), Vector3(0.85, 0.33, -1.5), Vector3(-0.85, 0.36, 1.6), Vector3(0.85, 0.36, 1.6)]:
		_add_marker_box(root, Vector3(0.45, 0.66, 0.7), wheel_pos, dark_material)
	return root


func _add_marker_box(parent: Node3D, box_size: Vector3, local_position: Vector3, material: Material) -> void:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = box_size
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = local_position
	parent.add_child(instance)


# ==============================================================================
# HUD
# ==============================================================================
func _build_hud() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.name = "HUD"
	add_child(layer)

	var root: Control = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)

	# ---------------- Sol üst bilgi paneli ----------------
	var panel: PanelContainer = PanelContainer.new()
	panel.position = Vector2(16.0, 16.0)
	panel.custom_minimum_size = Vector2(360.0, 0.0)
	panel.add_theme_stylebox_override("panel", _make_style(COLOR_PANEL, 10, COLOR_BORDER, 1, 16, 14))
	root.add_child(panel)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	panel.add_child(vbox)

	vbox.add_child(_make_label("PİST ÖNİZLEME  •  AŞAMA 2", 11, COLOR_TEXT_DIM, true))

	var selector: HBoxContainer = HBoxContainer.new()
	selector.add_theme_constant_override("separation", 6)
	selector.add_child(_make_button("< Önceki Pist", func() -> void: _load_track(_track_index - 1)))
	selector.add_child(_make_button("Sonraki Pist >", func() -> void: _load_track(_track_index + 1)))
	selector.add_child(_make_button("Rastgele", _load_random_track, true))
	vbox.add_child(selector)

	_name_label = _make_label("", 22, COLOR_TEXT, true)
	_name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_name_label)
	_country_label = _make_label("", 13, COLOR_TEXT_DIM)
	_country_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_country_label)

	var line: ColorRect = ColorRect.new()
	line.color = COLOR_ACCENT
	line.custom_minimum_size = Vector2(0.0, 2.0)
	vbox.add_child(line)

	for key: String in ["length", "laps", "target", "estimate", "width", "theme", "difficulty", "speed", "curvature", "lap"]:
		var row: HBoxContainer = HBoxContainer.new()
		var key_label: Label = _make_label(_info_title(key), 13, COLOR_TEXT_DIM)
		key_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(key_label)
		var value_label: Label = _make_label("-", 13, COLOR_TEXT, true)
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(value_label)
		vbox.add_child(row)
		_info_labels[key] = value_label

	var chips: HBoxContainer = HBoxContainer.new()
	chips.add_theme_constant_override("separation", 8)
	_sector_label = _make_label("SEKTÖR 1", 13, Color.WHITE, true)
	_sector_chip = _make_chip(_sector_label, COLOR_SECTOR[0])
	chips.add_child(_sector_chip)
	_brake_label = _make_label("GAZ", 13, Color.WHITE, true)
	_brake_chip = _make_chip(_brake_label, COLOR_GREEN)
	chips.add_child(_brake_chip)
	vbox.add_child(chips)

	_speed_button = _make_button("Önizleme Hızı: 1x  (Space)", _cycle_speed)
	vbox.add_child(_speed_button)
	_gates_button = _make_button("Kart Kapılarını Gizle", _toggle_card_gates)
	vbox.add_child(_gates_button)
	vbox.add_child(_make_button("Ana Menüye Dön  (ESC)", _return_to_menu, true))

	# ---------------- Sağ üst mini harita ----------------
	var map_panel: PanelContainer = PanelContainer.new()
	map_panel.set_anchor(SIDE_LEFT, 1.0)
	map_panel.set_anchor(SIDE_RIGHT, 1.0)
	map_panel.offset_left = -276.0
	map_panel.offset_right = -16.0
	map_panel.offset_top = 16.0
	map_panel.offset_bottom = 300.0
	map_panel.add_theme_stylebox_override("panel", _make_style(Color(0.06, 0.07, 0.09, 0.88), 14, COLOR_BORDER, 2, 8, 8))
	root.add_child(map_panel)

	var map_box: VBoxContainer = VBoxContainer.new()
	map_box.add_theme_constant_override("separation", 2)
	map_panel.add_child(map_box)
	map_box.add_child(_make_label("MİNİ HARİTA", 11, COLOR_TEXT_DIM, true))
	_minimap = TrackMiniMap.new()
	_minimap.custom_minimum_size = Vector2(240.0, 240.0)
	_minimap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_box.add_child(_minimap)

	# ---------------- Alt ipucu ----------------
	var hint: Label = _make_label("Space: Önizleme hızı 1x / 4x / 10x   •   ESC: Ana Menü   •   Tek kamera: Araç Arkası", 12, COLOR_TEXT_DIM)
	hint.set_anchor(SIDE_TOP, 1.0)
	hint.set_anchor(SIDE_BOTTOM, 1.0)
	hint.set_anchor(SIDE_RIGHT, 1.0)
	hint.offset_left = 16.0
	hint.offset_top = -32.0
	hint.offset_bottom = -10.0
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(hint)


func _info_title(key: String) -> String:
	match key:
		"length":
			return "Uzunluk"
		"laps":
			return "GP Tur Sayısı"
		"target":
			return "Hedef Tur Süresi"
		"estimate":
			return "Önizleme Turu (son)"
		"width":
			return "Pist Genişliği"
		"theme":
			return "Tema"
		"difficulty":
			return "Zorluk"
		"speed":
			return "Referans Hız"
		"curvature":
			return "Viraj Keskinliği"
		"lap":
			return "Takvim"
	return key


func _refresh_track_info() -> void:
	var calendar_round: int = TrackDatabase.SEASON_ORDER.find(String(_track_data.get("id", ""))) + 1
	_name_label.text = String(_track_data.get("name", ""))
	_country_label.text = "%s  •  %s\n%s" % [
		String(_track_data.get("country", "")),
		String(_track_data.get("gp_name", "")),
		String(_track_data.get("description", "")),
	]
	_set_info("length", "%s m" % _format_number(roundi(float(_track_data.get("length_meters", 0.0)))))
	_set_info("laps", "%d tur" % int(_track_data.get("gp_laps", 0)))
	_set_info("target", "%s" % _format_time(float(_track_data.get("target_lap_time_sec", 0.0))))
	_set_info("estimate", "-")
	_set_info("width", "%.1f m" % float(_track_data.get("track_width", 0.0)))
	_set_info("theme", TrackDatabase.get_theme_name(String(_track_data.get("theme", ""))))
	_set_info("difficulty", "%d / 5" % int(_track_data.get("difficulty", 1)))
	_set_info("lap", "%d. yarış / %d  •  %d/%d" % [calendar_round, TrackDatabase.SEASON_ORDER.size(), _track_index + 1, _track_ids.size()])

	_minimap.outline = _spline.get_2d_outline_points(160)
	var gates: PackedVector2Array = PackedVector2Array()
	for gate_distance: float in _spline.get_card_gate_distances():
		gates.append(_spline.world_to_map_point(_spline.get_position_at(gate_distance)))
	_minimap.gate_points = gates
	_minimap.start_point = _spline.world_to_map_point(_spline.get_position_at(0.0))
	_minimap.queue_redraw()


func _update_hud(speed: float) -> void:
	if _spline == null or _name_label == null:
		return
	var sample: Dictionary = _spline.sample_at_distance(_distance)
	var sector: int = int(sample.get("sector", 1))
	var braking: bool = bool(sample.get("is_braking_zone", false))
	var curvature: float = float(sample.get("curvature", 0.0))

	_set_info("speed", "%d km/sa" % roundi(speed * 3.6))
	_set_info("curvature", "%d%%" % roundi(curvature * 100.0))
	if _last_lap_time > 0.0:
		_set_info("estimate", _format_time(_last_lap_time))

	_sector_label.text = "SEKTÖR %d" % sector
	_sector_chip.add_theme_stylebox_override("panel", _make_style(COLOR_SECTOR[clampi(sector - 1, 0, 2)], 6, Color(0, 0, 0, 0), 0, 12, 5))
	if braking:
		_brake_label.text = "FREN BÖLGESİ"
		_brake_chip.add_theme_stylebox_override("panel", _make_style(COLOR_BRAKE, 6, Color(0, 0, 0, 0), 0, 12, 5))
	elif _spline.is_in_pit_window(_distance):
		_brake_label.text = "PİT BÖLGESİ"
		_brake_chip.add_theme_stylebox_override("panel", _make_style(Color(0.9, 0.55, 0.1), 6, Color(0, 0, 0, 0), 0, 12, 5))
	else:
		_brake_label.text = "GAZ"
		_brake_chip.add_theme_stylebox_override("panel", _make_style(COLOR_GREEN.darkened(0.25), 6, Color(0, 0, 0, 0), 0, 12, 5))

	_minimap.marker_point = _spline.world_to_map_point(_spline.get_position_at(_distance))
	_minimap.queue_redraw()


func _set_info(key: String, value: String) -> void:
	if _info_labels.has(key):
		(_info_labels[key] as Label).text = value


# ==============================================================================
# UI YARDIMCILARI
# ==============================================================================
func _make_style(bg_color: Color, radius: int, border_color: Color, border_width: int, pad_h: int, pad_v: int) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = bg_color
	style.set_corner_radius_all(radius)
	style.border_color = border_color
	style.set_border_width_all(border_width)
	style.content_margin_left = float(pad_h)
	style.content_margin_right = float(pad_h)
	style.content_margin_top = float(pad_v)
	style.content_margin_bottom = float(pad_v)
	style.anti_aliasing = true
	return style


func _make_label(text: String, font_size: int, color: Color, bold: bool = false) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	if bold:
		label.add_theme_constant_override("outline_size", 1)
		label.add_theme_color_override("font_outline_color", color)
	return label


func _make_chip(label: Label, color: Color) -> PanelContainer:
	var chip: PanelContainer = PanelContainer.new()
	chip.add_theme_stylebox_override("panel", _make_style(color, 6, Color(0, 0, 0, 0), 0, 12, 5))
	chip.add_child(label)
	return chip


func _make_button(text: String, callback: Callable, accent: bool = false) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.custom_minimum_size = Vector2(0.0, 34.0)
	var base: Color = COLOR_ACCENT if accent else COLOR_PANEL_LIGHT
	button.add_theme_stylebox_override("normal", _make_style(base, 6, COLOR_BORDER, 0 if accent else 1, 10, 4))
	button.add_theme_stylebox_override("hover", _make_style(base.lightened(0.15), 6, COLOR_ACCENT, 1, 10, 4))
	button.add_theme_stylebox_override("pressed", _make_style(base.darkened(0.2), 6, COLOR_ACCENT, 1, 10, 4))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_font_size_override("font_size", 13)
	button.add_theme_color_override("font_color", COLOR_TEXT)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.pressed.connect(callback)
	return button


func _format_time(seconds: float) -> String:
	var total_ms: int = roundi(seconds * 1000.0)
	var minutes: int = total_ms / 60000
	var secs: int = (total_ms / 1000) % 60
	var ms: int = total_ms % 1000
	return "%d:%02d.%03d" % [minutes, secs, ms]


func _format_number(value: int) -> String:
	var digits: String = str(absi(value))
	var result: String = ""
	var count: int = 0
	for i: int in range(digits.length() - 1, -1, -1):
		result = digits[i] + result
		count += 1
		if count % 3 == 0 and i > 0:
			result = "." + result
	return ("-" if value < 0 else "") + result
