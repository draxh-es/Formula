class_name DriversPanel
extends Control
## F1 AutoRace PC — Pilotlar sekmesi: F1 kadro arayüzü (Aşama 7).
##
## Düzen:
##   • Üst şerit: nadirlik filtreleri + "Açık: X / N", takım renkleri CheckButton'ı (test araçları F12 panelinde)
##   • Sol ana alan (kaydırılabilir ızgara): tüm pilot kartları (nadirlik kenarlığı + rozeti, takım şeridi,
##     ad + kısa kod, takım, PR, Ustalık Sv. X/5, AKTİF / KİLİTLİ rozetleri, Max'te "★ #1 EN İYİ PİLOT")
##   • Sağ detay paneli: büyük başlık, takım renk önizlemesi, nadirlik, PR, ustalık, genel stat katkısı,
##     özel yetenek kutusu (Max'te altın), aktif pilota göre Toplam PR / düzlük hızı önizlemesi, aksiyon butonu
## Kilitli pilotlar da seçilip incelenebilir. Panel kendi kendini yeniler.

const FILTER_ALL: int = -1
const GRID_COLUMNS: int = 3
const GRID_HEIGHT: float = 470.0
const DETAIL_WIDTH: float = 340.0
const COLOR_GOLD: Color = Color(1.0, 0.80, 0.18)
const COLOR_ACTIVE: Color = Color(0.25, 0.92, 0.5)
const COLOR_UP: Color = Color(0.25, 0.92, 0.5)
const COLOR_DOWN: Color = Color(1.0, 0.32, 0.28)

var _root: VBoxContainer
var _selected_id: String = ""
var _filter: int = FILTER_ALL
var _refresh_queued: bool = false

var _filter_buttons: Dictionary = {}
var _count_label: Label
var _livery_check: CheckButton
var _grid: GridContainer
var _detail_box: VBoxContainer
var _action_button: Button


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS
	_selected_id = GameState.active_driver_id
	_build_ui()
	EventBus.drivers_updated.connect(_queue_refresh)
	EventBus.driver_selected.connect(_on_driver_selected)
	EventBus.garage_updated.connect(_queue_refresh)
	_refresh_all()


func _get_minimum_size() -> Vector2:
	if _root == null:
		return Vector2.ZERO
	return _root.get_combined_minimum_size()


# ==============================================================================
# YENİLEME
# ==============================================================================
func _queue_refresh() -> void:
	if _refresh_queued:
		return
	_refresh_queued = true
	_refresh_all.call_deferred()


func _on_driver_selected(_driver_id: String) -> void:
	_queue_refresh()


func _refresh_all() -> void:
	_refresh_queued = false
	if not is_inside_tree():
		return
	if not DriverDatabase.has_driver(_selected_id):
		_selected_id = GameState.active_driver_id
	_refresh_top_strip()
	_rebuild_grid()
	_rebuild_detail()


