class_name GPPreRaceOverlay
extends Control
## F1 AutoRace PC — Gerçek GP yarış öncesi brifingi ve başlangıç lastiği seçimi (Aşama 12).

signal strategy_confirmed(starting_compound: int)

const COLOR_WARN: Color = Color(1.0, 0.82, 0.15)

var _selected: int = GameConstants.TireCompound.MEDIUM
var _cards: Array[PanelContainer] = []
var _wear_mult: float = 1.0
var _content: VBoxContainer
var _info_label: Label
var _driver_label: Label
var _cards_row: HBoxContainer
var _strategies_row: HBoxContainer
var _built: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	visible = false


func setup_briefing(track_data: Dictionary, total_laps: int, player_grid_pos: int, driver_data: Dictionary, vip_pit_bonus: float) -> void:
	_build()
	var stats: Dictionary = GameState.calculate_base_car_stats()
	_wear_mult = float(stats.get("tire_wear_mult", 1.0)) * float(stats.get("driver_tire_wear_mult", 1.0))
	_info_label.text = "%s  •  %s  •  %d TUR  •  22 ARAÇ  •  Başlangıç: P%d" % [String(track_data.get("name", "")), String(track_data.get("country", "")), total_laps, player_grid_pos]
	var driver_text: String = "Pilot: %s" % String(driver_data.get("name", ""))
	var driver_wear: float = float(stats.get("driver_tire_wear_mult", 1.0))
	if driver_wear < 0.999:
		driver_text += "  (%s: lastik aşınması -%%%d)" % [String(driver_data.get("special_name", "")), roundi((1.0 - driver_wear) * 100.0)]
	driver_text += "  •  VIP pit hız bonusu: %s" % ("-%%%d" % roundi(vip_pit_bonus * 100.0) if vip_pit_bonus > 0.0 else "yok")
	_driver_label.text = driver_text
	_rebuild_cards()
	_rebuild_strategies(total_laps)
	visible = true


func _build() -> void:
	if _built:
		return
	_built = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim: ColorRect = ColorRect.new()
	dim.color = Color(0.01, 0.015, 0.03, 0.86)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(1000.0, 0.0)
	panel.add_theme_stylebox_override("panel", UiKit.make_style(UiKit.COLOR_PANEL_SOLID, 12, UiKit.COLOR_ACCENT, 2, 22, 16))
	center.add_child(panel)
	_content = VBoxContainer.new()
	_content.add_theme_constant_override("separation", 10)
	panel.add_child(_content)

	_content.add_child(UiKit.make_label("GERÇEK GP — YARIŞ BRİFİNGİ", 24, UiKit.COLOR_TEXT, true))
	_info_label = UiKit.make_label("", 15, UiKit.COLOR_PLAYER, true)
	_content.add_child(_info_label)
	_driver_label = UiKit.make_label("", 12, UiKit.COLOR_TEXT_DIM)
	_content.add_child(_driver_label)
	_content.add_child(UiKit.make_label("BAŞLANGIÇ LASTİĞİ SEÇ", 13, UiKit.COLOR_TEXT, true))
	_cards_row = HBoxContainer.new()
	_cards_row.add_theme_constant_override("separation", 12)
	_content.add_child(_cards_row)
	_content.add_child(UiKit.make_label("ÖNERİLEN PİT STRATEJİLERİ (tıkla: başlangıç lastiğini seçer)", 12, UiKit.COLOR_TEXT_DIM, true))
	_strategies_row = HBoxContainer.new()
	_strategies_row.add_theme_constant_override("separation", 10)
	_content.add_child(_strategies_row)

	var rule: PanelContainer = PanelContainer.new()
	rule.add_theme_stylebox_override("panel", UiKit.make_style(Color(COLOR_WARN.r, COLOR_WARN.g, COLOR_WARN.b, 0.14), 6, COLOR_WARN, 1, 12, 6))
	rule.add_child(UiKit.make_label("Gerçek F1 Kuralı: Yarış boyunca en az 2 farklı kuru zemin hamuru kullanmalısın (aksi halde +20 sn ceza).  •  Pit: P tuşu veya sol alttaki PİT İSTE.", 12, COLOR_WARN, true))
	_content.add_child(rule)

	var start: Button = UiKit.make_button("GRİDE ÇIK VE YARIŞI BAŞLAT", _confirm, true, 17, 52.0)
	start.custom_minimum_size.x = 420.0
	start.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_content.add_child(start)


