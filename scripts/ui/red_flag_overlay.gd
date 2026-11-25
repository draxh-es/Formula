class_name RedFlagOverlay
extends Control
## F1 AutoRace PC — Kırmızı Bayrak: yarış durduruldu, ücretsiz lastik değişimi, 2x2 grid yeniden start (Aşama 13).

signal restart_confirmed(selected_compound: int)

const COLOR_RED: Color = Color(0.95, 0.12, 0.1)

var _selected: int = GameConstants.TireCompound.MEDIUM
var _current_compound: int = GameConstants.TireCompound.MEDIUM
var _compounds_used: Array[int] = []
var _title_label: Label
var _info_label: Label
var _reason_label: Label
var _cards_row: HBoxContainer
var _built: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	visible = false


## reason: kaza metni; position: oyuncu sırası; lap / total_laps: tur bilgisi.
func open_red_flag(reason: String, position: int, lap: int, total_laps: int, current_compound: int, tire_health: float, compounds_used: Array[int]) -> void:
	_build()
	_current_compound = current_compound
	_compounds_used = compounds_used.duplicate()
	_selected = current_compound
	# Varsayılan: 2 hamur kuralı henüz sağlanmadıysa farklı bir hamur öner.
	if _compounds_used.size() < 2:
		_selected = GameConstants.TireCompound.HARD if current_compound != GameConstants.TireCompound.HARD else GameConstants.TireCompound.MEDIUM
	_reason_label.text = reason
	_info_label.text = "Tur %d / %d  •  Sıran: P%d  •  Mevcut lastik: %s (%%%d)" % [lap, total_laps, position, TireStrategyManager.get_compound_name(current_compound), roundi(tire_health)]
	_rebuild_cards()
	visible = true


func _build() -> void:
	if _built:
		return
	_built = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim: ColorRect = ColorRect.new()
	dim.color = Color(0.12, 0.0, 0.0, 0.78)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(820.0, 0.0)
	panel.add_theme_stylebox_override("panel", UiKit.make_style(UiKit.COLOR_PANEL_SOLID, 12, COLOR_RED, 3, 22, 16))
	center.add_child(panel)
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	var flag_strip: ColorRect = ColorRect.new()
	flag_strip.color = COLOR_RED
	flag_strip.custom_minimum_size = Vector2(0.0, 10.0)
	vbox.add_child(flag_strip)
	_title_label = UiKit.make_label("KIRMIZI BAYRAK — YARIŞ DURDURULDU", 26, COLOR_RED, true)
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_title_label)
	_reason_label = UiKit.make_label("", 14, UiKit.COLOR_TEXT, true)
	_reason_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_reason_label)
	_info_label = UiKit.make_label("", 13, UiKit.COLOR_TEXT_DIM, true)
	_info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_info_label)
	vbox.add_child(UiKit.make_label("Tüm araçlar pit yoluna çağrıldı. Ücretsiz lastik değişimi hakkın var (pit sayılmaz, 2 hamur kuralına sayılır).", 12, UiKit.COLOR_TEXT_DIM))
	vbox.add_child(UiKit.make_label("YENİDEN START LASTİĞİ", 13, UiKit.COLOR_TEXT, true))
	_cards_row = HBoxContainer.new()
	_cards_row.add_theme_constant_override("separation", 10)
	vbox.add_child(_cards_row)
	vbox.add_child(UiKit.make_label("Yeniden start: araçlar mevcut sıralamaya göre 2x2 grid'e dizilir; turlar, kartlar ve pit sayıları korunur.", 12, Color(1.0, 0.82, 0.15)))
	var button: Button = UiKit.make_button("GRİDE DİZİL VE YENİDEN START YAP", _confirm, true, 17, 52.0)
	button.custom_minimum_size.x = 440.0
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vbox.add_child(button)


func _rebuild_cards() -> void:
	for child: Node in _cards_row.get_children():
		_cards_row.remove_child(child)
		child.queue_free()
	for compound: int in [GameConstants.TireCompound.SOFT, GameConstants.TireCompound.MEDIUM, GameConstants.TireCompound.HARD]:
		var color: Color = TireStrategyManager.get_compound_color(compound)
		var selected: bool = compound == _selected
		var text: String = "[%s] %s" % [TireStrategyManager.get_compound_short(compound), TireStrategyManager.get_compound_name(compound)]
		if compound == _current_compound:
			text += "\n(mevcut, yeni set)"
		elif not _compounds_used.has(compound) and _compounds_used.size() < 2:
			text += "\n2. Hamur ✓"
		else:
			text += "\n "
		var button: Button = Button.new()
		button.text = text
		button.focus_mode = Control.FOCUS_NONE
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(0.0, 64.0)
		button.add_theme_font_size_override("font_size", 15)
		button.add_theme_color_override("font_color", Color.WHITE if selected else color)
		button.add_theme_stylebox_override("normal", UiKit.make_style(Color(color.r, color.g, color.b, 0.35) if selected else UiKit.COLOR_PANEL_LIGHT, 8, color if selected else color.darkened(0.45), 3 if selected else 1, 10, 6))
		button.add_theme_stylebox_override("hover", UiKit.make_style(Color(color.r, color.g, color.b, 0.22), 8, color, 2, 10, 6))
		button.pressed.connect(func() -> void:
			_selected = compound
			_rebuild_cards())
		_cards_row.add_child(button)


func _confirm() -> void:
	visible = false
	restart_confirmed.emit(_selected)
