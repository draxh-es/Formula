class_name GaragePanel
extends Control
## F1 AutoRace PC — Garaj ve Birleştirme (Merge) arayüzü (Aşama 6).
##
## Ana Menü'nün "Garaj" sekmesine yerleşir. Tüm düğümler kodla oluşturulur.
##   • Sol: takılı 6 parça (nadirlik kenarlığı, Sv. rozeti, PR, "↑ BİRLEŞTİR" rozeti)
##   • Sağ: Araç Gücü (PR), tahmini düzlük hızı, 6 F1 stat barı, seçili parça detayı + canlı karşılaştırma
##   • Alt: envanter (filtre, sıralama, oto-birleştirme, kart ızgarası). Test araçları F12 Geliştirici Panelinde.
##   • Modal: birleştirme onayı (aday seçimi, sonuç önizlemesi, maliyet)
## Garaj kendi kendini yeniler (EventBus.garage_updated / currencies_changed); ana menü onu yeniden kurmaz.

enum SortMode { LEVEL, RARITY }

const FILTER_ALL: int = -1
const INVENTORY_COLUMNS: int = 4
const INVENTORY_HEIGHT: float = 290.0
const SLOT_COLUMN_WIDTH: float = 330.0
const COLOR_MERGE: Color = Color(0.25, 1.0, 0.55)
const COLOR_GOLD: Color = Color(1.0, 0.80, 0.20)
const COLOR_UP: Color = Color(0.25, 0.92, 0.5)
const COLOR_DOWN: Color = Color(1.0, 0.32, 0.28)
const MAX_TOTAL_PR: int = 1080

var _root: VBoxContainer
var _selected_uid: String = ""
## Oyun arayüzü: üstte 3D araç vitrini; seçili parça araç üzerinde parlar ve kamera o bölgeye döner.
var _showcase: CarShowcase
var _showcase_caption: Label
var _filter: int = FILTER_ALL
var _sort_mode: int = SortMode.LEVEL
var _refresh_queued: bool = false

# Sol sütun
var _slots_box: VBoxContainer
# Performans özeti
var _pr_label: Label
var _pr_delta_label: Label
var _kmh_label: Label
var _kmh_delta_label: Label
var _score_rows: Dictionary = {}
var _vip_note_label: Label
# Seçili parça
var _detail_box: VBoxContainer
var _equip_button: Button
var _merge_button: Button
var _sell_button: Button
# Envanter
var _inventory_title: Label
var _filter_buttons: Dictionary = {}
var _sort_button: Button
var _inventory_grid: GridContainer
var _inventory_empty_label: Label
# Modal
var _modal_layer: CanvasLayer
var _modal_root: Control
var _modal_content: VBoxContainer
var _modal_target_uid: String = ""
var _modal_donor_uid: String = ""


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS
	_build_ui()
	_build_modal()
	EventBus.garage_updated.connect(_queue_refresh)
	EventBus.currencies_changed.connect(_on_currencies_changed)
	EventBus.vip_changed.connect(_on_vip_changed)
	_refresh_all()


func _get_minimum_size() -> Vector2:
	if _root == null:
		return Vector2.ZERO
	return _root.get_combined_minimum_size()


func _unhandled_input(event: InputEvent) -> void:
	if _modal_root != null and _modal_root.visible:
		if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause_race"):
			get_viewport().set_input_as_handled()
			_close_merge_modal()


# ==============================================================================
# YENİLEME
# ==============================================================================
func _queue_refresh() -> void:
	if _refresh_queued:
		return
	_refresh_queued = true
	_refresh_all.call_deferred()


func _on_currencies_changed(_coins: int, _diamonds: int) -> void:
	_queue_refresh()


func _on_vip_changed(_vip_level: int) -> void:
	_queue_refresh()


func _refresh_all() -> void:
	_refresh_queued = false
	if not is_inside_tree():
		return
	if not _selected_uid.is_empty() and GameState.find_part_by_uid(_selected_uid).is_empty():
		_selected_uid = ""
	_rebuild_slots()
	_refresh_summary()
	_rebuild_detail()
	_rebuild_inventory()
	_refresh_showcase()
	if _modal_root != null and _modal_root.visible:
		_rebuild_modal()


# ==============================================================================
# İNŞA
# ==============================================================================
func _build_ui() -> void:
	_root = VBoxContainer.new()
	_root.add_theme_constant_override("separation", 14)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.minimum_size_changed.connect(update_minimum_size)
	add_child(_root)

	_root.add_child(_build_showcase())

	var top: HBoxContainer = HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	_root.add_child(top)
	top.add_child(_build_slots_column())
	top.add_child(_build_performance_column())
	_root.add_child(_build_inventory_section())


## Oyun arayüzü: üstte 3D araç vitrini (seçili parça parlar, kamera o bölgeye döner).
func _build_showcase() -> Control:
	var frame: PanelContainer = PanelContainer.new()
	var style: StyleBoxFlat = UiKit.make_style(Color(0.05, 0.055, 0.07, 0.85), 6, UiKit.COLOR_BORDER, 1, 2, 2)
	frame.add_theme_stylebox_override("panel", style)
	var holder: Control = Control.new()
	holder.custom_minimum_size = Vector2(0, 250)
	frame.add_child(holder)
	_showcase = CarShowcase.new()
	_showcase.zoom = 0.62
	_showcase.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.add_child(_showcase)
	var caption_box: VBoxContainer = VBoxContainer.new()
	caption_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption_box.position = Vector2(16, 12)
	caption_box.add_theme_constant_override("separation", -2)
	caption_box.add_child(UiKit.make_label("ARACIN", 12, UiKit.COLOR_TEXT_DIM, true))
	_showcase_caption = UiKit.make_label("Bir parça seç: araç üzerinde gösterilir", 20, UiKit.COLOR_TEXT, true)
	caption_box.add_child(_showcase_caption)
	holder.add_child(caption_box)
	return frame