func _rebuild_cards() -> void:
	for child: Node in _cards_row.get_children():
		_cards_row.remove_child(child)
		child.queue_free()
	_cards.clear()
	for compound: int in [GameConstants.TireCompound.SOFT, GameConstants.TireCompound.MEDIUM, GameConstants.TireCompound.HARD]:
		var specs: Dictionary = TireStrategyManager.get_compound_specs(compound)
		var color: Color = specs["color"]
		var selected: bool = compound == _selected
		var card: PanelContainer = PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var style: StyleBoxFlat = UiKit.make_style(Color(0.15, 0.17, 0.22) if selected else Color(0.09, 0.10, 0.135), 10, color if selected else color.darkened(0.5), 3 if selected else 1, 14, 10)
		if selected:
			style.shadow_color = Color(color.r, color.g, color.b, 0.4)
			style.shadow_size = 10
		card.add_theme_stylebox_override("panel", style)
		var vbox: VBoxContainer = VBoxContainer.new()
		vbox.add_theme_constant_override("separation", 4)
		card.add_child(vbox)
		var strip: ColorRect = ColorRect.new()
		strip.color = color
		strip.custom_minimum_size = Vector2(0.0, 6.0)
		vbox.add_child(strip)
		vbox.add_child(UiKit.make_label("%s [%s]" % [String(specs["name"]), String(specs["short_code"])], 20, color, true))
		vbox.add_child(UiKit.make_label("Tahmini ömür: ~%d Tur" % TireStrategyManager.estimate_life_laps(compound, _wear_mult), 14, UiKit.COLOR_TEXT, true))
		vbox.add_child(UiKit.make_label("Viraj tutuşu %+.1f%%  •  İvme %+.1f%%  •  Düzlük %+.1f%%" % [
			(float(specs["corner_grip_mult"]) - 1.0) * 100.0, (float(specs["accel_mult"]) - 1.0) * 100.0, (float(specs["top_speed_mult"]) - 1.0) * 100.0], 11, UiKit.COLOR_TEXT_DIM))
		if selected:
			vbox.add_child(UiKit.make_label("✓ SEÇİLİ", 12, color, true))
		for child: Node in vbox.get_children():
			(child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
				_selected = compound
				_rebuild_cards())
		_cards_row.add_child(card)
		_cards.append(card)


func _rebuild_strategies(total_laps: int) -> void:
	for child: Node in _strategies_row.get_children():
		_strategies_row.remove_child(child)
		child.queue_free()
	for strategy: Dictionary in TireStrategyManager.get_recommended_strategies(total_laps):
		var button: Button = Button.new()
		button.text = "%s\n%s" % [String(strategy["name"]), String(strategy["description"])]
		button.focus_mode = Control.FOCUS_NONE
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(0.0, 56.0)
		button.add_theme_font_size_override("font_size", 12)
		button.add_theme_stylebox_override("normal", UiKit.make_style(UiKit.COLOR_PANEL_LIGHT, 6, UiKit.COLOR_BORDER, 1, 10, 4))
		button.add_theme_stylebox_override("hover", UiKit.make_style(UiKit.COLOR_PANEL_LIGHT.lightened(0.1), 6, UiKit.COLOR_ACCENT, 1, 10, 4))
		var start_compound: int = int(strategy["start_compound"])
		button.pressed.connect(func() -> void:
			_selected = start_compound
			_rebuild_cards())
		_strategies_row.add_child(button)


func _confirm() -> void:
	visible = false
	strategy_confirmed.emit(_selected)
