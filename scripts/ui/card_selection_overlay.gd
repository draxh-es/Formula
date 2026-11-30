class_name CardSelectionOverlay
extends Control
## F1 AutoRace PC — Tur içi yetenek kartı seçim ekranı (Aşama 5).
##
## Yarış yöneticisi get_tree().paused = true yaptığında açılır; PROCESS_MODE_ALWAYS sayesinde
## duraklatılmış ağaçta da girdi alır ve animasyon oynatır.
## Seçim: fareyle tıklama veya 1 / 2 / 3 tuşları. Yenileme: buton veya R tuşu.
## Açıldıktan sonraki ilk INPUT_LOCK_TIME saniyede yanlışlıkla basmaları yok sayar.

signal card_selected(card: Dictionary)
signal reroll_requested()

const INPUT_LOCK_TIME: float = 0.25
const CARD_SIZE: Vector2 = Vector2(272.0, 344.0)
const BG_COLOR: Color = Color(0.01, 0.015, 0.03, 0.78)
const CARD_BG: Color = Color(0.075, 0.085, 0.115, 0.98)
const CARD_BG_HOVER: Color = Color(0.10, 0.115, 0.155, 1.0)

var _cards: Array[Dictionary] = []
var _card_panels: Array[PanelContainer] = []
var _normal_styles: Array[StyleBoxFlat] = []
var _hover_styles: Array[StyleBoxFlat] = []
var _hovered_index: int = -1
var _input_unlock_msec: int = 0
var _selection_made: bool = false
var _time: float = 0.0
var _remaining_rerolls: int = 0

var _subtitle_label: Label
var _cards_row: HBoxContainer
var _reroll_button: Button
var _content: VBoxContainer
var _built: bool = false
var _hint_label: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	visible = false