# ==============================================================================
# İNŞA
# ==============================================================================
func _build_ui() -> void:
	_root = VBoxContainer.new()
	_root.add_theme_constant_override("separation", 12)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.minimum_size_changed.connect(update_minimum_size)
	add_child(_root)

	# ---------------- Üst şerit ----------------
	var strip: PanelContainer = _make_panel()
	var strip_vbox: VBoxContainer = VBoxContainer.new()
	strip_vbox.add_theme_constant_override("separation", 8)
	strip.add_child(strip_vbox)
	_root.add_child(strip)

	var filters: HBoxContainer = HBoxContainer.new()
	filters.add_theme_constant_override("separation", 6)
	strip_vbox.add_child(filters)
	var filter_ids: Array[int] = [FILTER_ALL]
	for rarity: int in range(GameConstants.Rarity.LEGENDARY, GameConstants.Rarity.COMMON - 1, -1):
		filter_ids.append(rarity)
	for filter_id: int in filter_ids:
		var button: Button = UiKit.make_button("", _on_filter_pressed.bind(filter_id), false, 12, 30.0)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		filters.add_child(button)
		_filter_buttons[filter_id] = button
	_count_label = UiKit.make_label("", 13, UiKit.COLOR_TEXT, true)
	_count_label.custom_minimum_size = Vector2(96.0, 0.0)
	_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_count_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	filters.add_child(_count_label)

	var options: HBoxContainer = HBoxContainer.new()
	options.add_theme_constant_override("separation", 8)
	strip_vbox.add_child(options)
	_livery_check = CheckButton.new()
	_livery_check.text = "Pilotun Takım Renklerini Aracımda Kullan"
	_livery_check.focus_mode = Control.FOCUS_NONE
	_livery_check.add_theme_font_size_override("font_size", 13)
	_livery_check.add_theme_color_override("font_color", UiKit.COLOR_TEXT)
	_livery_check.add_theme_color_override("font_hover_color", Color.WHITE)
	_livery_check.add_theme_color_override("font_pressed_color", UiKit.COLOR_TEXT)
	_livery_check.button_pressed = GameState.use_driver_livery
	_livery_check.toggled.connect(func(pressed: bool) -> void: GameState.set_use_driver_livery(pressed))
	options.add_child(_livery_check)
	var options_spacer: Control = Control.new()
	options_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	options.add_child(options_spacer)


	# ---------------- Ana alan: sol ızgara + sağ detay ----------------
	var body: HBoxContainer = HBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	_root.add_child(body)

	var grid_panel: PanelContainer = _make_panel()
	grid_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0.0, GRID_HEIGHT)
	grid_panel.add_child(scroll)
	_grid = GridContainer.new()
	_grid.columns = GRID_COLUMNS
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(_grid)
	body.add_child(grid_panel)

	var detail_panel: PanelContainer = _make_panel()
	detail_panel.custom_minimum_size = Vector2(DETAIL_WIDTH, 0.0)
	var detail_vbox: VBoxContainer = VBoxContainer.new()
	detail_vbox.add_theme_constant_override("separation", 10)
	detail_panel.add_child(detail_vbox)
	_detail_box = VBoxContainer.new()
	_detail_box.add_theme_constant_override("separation", 6)
	_detail_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_vbox.add_child(_detail_box)
	_action_button = UiKit.make_button("PİLOTU SEÇ (AKTİF ET)", _on_action_pressed, true, 14, 44.0)
	_action_button.add_theme_stylebox_override("disabled", UiKit.make_style(Color(0.09, 0.10, 0.12), 6, UiKit.COLOR_BORDER, 1, 10, 4))
	_action_button.add_theme_color_override("font_disabled_color", UiKit.COLOR_TEXT_DIM)
	_action_button.clip_text = true
	detail_vbox.add_child(_action_button)
	body.add_child(detail_panel)


# ==============================================================================
# ÜST ŞERİT
# ==============================================================================
func _refresh_top_strip() -> void:
	var total: int = DriverDatabase.get_driver_count()
	var unlocked_total: int = 0
	for driver: Dictionary in DriverDatabase.DRIVERS:
		if GameState.is_driver_unlocked(String(driver["id"])):
			unlocked_total += 1
	_count_label.text = "Açık: %d / %d" % [unlocked_total, total]

	for filter_id: Variant in _filter_buttons.keys():
		var id: int = int(filter_id)
		var button: Button = _filter_buttons[filter_id]
		if id == FILTER_ALL:
			button.text = "Tümü (%d)" % total
		else:
			var count: int = DriverDatabase.get_drivers_by_rarity(id).size()
			button.text = "%s (%d)" % [GameConstants.get_rarity_name(id), count]
		_apply_filter_style(button, id == _filter, Color.WHITE if id == FILTER_ALL else GameConstants.get_rarity_color(id))

	if _livery_check.button_pressed != GameState.use_driver_livery:
		_livery_check.set_pressed_no_signal(GameState.use_driver_livery)


# ==============================================================================
# SOL IZGARA
# ==============================================================================
func _rebuild_grid() -> void:
	_clear_children(_grid)
	for driver: Dictionary in DriverDatabase.get_all_drivers():
		if _filter != FILTER_ALL and int(driver["rarity"]) != _filter:
			continue
		_grid.add_child(_create_driver_card(driver))