func _refresh_showcase() -> void:
	if _showcase == null:
		return
	var part: Dictionary = GameState.find_part_by_uid(_selected_uid)
	if part.is_empty():
		_showcase.highlight_part(-1)
		_showcase_caption.text = "Bir parça seç: araç üzerinde gösterilir"
		_showcase_caption.add_theme_color_override("font_color", UiKit.COLOR_TEXT)
		return
	var part_type: int = int(part.get("part_type", part.get("type", -1)))
	_showcase.highlight_part(part_type)
	var rarity: int = int(part.get("rarity", 0))
	_showcase_caption.text = "%s  •  Sv. %d  •  %s" % [_upper_tr(GameConstants.get_part_name(part_type)), int(part.get("level", 1)), GameConstants.get_rarity_name(rarity)]
	_showcase_caption.add_theme_color_override("font_color", GameConstants.get_rarity_color(rarity))


func _build_slots_column() -> Control:
	var panel: PanelContainer = _make_panel(Color(0.08, 0.09, 0.12), UiKit.COLOR_BORDER)
	panel.custom_minimum_size = Vector2(SLOT_COLUMN_WIDTH, 0.0)
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	panel.add_child(vbox)
	vbox.add_child(_make_section_label("TAKILI PARÇALAR", "Seçmek için tıkla"))
	_slots_box = VBoxContainer.new()
	_slots_box.add_theme_constant_override("separation", 6)
	vbox.add_child(_slots_box)
	return panel


func _build_performance_column() -> Control:
	var panel: PanelContainer = _make_panel(Color(0.08, 0.09, 0.12), UiKit.COLOR_BORDER)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	panel.add_child(vbox)

	# Büyük PR + tahmini düzlük hızı
	var summary: HBoxContainer = HBoxContainer.new()
	summary.add_theme_constant_override("separation", 18)
	vbox.add_child(summary)

	var pr_box: VBoxContainer = VBoxContainer.new()
	pr_box.add_theme_constant_override("separation", -2)
	pr_box.add_child(UiKit.make_label("ARAÇ GÜCÜ (PR)", 11, UiKit.COLOR_TEXT_DIM, true))
	var pr_row: HBoxContainer = HBoxContainer.new()
	pr_row.add_theme_constant_override("separation", 8)
	_pr_label = UiKit.make_label("120", 38, UiKit.COLOR_PLAYER, true)
	pr_row.add_child(_pr_label)
	var pr_max: Label = UiKit.make_label("/ %d" % MAX_TOTAL_PR, 15, UiKit.COLOR_TEXT_DIM, true)
	pr_max.size_flags_vertical = Control.SIZE_SHRINK_END
	pr_row.add_child(pr_max)
	_pr_delta_label = UiKit.make_label("", 16, COLOR_UP, true)
	_pr_delta_label.size_flags_vertical = Control.SIZE_SHRINK_END
	pr_row.add_child(_pr_delta_label)
	pr_box.add_child(pr_row)
	summary.add_child(pr_box)

	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	summary.add_child(spacer)

	var speed_box: VBoxContainer = VBoxContainer.new()
	speed_box.add_theme_constant_override("separation", -2)
	var speed_caption: Label = UiKit.make_label("TAHMİNİ DÜZLÜK HIZI", 11, UiKit.COLOR_TEXT_DIM, true)
	speed_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	speed_box.add_child(speed_caption)
	var speed_row: HBoxContainer = HBoxContainer.new()
	speed_row.alignment = BoxContainer.ALIGNMENT_END
	speed_row.add_theme_constant_override("separation", 8)
	_kmh_delta_label = UiKit.make_label("", 15, COLOR_UP, true)
	_kmh_delta_label.size_flags_vertical = Control.SIZE_SHRINK_END
	speed_row.add_child(_kmh_delta_label)
	_kmh_label = UiKit.make_label("~306 km/s", 28, UiKit.COLOR_TEXT, true)
	speed_row.add_child(_kmh_label)
	speed_box.add_child(speed_row)
	summary.add_child(speed_box)

	# 6 stat barı
	for score_key: String in PartManager.SCORE_ORDER:
		vbox.add_child(_create_score_row(score_key))
	_vip_note_label = UiKit.make_label("", 11, UiKit.COLOR_TEXT_DIM)
	vbox.add_child(_vip_note_label)

	var line: ColorRect = ColorRect.new()
	line.color = UiKit.COLOR_BORDER
	line.custom_minimum_size = Vector2(0.0, 1.0)
	vbox.add_child(line)

	# Seçili parça detayı + aksiyonlar
	_detail_box = VBoxContainer.new()
	_detail_box.add_theme_constant_override("separation", 4)
	_detail_box.custom_minimum_size = Vector2(0.0, 84.0)
	vbox.add_child(_detail_box)

	var actions: HBoxContainer = HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	vbox.add_child(actions)
	_equip_button = _make_button("Tak", _on_equip_pressed, true)
	_merge_button = _make_button("Birleştir (Merge)", _on_merge_pressed, false)
	_sell_button = _make_button("Sat", _on_sell_pressed, false)
	for button: Button in [_equip_button, _merge_button, _sell_button]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		actions.add_child(button)
	return panel


func _create_score_row(score_key: String) -> Control:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var name_label: Label = UiKit.make_label(String(PartManager.SCORE_NAMES.get(score_key, score_key)), 13, UiKit.COLOR_TEXT)
	name_label.custom_minimum_size = Vector2(170.0, 0.0)
	row.add_child(name_label)
	var fill: StyleBoxFlat = UiKit.make_style(PartManager.SCORE_COLORS.get(score_key, UiKit.COLOR_ACCENT), 3, UiKit.COLOR_TRANSPARENT, 0, 0, 0)
	var bar: ProgressBar = ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = GameConstants.STAT_SCORE_MAX
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0.0, 12.0)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("background", UiKit.make_style(Color(0.0, 0.0, 0.0, 0.5), 3, UiKit.COLOR_TRANSPARENT, 0, 0, 0))
	bar.add_theme_stylebox_override("fill", fill)
	row.add_child(bar)
	var value_label: Label = UiKit.make_label("0", 13, UiKit.COLOR_TEXT, true)
	value_label.custom_minimum_size = Vector2(44.0, 0.0)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value_label)
	var delta_label: Label = UiKit.make_label("", 12, COLOR_UP, true)
	delta_label.custom_minimum_size = Vector2(52.0, 0.0)
	row.add_child(delta_label)
	_score_rows[score_key] = {"bar": bar, "value": value_label, "delta": delta_label}
	return row


