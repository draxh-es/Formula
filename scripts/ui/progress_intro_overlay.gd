class_name ProgressIntroOverlay
extends Control
## F1 AutoRace PC — "Nasıl İlerlerim?" tanıtımı: oyunun ilerleme döngüsünü 4 kartla anlatır
## (Yarış → Kazan & Aç → Birleştir → Yüksel). İlk açılışta bir kez, sonra Ayarlar'dan tekrar açılabilir.

signal closed

var _steps: Array[Dictionary] = []
var _index: int = 0
var _icon: IconGlyph
var _step_label: Label
var _title: Label
var _text: Label
var _dots: HBoxContainer
var _back_button: Button
var _next_button: Button
var _card: PanelContainer


func _ready() -> void:
	_steps = ProgressGuide.get_intro_steps()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var shade: ColorRect = ColorRect.new()
	shade.color = Color(0.0, 0.0, 0.0, 0.72)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	_card = PanelContainer.new()
	_card.custom_minimum_size = Vector2(560, 0)
	var style: StyleBoxFlat = GameTheme.make_style(Color(0.09, 0.10, 0.13, 0.98), 6, GameTheme.COLOR_ACCENT, 0, 34, 26)
	style.border_width_top = 4
	style.shadow_color = Color(0, 0, 0, 0.6)
	style.shadow_size = 24
	_card.add_theme_stylebox_override("panel", style)
	center.add_child(_card)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	_card.add_child(vbox)

	var header: Label = UiKit.make_label("NASIL İLERLERİM?", 14, GameTheme.COLOR_ACCENT, true)
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(header)

	var icon_center: CenterContainer = CenterContainer.new()
	_icon = IconGlyph.new("race", Color.WHITE, 72.0)
	icon_center.add_child(_icon)
	vbox.add_child(icon_center)

	_step_label = UiKit.make_label("", 12, GameTheme.COLOR_TEXT_DIM, true)
	_step_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_step_label)
	_title = UiKit.make_label("", 34, Color.WHITE, true)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_title)
	_text = UiKit.make_label("", 16, GameTheme.COLOR_TEXT)
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(490, 96)
	vbox.add_child(_text)

	var dots_center: CenterContainer = CenterContainer.new()
	_dots = HBoxContainer.new()
	_dots.add_theme_constant_override("separation", 8)
	dots_center.add_child(_dots)
	vbox.add_child(dots_center)

	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	var skip: Button = UiKit.make_button("Atla", _close, false, 14, 42.0)
	GameTheme.apply_button_style(skip, GameTheme.Kind.GHOST)
	skip.custom_minimum_size.x = 110
	buttons.add_child(skip)
	_back_button = UiKit.make_button("Geri", func() -> void: _show(_index - 1), false, 15, 42.0)
	_back_button.custom_minimum_size.x = 130
	buttons.add_child(_back_button)
	_next_button = UiKit.make_button("İleri", _on_next, true, 16, 42.0)
	_next_button.custom_minimum_size.x = 170
	buttons.add_child(_next_button)
	vbox.add_child(buttons)

	_show(0)
	UiFx.enter(_card, 0.0, 0.3)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var key: int = (event as InputEventKey).keycode
		if key == KEY_ENTER or key == KEY_SPACE or key == KEY_RIGHT:
			_on_next()
			get_viewport().set_input_as_handled()
		elif key == KEY_LEFT:
			_show(_index - 1)
			get_viewport().set_input_as_handled()
		elif key == KEY_ESCAPE:
			_close()
			get_viewport().set_input_as_handled()


func _show(index: int) -> void:
	_index = clampi(index, 0, _steps.size() - 1)
	var step: Dictionary = _steps[_index]
	_icon.set_icon(String(step["icon"]), Color.WHITE)
	_step_label.text = "ADIM %d / %d" % [_index + 1, _steps.size()]
	_title.text = String(step["title"])
	_text.text = String(step["text"])
	_back_button.disabled = _index == 0
	_next_button.text = "Başla!" if _index == _steps.size() - 1 else "İleri"
	for child: Node in _dots.get_children():
		child.queue_free()
	for i: int in range(_steps.size()):
		var dot: ColorRect = ColorRect.new()
		dot.custom_minimum_size = Vector2(26 if i == _index else 10, 6)
		dot.color = GameTheme.COLOR_ACCENT if i == _index else Color(1, 1, 1, 0.2)
		_dots.add_child(dot)
	UiFx.pulse(_icon, 1.15, 0.3)


func _on_next() -> void:
	if _index >= _steps.size() - 1:
		_close()
	else:
		_show(_index + 1)


func _close() -> void:
	GameState.mark_progress_intro_seen()
	closed.emit()
	var tween: Tween = create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.18)
	tween.tween_callback(queue_free)