func _create_driver_card(driver: Dictionary) -> Control:
	var driver_id: String = String(driver["id"])
	var rarity: int = int(driver["rarity"])
	var rarity_color: Color = GameConstants.get_rarity_color(rarity)
	var unlocked: bool = GameState.is_driver_unlocked(driver_id)
	var active: bool = driver_id == GameState.active_driver_id
	var selected: bool = driver_id == _selected_id
	var is_best: bool = driver_id == DriverDatabase.BEST_DRIVER_ID
	var mastery: int = GameState.get_driver_mastery(driver_id)

	var card: PanelContainer = PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(0.0, 112.0)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var bg: Color = Color(0.15, 0.17, 0.22) if selected else Color(0.10, 0.115, 0.155)
	var style: StyleBoxFlat = UiKit.make_style(bg, 8, rarity_color if (unlocked or selected) else rarity_color.darkened(0.5), 3 if selected else 2, 10, 7)
	if is_best:
		style.border_color = COLOR_GOLD
		style.shadow_color = Color(COLOR_GOLD.r, COLOR_GOLD.g, COLOR_GOLD.b, 0.5)
		style.shadow_size = 10
	elif selected or (unlocked and rarity >= GameConstants.Rarity.EPIC):
		style.shadow_color = Color(rarity_color.r, rarity_color.g, rarity_color.b, 0.4 if selected else 0.22)
		style.shadow_size = 8 if selected else 5
	card.add_theme_stylebox_override("panel", style)
	if not unlocked:
		card.modulate = Color(0.78, 0.78, 0.80, 0.82)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 2)
	card.add_child(vbox)

	# Üst: nadirlik rozeti + durum rozeti
	var top: HBoxContainer = HBoxContainer.new()
	top.add_theme_constant_override("separation", 4)
	top.add_child(_make_chip(SkillCardDatabase.get_rarity_label(rarity), rarity_color, Color(0.05, 0.05, 0.07), 9))
	var top_spacer: Control = Control.new()
	top_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(top_spacer)
	if active:
		top.add_child(_make_chip("AKTİF", COLOR_ACTIVE, Color(0.03, 0.08, 0.04), 9))
	elif not unlocked:
		top.add_child(_make_chip("KİLİTLİ", Color(0.22, 0.24, 0.29), UiKit.COLOR_TEXT_DIM, 9))
	vbox.add_child(top)

	if is_best:
		vbox.add_child(_make_chip("★ #1 EN İYİ PİLOT", COLOR_GOLD, Color(0.08, 0.06, 0.0), 10))

	# Takım şeridi + ad + kısa kod
	var name_row: HBoxContainer = HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 6)
	var strip_box: VBoxContainer = VBoxContainer.new()
	strip_box.add_theme_constant_override("separation", 0)
	strip_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var primary_strip: ColorRect = ColorRect.new()
	primary_strip.color = driver["primary_color"]
	primary_strip.custom_minimum_size = Vector2(5.0, 12.0)
	strip_box.add_child(primary_strip)
	var secondary_strip: ColorRect = ColorRect.new()
	secondary_strip.color = driver["secondary_color"]
	secondary_strip.custom_minimum_size = Vector2(5.0, 6.0)
	strip_box.add_child(secondary_strip)
	name_row.add_child(strip_box)
	var name_label: Label = UiKit.make_label(String(driver["name"]), 14, UiKit.COLOR_TEXT, true)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.clip_text = true
	name_row.add_child(name_label)
	name_row.add_child(UiKit.make_label(String(driver["short_name"]), 12, UiKit.COLOR_TEXT_DIM, true))
	vbox.add_child(name_row)

	var team_label: Label = UiKit.make_label(String(driver["team_name"]), 11, UiKit.COLOR_TEXT_DIM)
	team_label.clip_text = true
	vbox.add_child(team_label)

	var bottom: HBoxContainer = HBoxContainer.new()
	var pr_label: Label = UiKit.make_label("PR %d" % DriverDatabase.get_driver_pr(driver_id, mastery), 13, COLOR_GOLD if is_best else UiKit.COLOR_PLAYER, true)
	pr_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(pr_label)
	bottom.add_child(UiKit.make_label("Ustalık Sv. %d/%d" % [mastery if unlocked else 0, DriverDatabase.MASTERY_MAX], 11, UiKit.COLOR_TEXT if unlocked else UiKit.COLOR_TEXT_DIM, true))
	vbox.add_child(bottom)

	_ignore_mouse_recursive(vbox)
	card.gui_input.connect(_on_card_gui_input.bind(driver_id))
	# Gamepad: A ile seç; seçili pilotta tekrar A → aktif pilot yap (fareyle çift tıklama gibi).
	card.set_meta("pad_key", "driver:" + driver_id)
	PadInput.make_clickable(card, func() -> void:
		if _selected_id == driver_id and GameState.is_driver_unlocked(driver_id):
			GameState.select_driver(driver_id)
		_selected_id = driver_id
		_refresh_all())
	return card