func _build_inventory_section() -> Control:
	var panel: PanelContainer = _make_panel(Color(0.08, 0.09, 0.12), UiKit.COLOR_BORDER)
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	panel.add_child(vbox)

	# Başlık + sıralama + oto-birleştir
	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	vbox.add_child(header)
	_inventory_title = UiKit.make_label("ENVANTER", 14, UiKit.COLOR_TEXT, true)
	_inventory_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inventory_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(_inventory_title)
	_sort_button = _make_button("Sıralama: Seviye ↓", _on_sort_pressed, false, 12, 30.0)
	_sort_button.custom_minimum_size.x = 170.0
	header.add_child(_sort_button)
	var auto_button: Button = _make_button("Aynıları Oto-Birleştir", _on_auto_merge_pressed, true, 12, 30.0)
	auto_button.custom_minimum_size.x = 180.0
	auto_button.tooltip_text = "Envanterdeki aynı tür + aynı seviye + aynı nadirlik çiftlerini Para yettikçe birleştirir.\nTakılı parçalara ve farklı nadirlikteki parçalara dokunmaz."
	header.add_child(auto_button)

	# Filtreler
	var filters: HBoxContainer = HBoxContainer.new()
	filters.add_theme_constant_override("separation", 6)
	vbox.add_child(filters)
	var filter_ids: Array[int] = [FILTER_ALL]
	for part_type: int in GameConstants.PartType.values():
		filter_ids.append(part_type)
	for filter_id: int in filter_ids:
		var text: String = "Tümü" if filter_id == FILTER_ALL else GameConstants.get_part_name(filter_id)
		var button: Button = _make_button(text, _on_filter_pressed.bind(filter_id), false, 12, 28.0)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		filters.add_child(button)
		_filter_buttons[filter_id] = button


	# Kart ızgarası
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0.0, INVENTORY_HEIGHT)
	vbox.add_child(scroll)
	var scroll_box: VBoxContainer = VBoxContainer.new()
	scroll_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(scroll_box)
	_inventory_grid = GridContainer.new()
	_inventory_grid.columns = INVENTORY_COLUMNS
	_inventory_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inventory_grid.add_theme_constant_override("h_separation", 8)
	_inventory_grid.add_theme_constant_override("v_separation", 8)
	scroll_box.add_child(_inventory_grid)
	_inventory_empty_label = UiKit.make_label("Bu filtrede parça yok.", 13, UiKit.COLOR_TEXT_DIM)
	_inventory_empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	scroll_box.add_child(_inventory_empty_label)
	return panel


# ==============================================================================
# TAKILI SLOTLAR
# ==============================================================================
func _rebuild_slots() -> void:
	_clear_children(_slots_box)
	for part_type: int in GameConstants.PartType.values():
		_slots_box.add_child(_create_slot(part_type))


func _create_slot(part_type: int) -> Control:
	var part: Dictionary = GameState.get_equipped_part(part_type)
	var uid: String = String(part.get("uid", ""))
	var rarity: int = int(part.get("rarity", 0))
	var rarity_color: Color = GameConstants.get_rarity_color(rarity)
	var selected: bool = not uid.is_empty() and uid == _selected_uid

	var slot: PanelContainer = PanelContainer.new()
	slot.custom_minimum_size = Vector2(0.0, 50.0)
	slot.mouse_filter = Control.MOUSE_FILTER_STOP
	slot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var style: StyleBoxFlat = UiKit.make_style(UiKit.COLOR_PANEL_LIGHT.lightened(0.06 if selected else 0.0), 6,
		rarity_color if selected else rarity_color.darkened(0.45), 2 if selected else 1, 10, 6)
	style.border_width_left = 5
	style.border_color = rarity_color if selected else rarity_color.darkened(0.25)
	if selected:
		style.shadow_color = Color(rarity_color.r, rarity_color.g, rarity_color.b, 0.35)
		style.shadow_size = 6
	slot.add_theme_stylebox_override("panel", style)

	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	slot.add_child(row)
	# Görsel paket: havada süzülen 3D parça hologramı.
	row.add_child(PartHologram.create(part_type, part, Vector2(66.0, 48.0)))

	var info: VBoxContainer = VBoxContainer.new()
	info.add_theme_constant_override("separation", -1)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info.add_child(UiKit.make_label(_upper_tr(GameConstants.get_part_name(part_type)), 14, UiKit.COLOR_TEXT, true))
	if part.is_empty():
		info.add_child(UiKit.make_label("Takılı parça yok", 11, UiKit.COLOR_TEXT_DIM))
	else:
		info.add_child(UiKit.make_label("%s  •  %d PR" % [GameConstants.get_rarity_name(rarity), PartManager.get_part_power_rating(part)], 12, rarity_color, true))
	row.add_child(info)

	if not part.is_empty() and not GameState.get_merge_candidates(uid).is_empty():
		var merge_badge: PanelContainer = PanelContainer.new()
		merge_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var badge_style: StyleBoxFlat = UiKit.make_style(COLOR_MERGE, 4, COLOR_GOLD, 1, 6, 2)
		badge_style.shadow_color = Color(COLOR_MERGE.r, COLOR_MERGE.g, COLOR_MERGE.b, 0.45)
		badge_style.shadow_size = 5
		merge_badge.add_theme_stylebox_override("panel", badge_style)
		merge_badge.add_child(UiKit.make_label("↑ BİRLEŞTİR", 10, Color(0.03, 0.08, 0.04), true))
		row.add_child(merge_badge)

	var level_badge: PanelContainer = PanelContainer.new()
	level_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	level_badge.add_theme_stylebox_override("panel", UiKit.make_style(Color(0.03, 0.035, 0.05), 4, rarity_color.darkened(0.2), 1, 7, 2))
	level_badge.add_child(UiKit.make_label("Sv. %d / %d" % [int(part.get("level", 1)), GameConstants.MAX_PART_LEVEL], 12, UiKit.COLOR_TEXT, true))
	row.add_child(level_badge)

	_ignore_mouse_recursive(row)
	if not uid.is_empty():
		slot.gui_input.connect(_on_part_gui_input.bind(uid))
		_make_pad_clickable(slot, uid, "slot")
	return slot


