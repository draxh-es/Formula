class_name TimeTrialPanel
extends Control
## F1 AutoRace PC — Zamana karşı pist seçimi (Yarış sekmesi → Antrenman → "Zamana Karşı").
##
## 25 pist; her birinde rekor tur ve hayalet var mı gösterilir. Seçince tek araçlı zamana karşı yarışı başlar.
## Kapat: buton, ESC veya kolda B.

const COLUMNS: int = 3


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var background: ColorRect = ColorRect.new()
	background.color = Color(0.01, 0.015, 0.03, 0.82)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel: PanelContainer = UiKit.make_panel(UiKit.COLOR_PANEL, 10, 22, 18)
	panel.custom_minimum_size = Vector2(900.0, 0.0)
	center.add_child(panel)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)

	var header: HBoxContainer = HBoxContainer.new()
	box.add_child(header)
	var titles: VBoxContainer = VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_child(UiKit.make_label("ZAMANA KARŞI", 26, TimeTrialController.COLOR_RECORD, true))
	var detail: Label = UiKit.make_label("Pistte yalnızsın. Her turun kaydedilir; rekor turun hayalet olarak yanında sürer. Çime çıkılan tur geçersiz. Ödül yok — saf hız.", 13, UiKit.COLOR_TEXT_DIM)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	titles.add_child(detail)
	header.add_child(titles)
	var close: Button = UiKit.make_button("Kapat", _close, false, 14, 38.0)
	close.custom_minimum_size.x = 120.0
	close.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	header.add_child(close)

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0.0, 440.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	box.add_child(scroll)
	var grid: GridContainer = GridContainer.new()
	grid.columns = COLUMNS
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(grid)

	var first: bool = true
	for track: Dictionary in TrackDatabase.get_all_tracks():
		var track_id: String = String(track.get("id", ""))
		var best: float = GameState.get_time_trial_best(track_id)
		var text: String = "%s\n%s" % [String(track.get("name", track_id)),
			"Rekor  %s" % UiKit.format_lap_time(best) if best > 0.0 else "Rekor yok"]
		var button: Button = UiKit.make_button(text, _start.bind(track_id), false, 14, 58.0)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if best > 0.0:
			button.add_theme_color_override("font_color", Color(0.85, 0.75, 1.0))
		if first:
			button.set_meta("pad_default", true)
			first = false
		grid.add_child(button)
	UiFx.enter(panel)


func _start(track_id: String) -> void:
	GameState.launch_race(GameState.make_time_trial_race_config(track_id))


func _close() -> void:
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()