# ==============================================================================
# SAĞ DETAY PANELİ
# ==============================================================================
func _rebuild_detail() -> void:
	_clear_children(_detail_box)
	var driver: Dictionary = DriverDatabase.get_driver_by_id(_selected_id)
	if driver.is_empty():
		return
	var driver_id: String = _selected_id
	var rarity: int = int(driver["rarity"])
	var rarity_color: Color = GameConstants.get_rarity_color(rarity)
	var unlocked: bool = GameState.is_driver_unlocked(driver_id)
	var active: bool = driver_id == GameState.active_driver_id
	var is_best: bool = driver_id == DriverDatabase.BEST_DRIVER_ID
	var mastery: int = GameState.get_driver_mastery(driver_id)
	var accent: Color = COLOR_GOLD if is_best else rarity_color

	# Takım renk önizleme şeridi
	var livery: HBoxContainer = HBoxContainer.new()
	livery.add_theme_constant_override("separation", 0)
	for color_key: String in ["primary_color", "secondary_color", "helmet_color"]:
		var block: ColorRect = ColorRect.new()
		block.color = driver[color_key]
		block.custom_minimum_size = Vector2(0.0, 8.0)
		block.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		block.size_flags_stretch_ratio = 3.0 if color_key == "primary_color" else 1.0
		livery.add_child(block)
	_detail_box.add_child(livery)

	var chips: HBoxContainer = HBoxContainer.new()
	chips.add_theme_constant_override("separation", 6)
	chips.add_child(_make_chip(SkillCardDatabase.get_rarity_label(rarity), rarity_color, Color(0.05, 0.05, 0.07), 11))
	if is_best:
		chips.add_child(_make_chip("★ #1 EN İYİ PİLOT", COLOR_GOLD, Color(0.08, 0.06, 0.0), 11))
	var chip_spacer: Control = Control.new()
	chip_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chips.add_child(chip_spacer)
	if active:
		chips.add_child(_make_chip("AKTİF", COLOR_ACTIVE, Color(0.03, 0.08, 0.04), 11))
	elif not unlocked:
		chips.add_child(_make_chip("KİLİTLİ", Color(0.22, 0.24, 0.29), UiKit.COLOR_TEXT_DIM, 11))
	_detail_box.add_child(chips)

	var name_label: Label = UiKit.make_label(String(driver["name"]), 24, UiKit.COLOR_TEXT, true)
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_box.add_child(name_label)
	_detail_box.add_child(UiKit.make_label("%s  •  %s  •  #%d sıra" % [String(driver["short_name"]), String(driver["team_name"]), DriverDatabase.get_rank(driver_id)], 12, UiKit.COLOR_TEXT_DIM))

	var stats_row: HBoxContainer = HBoxContainer.new()
	stats_row.add_theme_constant_override("separation", 8)
	stats_row.add_child(_make_value_tile("PR PUANI", "%d" % DriverDatabase.get_driver_pr(driver_id, mastery), accent))
	stats_row.add_child(_make_value_tile("USTALIK", "Sv. %d/%d" % [mastery if unlocked else 0, DriverDatabase.MASTERY_MAX], UiKit.COLOR_TEXT))
	_detail_box.add_child(stats_row)

	# Genel araç stat katkısı
	_detail_box.add_child(UiKit.make_label("GENEL ARAÇ STAT KATKISI", 10, UiKit.COLOR_TEXT_DIM, true))
	_detail_box.add_child(UiKit.make_label(DriverDatabase.get_all_stat_text(driver_id, mastery), 16, accent, true))
	var stat_list: Label = UiKit.make_label("Maks. hız, ivmelenme, viraj tutuşu, frenleme, direksiyon çevikliği, ERS", 10, UiKit.COLOR_TEXT_DIM)
	stat_list.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_box.add_child(stat_list)

	# Özel yetenek kutusu
	var ability_box: PanelContainer = PanelContainer.new()
	var ability_style: StyleBoxFlat = UiKit.make_style(Color(accent.r, accent.g, accent.b, 0.12 if is_best else 0.07), 8, accent, 2 if is_best else 1, 10, 8)
	if is_best:
		ability_style.shadow_color = Color(COLOR_GOLD.r, COLOR_GOLD.g, COLOR_GOLD.b, 0.35)
		ability_style.shadow_size = 8
	ability_box.add_theme_stylebox_override("panel", ability_style)
	var ability_vbox: VBoxContainer = VBoxContainer.new()
	ability_vbox.add_theme_constant_override("separation", 3)
	ability_box.add_child(ability_vbox)
	ability_vbox.add_child(UiKit.make_label("ÖZEL YETENEK", 10, UiKit.COLOR_TEXT_DIM, true))
	ability_vbox.add_child(UiKit.make_label(String(driver["special_name"]), 16, accent, true))
	var description: Label = UiKit.make_label(String(driver["special_desc"]), 12, UiKit.COLOR_TEXT)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ability_vbox.add_child(description)
	for line: String in DriverDatabase.get_special_lines(driver_id, mastery):
		var line_label: Label = UiKit.make_label("▸ " + line, 11, accent.lightened(0.2))
		line_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ability_vbox.add_child(line_label)
	_detail_box.add_child(ability_box)

	# Aktif pilotla karşılaştırma önizlemesi
	var current: Dictionary = GameState.calculate_base_car_stats()
	var preview: Dictionary = GameState.calculate_stats_for_parts(GameState.equipped_parts, -1, driver_id)
	var pr_diff: int = int(preview["total_pr"]) - int(current["total_pr"])
	var kmh_diff: float = float(preview["est_top_speed_kmh"]) - float(current["est_top_speed_kmh"])
	_detail_box.add_child(UiKit.make_label("BU PİLOTLA ARAÇ ÖNİZLEMESİ", 10, UiKit.COLOR_TEXT_DIM, true))
	var preview_row: HBoxContainer = HBoxContainer.new()
	preview_row.add_theme_constant_override("separation", 8)
	preview_row.add_child(_make_value_tile("TOPLAM PR", "%d" % int(preview["total_pr"]), UiKit.COLOR_PLAYER, _delta_text(float(pr_diff), "%+d", true), _delta_color(float(pr_diff))))
	preview_row.add_child(_make_value_tile("TAHMİNİ DÜZLÜK", "~%d km/s" % roundi(float(preview["est_top_speed_kmh"])), UiKit.COLOR_TEXT, _delta_text(kmh_diff, "%+.1f km/s", false), _delta_color(kmh_diff)))
	_detail_box.add_child(preview_row)
	if active:
		_detail_box.add_child(UiKit.make_label("Şu anki aktif pilot.", 10, UiKit.COLOR_TEXT_DIM))
	else:
		_detail_box.add_child(UiKit.make_label("Fark: aktif pilot %s'a göre." % String(GameState.get_active_driver_data().get("name", "")), 10, UiKit.COLOR_TEXT_DIM))

	# Aksiyon butonu
	if active:
		_action_button.text = "ŞU AN AKTİF PİLOT"
		_action_button.disabled = true
	elif unlocked:
		_action_button.text = "PİLOTU SEÇ (AKTİF ET)"
		_action_button.disabled = false
	else:
		_action_button.text = "KİLİTLİ — Pilot Sandıklarından Kazanılır"
		_action_button.disabled = true