# ==============================================================================
# PERFORMANS ÖZETİ + KARŞILAŞTIRMA
# ==============================================================================
func _refresh_summary() -> void:
	var stats: Dictionary = GameState.calculate_base_car_stats()
	_pr_label.text = "%d" % int(stats.get("power_rating", 0))
	_kmh_label.text = "~%d km/s" % roundi(float(stats.get("est_top_speed_kmh", 0.0)))
	for score_key: String in PartManager.SCORE_ORDER:
		var row: Dictionary = _score_rows[score_key]
		var value: float = float(stats.get(score_key, 0.0))
		(row["bar"] as ProgressBar).value = minf(value, GameConstants.STAT_SCORE_MAX)
		(row["value"] as Label).text = "%d" % roundi(value)
	var vip_bonus: float = float(stats.get("vip_stat_bonus", 0.0))
	if vip_bonus > 0.0:
		_vip_note_label.text = "VIP %d: tüm statlar +%.1f%%  •  Pilot: %s" % [GameState.vip_level, vip_bonus * 100.0, "%s (%s)" % [DriverDatabase.get_all_stat_text(GameState.active_driver_id, GameState.get_driver_mastery(GameState.active_driver_id)), String(GameState.get_active_driver_data().get("name", ""))]]
	else:
		_vip_note_label.text = "Skor: Sv.1 Sıradan = 30, Sv.13 Efsanevi = 100  •  Pilot: %s" % "%s (%s)" % [DriverDatabase.get_all_stat_text(GameState.active_driver_id, GameState.get_driver_mastery(GameState.active_driver_id)), String(GameState.get_active_driver_data().get("name", ""))]

	# Envanterden seçilen parça takılı olandan farklıysa canlı fark.
	var diff: Dictionary = {}
	var selected: Dictionary = GameState.find_part_by_uid(_selected_uid)
	if not selected.is_empty() and not GameState.is_part_equipped(_selected_uid):
		var hypothetical: Dictionary = GameState.equipped_parts.duplicate()
		hypothetical[PartManager.get_part_type(selected)] = selected
		diff = PartManager.compare_car_stats(stats, GameState.calculate_stats_for_parts(hypothetical))
	_set_delta_label(_pr_delta_label, float(diff.get("power_rating", 0.0)), "%+d PR", diff.is_empty(), true)
	_set_delta_label(_kmh_delta_label, float(diff.get("est_top_speed_kmh", 0.0)), "%+.1f km/s", diff.is_empty(), false)
	for score_key: String in PartManager.SCORE_ORDER:
		var row: Dictionary = _score_rows[score_key]
		_set_delta_label(row["delta"], float(diff.get(score_key, 0.0)), "%+.1f", diff.is_empty(), false)


func _set_delta_label(label: Label, value: float, format_text: String, hidden: bool, as_int: bool) -> void:
	if hidden or absf(value) < 0.05:
		label.text = "" if hidden else "±0"
		label.add_theme_color_override("font_color", UiKit.COLOR_TEXT_DIM)
		label.add_theme_color_override("font_outline_color", UiKit.COLOR_TEXT_DIM)
		return
	label.text = format_text % (roundi(value) if as_int else value)
	var color: Color = COLOR_UP if value > 0.0 else COLOR_DOWN
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", color)