# ==============================================================================
# GENEL API
# ==============================================================================
## 3 kart seçeneğini gösterir. remaining_rerolls: kalan VIP yenileme hakkı.
func open_choices(cards: Array[Dictionary], remaining_rerolls: int, lap_info: String) -> void:
	_build()
	_cards = cards.duplicate()
	_remaining_rerolls = remaining_rerolls
	_selection_made = false
	_hovered_index = -1
	_input_unlock_msec = Time.get_ticks_msec() + int(INPUT_LOCK_TIME * 1000.0)
	_subtitle_label.text = lap_info
	_hint_label.text = "←/→ ile seç, A ile al  •  Y: Yenile" if PadInput.using_gamepad else "Tıkla veya 1 / 2 / 3 tuşuna bas  •  R: Yenile"
	_rebuild_cards()
	_update_reroll_button()
	if PadInput.using_gamepad:
		_move_pad_highlight(0)

	var was_visible: bool = visible
	visible = true
	if not was_visible:
		modulate = Color(1.0, 1.0, 1.0, 0.0)
		_content.scale = Vector2(0.96, 0.96)
		var tween: Tween = create_tween()
		tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tween.set_parallel(true)
		tween.tween_property(self, "modulate:a", 1.0, 0.16)
		tween.tween_property(_content, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		# Yenilemede kartlar kısa bir parlamayla değişir.
		_cards_row.modulate = Color(1.6, 1.6, 1.6, 0.0)
		var refresh: Tween = create_tween()
		refresh.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		refresh.tween_property(_cards_row, "modulate", Color.WHITE, 0.22)


func close() -> void:
	visible = false
	_selection_made = true
	_hovered_index = -1
	_cards.clear()


func is_open() -> bool:
	return visible


# ==============================================================================
# GİRDİ
# ==============================================================================
func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		_handle_pad_input(event)
		return
	if not (event is InputEventKey):
		return
	var key_event: InputEventKey = event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	var index: int = -1
	match key_event.physical_keycode:
		KEY_1, KEY_KP_1:
			index = 0
		KEY_2, KEY_KP_2:
			index = 1
		KEY_3, KEY_KP_3:
			index = 2
		KEY_R:
			get_viewport().set_input_as_handled()
			_on_reroll_pressed()
			return
		_:
			return
	get_viewport().set_input_as_handled()
	_try_select(index)


## Gamepad: ←/→ (D-pad / sol çubuk) kart seç, A al, Y yenile.
func _handle_pad_input(event: InputEvent) -> void:
	var handled: bool = true
	if event.is_action_pressed("ui_left", true):
		_move_pad_highlight(-1)
	elif event.is_action_pressed("ui_right", true):
		_move_pad_highlight(1)
	elif event.is_action_pressed("ui_accept") and not event.is_echo():
		if _hovered_index < 0:
			_move_pad_highlight(0)
		else:
			_try_select(_hovered_index)
	elif event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed \
			and (event as InputEventJoypadButton).button_index == JOY_BUTTON_Y:
		_on_reroll_pressed()
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()


func _move_pad_highlight(step: int) -> void:
	if _card_panels.is_empty():
		return
	var index: int = 1 if _hovered_index < 0 else clampi(_hovered_index + step, 0, _card_panels.size() - 1)
	index = mini(index, _card_panels.size() - 1)
	if _hovered_index >= 0 and _hovered_index != index:
		_on_card_hover(_hovered_index, false)
	_on_card_hover(index, true)
	AudioManager.play_ui_hover()


func _on_card_gui_input(event: InputEvent, index: int) -> void:
	if event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = event as InputEventMouseButton
		if mouse_event.button_index == MOUSE_BUTTON_LEFT and mouse_event.pressed:
			accept_event()
			_try_select(index)


func _on_card_hover(index: int, hovered: bool) -> void:
	if index < 0 or index >= _card_panels.size():
		return
	if hovered:
		_hovered_index = index
	elif _hovered_index == index:
		_hovered_index = -1
	_card_panels[index].add_theme_stylebox_override("panel", _hover_styles[index] if hovered else _normal_styles[index])


func _is_input_locked() -> bool:
	return Time.get_ticks_msec() < _input_unlock_msec


func _try_select(index: int) -> void:
	if _selection_made or _is_input_locked():
		return
	if index < 0 or index >= _cards.size():
		return
	_selection_made = true
	card_selected.emit(_cards[index])


func _on_reroll_pressed() -> void:
	if _selection_made or _is_input_locked() or _remaining_rerolls <= 0:
		return
	reroll_requested.emit()


# ==============================================================================
# ANİMASYON (duraklatılmışken de çalışır)
# ==============================================================================
func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	# Epik ve üstü kartlarda kenarlık parlaması hafifçe nabız atar.
	for i: int in range(_cards.size()):
		if i >= _normal_styles.size():
			break
		var rarity: int = int(_cards[i].get("rarity", 0))
		if rarity < GameConstants.Rarity.EPIC:
			continue
		var pulse: float = 0.5 + 0.5 * sin(_time * (3.0 + float(rarity)) + float(i))
		var style: StyleBoxFlat = _hover_styles[i] if i == _hovered_index else _normal_styles[i]
		var base_color: Color = _cards[i].get("rarity_color", Color.WHITE)
		style.shadow_color = Color(base_color.r, base_color.g, base_color.b, lerpf(0.22, 0.6, pulse))
		style.shadow_size = int(lerpf(8.0, 18.0, pulse)) + (6 if i == _hovered_index else 0)


# ==============================================================================
# İNŞA
# ==============================================================================
func _build() -> void:
	if _built:
		return
	_built = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var background: ColorRect = ColorRect.new()
	background.color = BG_COLOR
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(background)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_content = VBoxContainer.new()
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_theme_constant_override("separation", 14)
	_content.custom_minimum_size = Vector2(CARD_SIZE.x * 3.0 + 48.0, 0.0)
	_content.resized.connect(func() -> void: _content.pivot_offset = _content.size * 0.5)
	center.add_child(_content)

	# Başlık
	var accent: ColorRect = ColorRect.new()
	accent.color = UiKit.COLOR_ACCENT
	accent.custom_minimum_size = Vector2(72.0, 4.0)
	accent.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(accent)

	var title: Label = UiKit.make_label("YETENEK SEÇİMİ", 34, UiKit.COLOR_TEXT, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_content.add_child(title)

	_subtitle_label = UiKit.make_label("", 15, UiKit.COLOR_PLAYER, true)
	_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_content.add_child(_subtitle_label)

	_cards_row = HBoxContainer.new()
	_cards_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_cards_row.add_theme_constant_override("separation", 24)
	_cards_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(_cards_row)

	var footer: HBoxContainer = HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.add_theme_constant_override("separation", 16)
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(footer)

	_reroll_button = UiKit.make_button("Kartları Yenile", _on_reroll_pressed, false, 15, 40.0)
	_reroll_button.custom_minimum_size.x = 300.0
	# Gamepad: kart seçimi overlay'in kendi girdisiyle (←/→, A, Y); buton otomatik odak almaz.
	_reroll_button.set_meta("pad_skip", true)
	_reroll_button.add_theme_stylebox_override("disabled", UiKit.make_style(Color(0.08, 0.09, 0.11, 0.9), 6, UiKit.COLOR_BORDER, 1, 12, 4))
	_reroll_button.add_theme_color_override("font_disabled_color", UiKit.COLOR_TEXT_DIM.darkened(0.2))
	footer.add_child(_reroll_button)

	_hint_label = UiKit.make_label("", 12, UiKit.COLOR_TEXT_DIM)
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_content.add_child(_hint_label)


func _update_reroll_button() -> void:
	var vip_level: int = GameState.vip_level
	if vip_level <= 0:
		_reroll_button.text = "Yenileme (VIP 1+ ile Açılır)"
		_reroll_button.disabled = true
	elif _remaining_rerolls > 0:
		_reroll_button.text = "Kartları Yenile (Kalan: %d)" % _remaining_rerolls
		_reroll_button.disabled = false
	else:
		_reroll_button.text = "Kartları Yenile (Kalan: 0)"
		_reroll_button.disabled = true
	_reroll_button.mouse_default_cursor_shape = Control.CURSOR_ARROW if _reroll_button.disabled else Control.CURSOR_POINTING_HAND


func _rebuild_cards() -> void:
	for child: Node in _cards_row.get_children():
		_cards_row.remove_child(child)
		child.queue_free()
	_card_panels.clear()
	_normal_styles.clear()
	_hover_styles.clear()
	for i: int in range(_cards.size()):
		var panel: PanelContainer = _create_card_panel(_cards[i], i)
		_cards_row.add_child(panel)
		_card_panels.append(panel)


func _create_card_panel(card: Dictionary, index: int) -> PanelContainer:
	var rarity_color: Color = card.get("rarity_color", Color.WHITE)
	var category_color: Color = card.get("category_color", UiKit.COLOR_TEXT_DIM)
	var rarity: int = int(card.get("rarity", 0))

	var normal: StyleBoxFlat = UiKit.make_style(CARD_BG, 12, rarity_color.darkened(0.15), 2, 16, 14)
	normal.shadow_color = Color(rarity_color.r, rarity_color.g, rarity_color.b, 0.25)
	normal.shadow_size = 6 + rarity * 2
	var hover: StyleBoxFlat = UiKit.make_style(CARD_BG_HOVER, 12, rarity_color.lightened(0.25), 3, 16, 14)
	hover.shadow_color = Color(rarity_color.r, rarity_color.g, rarity_color.b, 0.6)
	hover.shadow_size = 18 + rarity * 2
	_normal_styles.append(normal)
	_hover_styles.append(hover)

	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = CARD_SIZE
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	panel.add_theme_stylebox_override("panel", normal)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	panel.add_child(vbox)

	# Üst satır: nadirlik rozeti + kategori etiketi
	var top_row: HBoxContainer = HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	vbox.add_child(top_row)
	var rarity_badge: PanelContainer = PanelContainer.new()
	rarity_badge.add_theme_stylebox_override("panel", UiKit.make_style(rarity_color, 5, UiKit.COLOR_TRANSPARENT, 0, 10, 3))
	var rarity_label: Label = UiKit.make_label(String(card.get("rarity_label", "SIRADAN")), 12, Color(0.05, 0.05, 0.07), true)
	rarity_badge.add_child(rarity_label)
	top_row.add_child(rarity_badge)
	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(spacer)
	var category_label: Label = UiKit.make_label(String(card.get("category_label", "PASİF")), 11, category_color, true)
	category_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_row.add_child(category_label)

	# Kod + isim
	var code_label: Label = UiKit.make_label(String(card.get("short", "")), 40, Color(rarity_color.r, rarity_color.g, rarity_color.b, 0.9), true)
	code_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(code_label)

	var name_label: Label = UiKit.make_label(String(card.get("name", "Kart")), 21, UiKit.COLOR_TEXT, true)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(name_label)

	var line: ColorRect = ColorRect.new()
	line.color = Color(rarity_color.r, rarity_color.g, rarity_color.b, 0.7)
	line.custom_minimum_size = Vector2(0.0, 2.0)
	vbox.add_child(line)

	var description: Label = UiKit.make_label(String(card.get("description", "")), 15, UiKit.COLOR_TEXT.darkened(0.05))
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	description.size_flags_vertical = Control.SIZE_EXPAND_FILL
	description.custom_minimum_size = Vector2(CARD_SIZE.x - 36.0, 0.0)
	vbox.add_child(description)

	# Alt: kısayol rozeti
	var key_badge: PanelContainer = PanelContainer.new()
	key_badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	key_badge.add_theme_stylebox_override("panel", UiKit.make_style(Color(0.03, 0.035, 0.05), 6, rarity_color.darkened(0.2), 1, 14, 4))
	var key_label: Label = UiKit.make_label("[%d]" % (index + 1), 16, UiKit.COLOR_TEXT, true)
	key_badge.add_child(key_label)
	vbox.add_child(key_badge)

	_ignore_mouse_recursive(vbox)
	panel.gui_input.connect(_on_card_gui_input.bind(index))
	panel.mouse_entered.connect(_on_card_hover.bind(index, true))
	panel.mouse_exited.connect(_on_card_hover.bind(index, false))
	return panel


## Kart içindeki tüm alt düğümler fareyi yok sayar; böylece hover/tıklama yalnızca kart panelinde işlenir.
func _ignore_mouse_recursive(node: Node) -> void:
	if node is Control:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child: Node in node.get_children():
		_ignore_mouse_recursive(child)