# ==============================================================================
# ETKİLEŞİM
# ==============================================================================
func _on_card_gui_input(event: InputEvent, driver_id: String) -> void:
	if event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = event as InputEventMouseButton
		if mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			_selected_id = driver_id
			if mouse_event.double_click and GameState.is_driver_unlocked(driver_id):
				GameState.select_driver(driver_id)
			_refresh_all()


func _on_filter_pressed(filter_id: int) -> void:
	_filter = filter_id
	_refresh_top_strip()
	_rebuild_grid()


func _on_action_pressed() -> void:
	GameState.select_driver(_selected_id)


# ==============================================================================
# YARDIMCILAR
# ==============================================================================
func _make_panel() -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.make_style(Color(0.08, 0.09, 0.12), 10, UiKit.COLOR_BORDER, 1, 12, 10))
	return panel


func _make_chip(text: String, bg: Color, fg: Color, font_size: int) -> PanelContainer:
	var chip: PanelContainer = PanelContainer.new()
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	chip.add_theme_stylebox_override("panel", UiKit.make_style(bg, 4, UiKit.COLOR_TRANSPARENT, 0, 6, 1))
	chip.add_child(UiKit.make_label(text, font_size, fg, true))
	return chip


func _make_value_tile(caption: String, value: String, color: Color, delta: String = "", delta_color: Color = UiKit.COLOR_TEXT_DIM) -> Control:
	var tile: PanelContainer = PanelContainer.new()
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.add_theme_stylebox_override("panel", UiKit.make_style(UiKit.COLOR_PANEL_LIGHT, 6, UiKit.COLOR_BORDER, 1, 8, 5))
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	box.add_child(UiKit.make_label(caption, 9, UiKit.COLOR_TEXT_DIM, true))
	box.add_child(UiKit.make_label(value, 17, color, true))
	if not delta.is_empty():
		box.add_child(UiKit.make_label(delta, 11, delta_color, true))
	tile.add_child(box)
	return tile