# ==============================================================================
# SEÇİLİ PARÇA DETAYI
# ==============================================================================
func _rebuild_detail() -> void:
	_clear_children(_detail_box)
	var part: Dictionary = GameState.find_part_by_uid(_selected_uid)
	if part.is_empty():
		_detail_box.add_child(UiKit.make_label("SEÇİLİ PARÇA YOK", 12, UiKit.COLOR_TEXT_DIM, true))
		var hint: Label = UiKit.make_label("Soldaki takılı slotlara veya aşağıdaki envanter kartlarına tıklayarak bir parça seç. Envanter parçası seçildiğinde takılı parçayla canlı karşılaştırma görünür.", 12, UiKit.COLOR_TEXT_DIM)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_detail_box.add_child(hint)
		_equip_button.disabled = true
		_merge_button.disabled = true
		_sell_button.disabled = true
		_sell_button.text = "Sat"
		return

	var equipped: bool = GameState.is_part_equipped(_selected_uid)
	var part_type: int = PartManager.get_part_type(part)
	var rarity: int = int(part.get("rarity", 0))
	var rarity_color: Color = GameConstants.get_rarity_color(rarity)
	var bonuses: Dictionary = PartManager.get_part_stat_bonuses(part)

	var title_row: HBoxContainer = HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 8)
	title_row.add_child(UiKit.make_label("%s — %s" % [_upper_tr(GameConstants.get_part_name(part_type)), _upper_tr(GameConstants.get_rarity_name(rarity))], 15, rarity_color, true))
	var status: PanelContainer = PanelContainer.new()
	status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var status_color: Color = UiKit.COLOR_PLAYER if equipped else UiKit.COLOR_SLIPSTREAM
	status.add_theme_stylebox_override("panel", UiKit.make_style(status_color, 4, UiKit.COLOR_TRANSPARENT, 0, 6, 1))
	status.add_child(UiKit.make_label("TAKILI" if equipped else "ENVANTER", 10, Color(0.05, 0.05, 0.07), true))
	title_row.add_child(status)
	var title_spacer: Control = Control.new()
	title_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(title_spacer)
	title_row.add_child(UiKit.make_label("Sv. %d / %d  •  %d PR" % [int(part.get("level", 1)), GameConstants.MAX_PART_LEVEL, int(bonuses.get("power_rating", 0))], 13, UiKit.COLOR_TEXT, true))
	_detail_box.add_child(title_row)

	# Görsel paket: seçili parçanın canlı dönen 3D hologramı (solda) + statlar (sağda).
	var body: HBoxContainer = HBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	_detail_box.add_child(body)
	var hologram: PartHologram = PartHologram.create(part_type, part, Vector2(190.0, 128.0), true)
	body.add_child(hologram)
	var stats: VBoxContainer = VBoxContainer.new()
	stats.add_theme_constant_override("separation", 4)
	stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	body.add_child(stats)
	if F1CarVisual.is_part_tier(part):
		stats.add_child(UiKit.make_label("✦ Araçta görünür aero yükseltmesi aktif (Sv. 5+ / Epik+)", 11, rarity_color, true))

	var bonus_list: Array = bonuses.get("bonuses", [])
	for bonus: Variant in bonus_list:
		var entry: Dictionary = bonus
		var text: String = "%s: %s" % [String(entry.get("role", "")), String(entry.get("text", ""))]
		if String(entry.get("stat", "")) == "top_speed":
			text += "  (+%.1f km/s)" % float(bonuses.get("top_speed_kmh_gain", 0.0))
		stats.add_child(UiKit.make_label(text, 12, UiKit.COLOR_TEXT))

	var info: Dictionary = GameConstants.PART_DATA.get(part_type, {})
	var description: Label = UiKit.make_label(String(info.get("description", "")), 11, UiKit.COLOR_TEXT_DIM)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stats.add_child(description)

	if not equipped:
		var current: Dictionary = GameState.get_equipped_part(part_type)
		var pr_diff: int = PartManager.get_part_power_rating(part) - PartManager.get_part_power_rating(current)
		var compare_text: String = "Takılı %s (Sv. %d %s) ile karşılaştırma: %+d PR — üstteki barlarda yeşil artış / kırmızı düşüş." % [
			GameConstants.get_part_name(part_type), int(current.get("level", 1)), GameConstants.get_rarity_name(int(current.get("rarity", 0))), pr_diff]
		var compare: Label = UiKit.make_label(compare_text, 11, COLOR_UP if pr_diff > 0 else (COLOR_DOWN if pr_diff < 0 else UiKit.COLOR_TEXT_DIM))
		compare.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_detail_box.add_child(compare)

	_equip_button.disabled = equipped
	_merge_button.disabled = _get_merge_plan(_selected_uid).is_empty()
	if int(part.get("level", 1)) >= GameConstants.MAX_PART_LEVEL:
		_merge_button.text = "Maks. Seviye"
	else:
		_merge_button.text = "Birleştir (Merge)"
	_sell_button.disabled = equipped
	_sell_button.text = "Sat" if equipped else "Sat (+%s Para)" % UiKit.format_number(PartManager.get_sell_value(part))


# ==============================================================================
# ENVANTER
# ==============================================================================
func _rebuild_inventory() -> void:
	_clear_children(_inventory_grid)
	for filter_id: Variant in _filter_buttons.keys():
		_apply_toggle_style(_filter_buttons[filter_id], int(filter_id) == _filter)
	_sort_button.text = "Sıralama: Seviye ↓" if _sort_mode == SortMode.LEVEL else "Sıralama: Nadirlik ↓"

	var items: Array[Dictionary] = []
	for part: Dictionary in GameState.part_inventory:
		if _filter == FILTER_ALL or PartManager.get_part_type(part) == _filter:
			items.append(part)
	items.sort_custom(_compare_inventory)
	_inventory_title.text = "ENVANTER  •  %d parça%s  •  %d birleştirilebilir çift" % [
		GameState.part_inventory.size(),
		"" if _filter == FILTER_ALL else " (%d gösteriliyor)" % items.size(),
		GameState.count_mergeable_pairs(),
	]
	_inventory_empty_label.visible = items.is_empty()
	for part: Dictionary in items:
		_inventory_grid.add_child(_create_inventory_card(part))


func _compare_inventory(a: Dictionary, b: Dictionary) -> bool:
	var level_a: int = int(a.get("level", 1))
	var level_b: int = int(b.get("level", 1))
	var rarity_a: int = int(a.get("rarity", 0))
	var rarity_b: int = int(b.get("rarity", 0))
	if _sort_mode == SortMode.RARITY:
		if rarity_a != rarity_b:
			return rarity_a > rarity_b
		if level_a != level_b:
			return level_a > level_b
	else:
		if level_a != level_b:
			return level_a > level_b
		if rarity_a != rarity_b:
			return rarity_a > rarity_b
	var type_a: int = PartManager.get_part_type(a)
	var type_b: int = PartManager.get_part_type(b)
	if type_a != type_b:
		return type_a < type_b
	return String(a.get("uid", "")) < String(b.get("uid", ""))


