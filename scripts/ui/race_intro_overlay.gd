class_name RaceIntroOverlay
extends Control
## F1 AutoRace PC — Yarış öncesi tanıtım kartı (Gerçek GP dışındaki yarışlar; GP'nin kendi brifingi var).
## Pist adı / ülke, mini harita, tur / araç / uzunluk / grid sırası, hedef ve rakip seviyesi, kısa kontrol
## hatırlatması ve büyük "BAŞLA" butonu (Enter / Space). Basınca start_requested yayılır → 5 kırmızı ışık.

signal start_requested

var _start_button: Button
var _started: bool = false


## info: {mode_title, mode_color, track (Dictionary), laps, cars, grid, target, rivals, spline}
func setup(info: Dictionary) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var shade: ColorRect = ColorRect.new()
	shade.color = Color(0.0, 0.0, 0.0, 0.45)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var card: PanelContainer = PanelContainer.new()
	card.custom_minimum_size = Vector2(820, 0)
	var style: StyleBoxFlat = GameTheme.make_style(Color(0.07, 0.08, 0.10, 0.96), 6, info.get("mode_color", GameTheme.COLOR_ACCENT), 0, 30, 22)
	style.border_width_top = 5
	style.shadow_color = Color(0, 0, 0, 0.6)
	style.shadow_size = 26
	card.add_theme_stylebox_override("panel", style)
	center.add_child(card)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	card.add_child(vbox)

	var track: Dictionary = info.get("track", {})
	vbox.add_child(UiKit.make_label(String(info.get("mode_title", "")), 15, info.get("mode_color", GameTheme.COLOR_ACCENT), true))
	var title_row: HBoxContainer = HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 14)
	var name_label: Label = UiKit.make_label(String(track.get("name", "")).to_upper(), 40, Color.WHITE, true)
	title_row.add_child(name_label)
	var country: Label = UiKit.make_label(String(track.get("country", "")), 18, GameTheme.COLOR_TEXT_DIM, true)
	country.size_flags_vertical = Control.SIZE_SHRINK_END
	title_row.add_child(country)
	vbox.add_child(title_row)

	var body: HBoxContainer = HBoxContainer.new()
	body.add_theme_constant_override("separation", 22)
	vbox.add_child(body)

	# Mini harita.
	var map_frame: PanelContainer = PanelContainer.new()
	map_frame.custom_minimum_size = Vector2(300, 220)
	map_frame.add_theme_stylebox_override("panel", GameTheme.make_style(Color(0.04, 0.045, 0.06), 4, GameTheme.COLOR_BORDER, 1, 4, 4))
	var minimap: TrackMinimap = TrackMinimap.new()
	minimap.custom_minimum_size = Vector2(290, 210)
	map_frame.add_child(minimap)
	body.add_child(map_frame)
	var spline: Variant = info.get("spline", null)
	if spline is TrackSpline:
		minimap.setup_track(spline as TrackSpline, track, false)

	# Bilgiler.
	var facts: VBoxContainer = VBoxContainer.new()
	facts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	facts.add_theme_constant_override("separation", 8)
	body.add_child(facts)
	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 26)
	grid.add_theme_constant_override("v_separation", 6)
	var laps_text: String = String(info.get("laps_text", ""))
	_add_fact(grid, "TUR", laps_text if not laps_text.is_empty() else "%d" % int(info.get("laps", 5)))
	_add_fact(grid, "ARAÇ", "%d" % int(info.get("cars", 8)))
	_add_fact(grid, "PİST UZUNLUĞU", "%s m" % UiKit.format_number(roundi(float(track.get("length_meters", 0.0)))))
	_add_fact(grid, "START SIRAN", "P%d" % int(info.get("grid", 1)))
	facts.add_child(grid)
	var target: String = String(info.get("target", ""))
	if not target.is_empty():
		facts.add_child(_make_badge_row("target", "HEDEF", target, GameTheme.COLOR_GOLD))
	facts.add_child(_make_badge_row("drivers", "RAKİPLER", String(info.get("rivals", "")), GameTheme.COLOR_TEXT))

	var spacer: Control = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	facts.add_child(spacer)
	var keys: Label = UiKit.make_label("A / D: sür   •   S: yavaşla (düzlük)   •   L: otomatik yarış çizgisi   •   Gaz ve fren otomatik", 13, GameTheme.COLOR_TEXT_DIM)
	keys.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	facts.add_child(keys)

	_start_button = UiKit.make_button("BAŞLA  ▶", _request_start, true, 24, 60.0)
	vbox.add_child(_start_button)
	var hint: Label = UiKit.make_label("Kolda A ile de başlayabilirsin" if PadInput.using_gamepad else "Enter / Space ile de başlayabilirsin", 12, GameTheme.COLOR_TEXT_DIM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(hint)
	UiFx.enter(card, 0.0, 0.3)


func _add_fact(grid: GridContainer, caption: String, value: String) -> void:
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", -4)
	box.add_child(UiKit.make_label(caption, 12, GameTheme.COLOR_TEXT_DIM, true))
	box.add_child(UiKit.make_label(value, 28, Color.WHITE, true))
	grid.add_child(box)


func _make_badge_row(icon: String, caption: String, value: String, color: Color) -> Control:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var glyph: IconGlyph = IconGlyph.new(icon, color, 22.0)
	glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(glyph)
	var key: Label = UiKit.make_label(caption, 13, GameTheme.COLOR_TEXT_DIM, true)
	key.custom_minimum_size = Vector2(86, 0)
	key.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(key)
	row.add_child(UiKit.make_label(value, 18, color, true))
	return row


func _unhandled_input(event: InputEvent) -> void:
	if _started:
		return
	if event is InputEventJoypadButton and event.is_action_pressed("ui_accept") and not event.is_echo():
		get_viewport().set_input_as_handled()
		AudioManager.play_ui_confirm()
		_request_start()
		return
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var key: int = (event as InputEventKey).keycode
		if key == KEY_ENTER or key == KEY_KP_ENTER or key == KEY_SPACE:
			get_viewport().set_input_as_handled()
			AudioManager.play_ui_confirm()
			_request_start()


func _request_start() -> void:
	if _started:
		return
	_started = true
	start_requested.emit()
	var tween: Tween = create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.25)
	tween.tween_callback(queue_free)