func _delta_text(value: float, format_text: String, as_int: bool) -> String:
	if absf(value) < 0.05:
		return "±0"
	return format_text % (roundi(value) if as_int else value)


func _delta_color(value: float) -> Color:
	if absf(value) < 0.05:
		return UiKit.COLOR_TEXT_DIM
	return COLOR_UP if value > 0.0 else COLOR_DOWN


func _apply_filter_style(button: Button, active: bool, accent: Color) -> void:
	var base: Color = Color(accent.r, accent.g, accent.b, 0.85) if active else UiKit.COLOR_PANEL_LIGHT
	if active and accent == Color.WHITE:
		base = UiKit.COLOR_ACCENT
	button.add_theme_stylebox_override("normal", UiKit.make_style(base, 6, accent.darkened(0.3), 0 if active else 1, 8, 3))
	button.add_theme_stylebox_override("hover", UiKit.make_style(base.lightened(0.1), 6, accent, 1, 8, 3))
	var text_color: Color = Color(0.05, 0.05, 0.07) if active and accent != Color.WHITE else (Color.WHITE if active else accent.lerp(UiKit.COLOR_TEXT_DIM, 0.35))
	button.add_theme_color_override("font_color", text_color)
	button.add_theme_color_override("font_hover_color", Color.WHITE)


func _clear_children(node: Node) -> void:
	for child: Node in node.get_children():
		node.remove_child(child)
		child.queue_free()


func _ignore_mouse_recursive(node: Node) -> void:
	if node is Control:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child: Node in node.get_children():
		_ignore_mouse_recursive(child)