func _create_inventory_card(part: Dictionary) -> Control:
	var uid: String = String(part.get("uid", ""))
	var part_type: int = PartManager.get_part_type(part)
	var rarity: int = int(part.get("rarity", 0))
	var rarity_color: Color = GameConstants.get_rarity_color(rarity)
	var selected: bool = uid == _selected_uid
	var pr: int = PartManager.get_part_power_rating(part)

	var card: PanelContainer = PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(0.0, 78.0)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var style: StyleBoxFlat = UiKit.make_style(Color(0.11, 0.125, 0.165) if not selected else Color(0.15, 0.17, 0.22), 7,
		rarity_color if selected else rarity_color.darkened(0.3), 3 if selected else 2, 10, 6)
	if selected:
		style.shadow_color = Color(rarity_color.r, rarity_color.g, rarity_color.b, 0.45)
		style.shadow_size = 8
	card.add_theme_stylebox_override("panel", style)

	var card_row: HBoxContainer = HBoxContainer.new()
	card_row.add_theme_constant_override("separation", 6)
	card_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(card_row)
	card_row.add_child(PartHologram.create(part_type, part, Vector2(62.0, 60.0)))
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 1)
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card_row.add_child(vbox)

	var top: HBoxContainer = HBoxContainer.new()
	var name_label: Label = UiKit.make_label(_upper_tr(GameConstants.get_part_name(part_type)), 13, UiKit.COLOR_TEXT, true)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.clip_text = true
	top.add_child(name_label)
	top.add_child(UiKit.make_label(GameConstants.get_rarity_name(rarity), 11, rarity_color, true))
	vbox.add_child(top)

	var middle: HBoxContainer = HBoxContainer.new()
	var level_label: Label = UiKit.make_label("Sv. %d/%d" % [int(part.get("level", 1)), GameConstants.MAX_PART_LEVEL], 15, UiKit.COLOR_TEXT, true)
	level_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.add_child(level_label)
	middle.add_child(UiKit.make_label("%d PR" % pr, 14, UiKit.COLOR_PLAYER, true))
	vbox.add_child(middle)

	var bottom: HBoxContainer = HBoxContainer.new()
	var equipped_pr: int = PartManager.get_part_power_rating(GameState.get_equipped_part(part_type))
	var diff: int = pr - equipped_pr
	var diff_text: String = "takılıya göre ±0"
	var diff_color: Color = UiKit.COLOR_TEXT_DIM
	if diff > 0:
		diff_text = "▲ takılıya göre +%d" % diff
		diff_color = COLOR_UP
	elif diff < 0:
		diff_text = "▼ takılıya göre %d" % diff
		diff_color = COLOR_DOWN
	var diff_label: Label = UiKit.make_label(diff_text, 10, diff_color)
	diff_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(diff_label)
	if not _get_merge_plan(uid).is_empty():
		bottom.add_child(UiKit.make_label("↑ BİRLEŞTİR", 10, COLOR_MERGE, true))
	vbox.add_child(bottom)

	_ignore_mouse_recursive(vbox)
	card.gui_input.connect(_on_part_gui_input.bind(uid))
	_make_pad_clickable(card, uid, "inv")
	return card


## Gamepad: A ile parça seç; seçili parçaya tekrar A → tak (fareyle çift tıklama gibi).
func _make_pad_clickable(control: Control, uid: String, prefix: String) -> void:
	control.set_meta("pad_key", "%s:%s" % [prefix, uid])
	PadInput.make_clickable(control, func() -> void:
		if _selected_uid == uid and not GameState.is_part_equipped(uid):
			GameState.equip_part(uid)
			return
		_selected_uid = uid
		_refresh_all())


# ==============================================================================
# ETKİLEŞİM
# ==============================================================================
func _on_part_gui_input(event: InputEvent, uid: String) -> void:
	if event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = event as InputEventMouseButton
		if mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			if mouse_event.double_click and not GameState.is_part_equipped(uid):
				_selected_uid = uid
				GameState.equip_part(uid)
				return
			_selected_uid = uid
			_refresh_all()


func _on_filter_pressed(filter_id: int) -> void:
	_filter = filter_id
	_rebuild_inventory()


func _on_sort_pressed() -> void:
	_sort_mode = SortMode.RARITY if _sort_mode == SortMode.LEVEL else SortMode.LEVEL
	_rebuild_inventory()


func _on_auto_merge_pressed() -> void:
	GameState.auto_merge_identical_parts()


func _on_equip_pressed() -> void:
	if _selected_uid.is_empty() or GameState.is_part_equipped(_selected_uid):
		return
	GameState.equip_part(_selected_uid)


func _on_sell_pressed() -> void:
	if _selected_uid.is_empty() or GameState.is_part_equipped(_selected_uid):
		return
	if GameState.sell_part(_selected_uid):
		_selected_uid = ""


func _on_merge_pressed() -> void:
	var plan: Dictionary = _get_merge_plan(_selected_uid)
	if plan.is_empty():
		return
	_modal_target_uid = String(plan["target"])
	_modal_donor_uid = String(plan["donor"])
	_modal_root.visible = true
	_rebuild_modal()


## Seçili parça için birleştirme planı: {target, donor}. Plan yoksa boş.
## • Takılı parça: hedef kendisi, besleyici envanterdeki en düşük nadirlikli eş.
## • Envanter parçası: envanterde eşi varsa hedef kendisi; yoksa takılı eşini besler.
func _get_merge_plan(uid: String) -> Dictionary:
	var part: Dictionary = GameState.find_part_by_uid(uid)
	if part.is_empty() or int(part.get("level", 1)) >= GameConstants.MAX_PART_LEVEL:
		return {}
	var candidates: Array[Dictionary] = GameState.get_merge_candidates(uid)
	if not candidates.is_empty():
		return {"target": uid, "donor": String(candidates[0].get("uid", ""))}
	if not GameState.is_part_equipped(uid):
		var equipped: Dictionary = GameState.get_equipped_part(PartManager.get_part_type(part))
		if PartManager.can_merge(equipped, part):
			return {"target": String(equipped.get("uid", "")), "donor": uid}
	return {}


# ==============================================================================
# BİRLEŞTİRME ONAY PENCERESİ (MODAL)
# ==============================================================================
func _build_modal() -> void:
	_modal_layer = CanvasLayer.new()
	_modal_layer.layer = 30
	add_child(_modal_layer)

	_modal_root = Control.new()
	_modal_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal_root.visible = false
	_modal_layer.add_child(_modal_root)

	var dim: ColorRect = ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.66)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal_root.add_child(dim)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_modal_root.add_child(center)

	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(800.0, 0.0)
	var style: StyleBoxFlat = UiKit.make_style(UiKit.COLOR_PANEL_SOLID, 12, COLOR_MERGE.darkened(0.3), 2, 22, 18)
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.6)
	style.shadow_size = 18
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)

	_modal_content = VBoxContainer.new()
	_modal_content.add_theme_constant_override("separation", 12)
	panel.add_child(_modal_content)


func _close_merge_modal() -> void:
	_modal_root.visible = false
	_modal_target_uid = ""
	_modal_donor_uid = ""


func _rebuild_modal() -> void:
	_clear_children(_modal_content)
	var target: Dictionary = GameState.find_part_by_uid(_modal_target_uid)
	var candidates: Array[Dictionary] = GameState.get_merge_candidates(_modal_target_uid)
	if target.is_empty() or candidates.is_empty():
		_close_merge_modal()
		return
	var donor_valid: bool = false
	for candidate: Dictionary in candidates:
		if String(candidate.get("uid", "")) == _modal_donor_uid:
			donor_valid = true
	if not donor_valid:
		_modal_donor_uid = String(candidates[0].get("uid", ""))
	var donor: Dictionary = GameState.find_part_by_uid(_modal_donor_uid)
	var preview: Dictionary = PartManager.get_merge_result_preview(target, donor)
	var part_type: int = PartManager.get_part_type(target)
	var level: int = int(target.get("level", 1))

	var title_row: HBoxContainer = HBoxContainer.new()
	var title: Label = UiKit.make_label("PARÇA BİRLEŞTİRME — %s" % _upper_tr(GameConstants.get_part_name(part_type)), 22, UiKit.COLOR_TEXT, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(title)
	if GameState.is_part_equipped(_modal_target_uid):
		var equipped_note: Label = UiKit.make_label("Hedef takılı — takılı kalmaya devam eder", 11, UiKit.COLOR_PLAYER, true)
		equipped_note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		title_row.add_child(equipped_note)
	_modal_content.add_child(title_row)
	_modal_content.add_child(UiKit.make_label("Aynı tür + aynı seviye iki parça → Sv. +1. Sonuç en yüksek nadirliği korur; besleyici parça harcanır.", 12, UiKit.COLOR_TEXT_DIM))

	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_modal_content.add_child(row)

	# Hedef
	row.add_child(_make_modal_part_card("HEDEF PARÇA", target, false))
	row.add_child(_make_operator_label("+"))

	# Besleyici aday listesi
	var donor_column: VBoxContainer = VBoxContainer.new()
	donor_column.add_theme_constant_override("separation", 6)
	donor_column.custom_minimum_size = Vector2(230.0, 0.0)
	donor_column.add_child(UiKit.make_label("BESLEYİCİ SEÇ (Sv. %d)" % level, 11, UiKit.COLOR_TEXT_DIM, true))
	var donor_scroll: ScrollContainer = ScrollContainer.new()
	donor_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	donor_scroll.custom_minimum_size = Vector2(230.0, minf(float(candidates.size()) * 40.0, 200.0))
	donor_column.add_child(donor_scroll)
	var donor_list: VBoxContainer = VBoxContainer.new()
	donor_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	donor_list.add_theme_constant_override("separation", 4)
	donor_scroll.add_child(donor_list)
	for candidate: Dictionary in candidates:
		donor_list.add_child(_make_donor_button(candidate))
	row.add_child(donor_column)
	row.add_child(_make_operator_label("→"))

	# Sonuç önizlemesi
	row.add_child(_make_result_card(preview))

	# Maliyet + butonlar
	var cost: int = int(preview.get("cost", PartManager.get_merge_cost(level)))
	var affordable: bool = GameState.coins >= cost
	var footer: HBoxContainer = HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	_modal_content.add_child(footer)
	var cost_box: VBoxContainer = VBoxContainer.new()
	cost_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cost_box.add_child(UiKit.make_label("BİRLEŞTİRME MALİYETİ", 10, UiKit.COLOR_TEXT_DIM, true))
	cost_box.add_child(UiKit.make_label("%s Para" % UiKit.format_number(cost), 20, UiKit.COLOR_PLAYER if affordable else COLOR_DOWN, true))
	cost_box.add_child(UiKit.make_label("Bakiye: %s Para%s" % [UiKit.format_number(GameState.coins), "" if affordable else "  •  Yetersiz Para"], 11, UiKit.COLOR_TEXT_DIM if affordable else COLOR_DOWN))
	footer.add_child(cost_box)
	var cancel: Button = _make_button("İptal", _close_merge_modal, false, 14, 44.0)
	cancel.custom_minimum_size.x = 130.0
	footer.add_child(cancel)
	var confirm: Button = _make_button("BİRLEŞTİR", _on_confirm_merge, true, 16, 44.0)
	confirm.custom_minimum_size.x = 190.0
	confirm.disabled = not affordable
	footer.add_child(confirm)


func _make_modal_part_card(caption: String, part: Dictionary, highlight: bool) -> Control:
	var rarity: int = int(part.get("rarity", 0))
	var rarity_color: Color = GameConstants.get_rarity_color(rarity)
	var card: PanelContainer = PanelContainer.new()
	card.custom_minimum_size = Vector2(190.0, 0.0)
	var style: StyleBoxFlat = UiKit.make_style(Color(0.08, 0.09, 0.12), 8, rarity_color, 3 if highlight else 2, 12, 10)
	card.add_theme_stylebox_override("panel", style)
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 2)
	card.add_child(vbox)
	vbox.add_child(UiKit.make_label(caption, 10, UiKit.COLOR_TEXT_DIM, true))
	vbox.add_child(UiKit.make_label("Sv. %d" % int(part.get("level", 1)), 26, UiKit.COLOR_TEXT, true))
	vbox.add_child(UiKit.make_label(_upper_tr(GameConstants.get_rarity_name(rarity)), 13, rarity_color, true))
	vbox.add_child(UiKit.make_label("%d PR" % PartManager.get_part_power_rating(part), 14, UiKit.COLOR_PLAYER, true))
	return card


func _make_donor_button(candidate: Dictionary) -> Control:
	var uid: String = String(candidate.get("uid", ""))
	var rarity: int = int(candidate.get("rarity", 0))
	var rarity_color: Color = GameConstants.get_rarity_color(rarity)
	var chosen: bool = uid == _modal_donor_uid
	var button: Button = Button.new()
	button.text = "%s%s  •  Sv. %d  •  %d PR" % ["✓ " if chosen else "", GameConstants.get_rarity_name(rarity), int(candidate.get("level", 1)), PartManager.get_part_power_rating(candidate)]
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.custom_minimum_size = Vector2(0.0, 36.0)
	var bg: Color = Color(rarity_color.r, rarity_color.g, rarity_color.b, 0.22 if chosen else 0.07)
	button.add_theme_stylebox_override("normal", UiKit.make_style(bg, 6, rarity_color if chosen else rarity_color.darkened(0.4), 2 if chosen else 1, 10, 4))
	button.add_theme_stylebox_override("hover", UiKit.make_style(Color(rarity_color.r, rarity_color.g, rarity_color.b, 0.18), 6, rarity_color, 2, 10, 4))
	button.add_theme_stylebox_override("pressed", UiKit.make_style(Color(rarity_color.r, rarity_color.g, rarity_color.b, 0.28), 6, rarity_color, 2, 10, 4))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_font_size_override("font_size", 13)
	button.add_theme_color_override("font_color", UiKit.COLOR_TEXT if chosen else rarity_color.lightened(0.2))
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.pressed.connect(func() -> void:
		_modal_donor_uid = uid
		_rebuild_modal())
	return button


func _make_result_card(preview: Dictionary) -> Control:
	var rarity: int = int(preview.get("rarity", 0))
	var rarity_color: Color = GameConstants.get_rarity_color(rarity)
	var card: PanelContainer = PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style: StyleBoxFlat = UiKit.make_style(Color(rarity_color.r, rarity_color.g, rarity_color.b, 0.10), 8, rarity_color, 3, 12, 10)
	style.shadow_color = Color(rarity_color.r, rarity_color.g, rarity_color.b, 0.35)
	style.shadow_size = 10
	card.add_theme_stylebox_override("panel", style)
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 2)
	card.add_child(vbox)
	vbox.add_child(UiKit.make_label("SONUÇ ÖNİZLEMESİ", 10, COLOR_MERGE, true))
	var head: HBoxContainer = HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	head.add_child(UiKit.make_label("Sv. %d" % int(preview.get("level", 1)), 26, UiKit.COLOR_TEXT, true))
	var rarity_label: Label = UiKit.make_label(_upper_tr(GameConstants.get_rarity_name(rarity)) + ("  ▲" if bool(preview.get("rarity_upgraded", false)) else ""), 13, rarity_color, true)
	rarity_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(rarity_label)
	vbox.add_child(head)
	vbox.add_child(UiKit.make_label("%d → %d PR  (+%d)" % [int(preview.get("power_rating_before", 0)), int(preview.get("power_rating", 0)), int(preview.get("pr_gain", 0))], 14, COLOR_UP, true))

	var before: Array = (preview.get("bonuses_before", {}) as Dictionary).get("bonuses", [])
	var after: Array = (preview.get("bonuses", {}) as Dictionary).get("bonuses", [])
	for i: int in range(after.size()):
		var after_entry: Dictionary = after[i]
		var before_text: String = ""
		if i < before.size():
			before_text = String((before[i] as Dictionary).get("text", ""))
		var line: Label = UiKit.make_label("%s → %s" % [_short_bonus(before_text), String(after_entry.get("text", ""))], 11, UiKit.COLOR_TEXT)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vbox.add_child(line)
	return card


func _make_operator_label(text: String) -> Label:
	var label: Label = UiKit.make_label(text, 28, UiKit.COLOR_TEXT_DIM, true)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return label


func _on_confirm_merge() -> void:
	var target_uid: String = _modal_target_uid
	var result: Dictionary = GameState.merge_parts(_modal_target_uid, _modal_donor_uid)
	if result.is_empty():
		_rebuild_modal()
		return
	_selected_uid = target_uid
	_close_merge_modal()


# ==============================================================================
# YARDIMCILAR
# ==============================================================================
func _make_panel(bg: Color, border: Color) -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.make_style(bg, 10, border, 1, 14, 12))
	return panel


func _make_section_label(text: String, hint: String) -> Control:
	var row: HBoxContainer = HBoxContainer.new()
	var label: Label = UiKit.make_label(text, 13, UiKit.COLOR_TEXT, true)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	row.add_child(UiKit.make_label(hint, 11, UiKit.COLOR_TEXT_DIM))
	return row


func _make_button(text: String, callback: Callable, accent: bool, font_size: int = 14, height: float = 38.0) -> Button:
	var button: Button = UiKit.make_button(text, callback, accent, font_size, height)
	button.add_theme_stylebox_override("disabled", UiKit.make_style(Color(0.09, 0.10, 0.12), 6, UiKit.COLOR_BORDER, 1, 12, 4))
	button.add_theme_color_override("font_disabled_color", UiKit.COLOR_TEXT_DIM.darkened(0.3))
	return button


func _apply_toggle_style(button: Button, active: bool) -> void:
	var base: Color = UiKit.COLOR_ACCENT if active else UiKit.COLOR_PANEL_LIGHT
	button.add_theme_stylebox_override("normal", UiKit.make_style(base, 6, UiKit.COLOR_BORDER, 0 if active else 1, 10, 3))
	button.add_theme_stylebox_override("hover", UiKit.make_style(base.lightened(0.12), 6, UiKit.COLOR_ACCENT if not active else Color.WHITE, 1, 10, 3))
	button.add_theme_color_override("font_color", Color.WHITE if active else UiKit.COLOR_TEXT_DIM)


## "+%2.4 düzlük hızı" -> "+%2.4" (önizlemede kısa önceki değer).
func _short_bonus(text: String) -> String:
	if text.is_empty():
		return "-"
	return text.get_slice(" ", 0)


## Türkçe büyük harf (i -> İ, ı -> I).
func _upper_tr(text: String) -> String:
	return text.replace("i", "İ").replace("ı", "I").to_upper()


func _clear_children(node: Node) -> void:
	for child: Node in node.get_children():
		node.remove_child(child)
		child.queue_free()


func _ignore_mouse_recursive(node: Node) -> void:
	if node is Control:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child: Node in node.get_children():
		_ignore_mouse_recursive(child)
