class_name ShopPanel
extends Control
## F1 AutoRace PC — "Mağaza & Sandık" sekmesi (Aşama 8).
##
##   • Üst: Ücretsiz kazanılan kutularım (yarış ödülleri + hoş geldin kutuları): "1 Aç" / "Hepsini Aç"
##   • Orta: 3 Araç Parçası Kutusu  • Alt: 3 F1 Pilot Sandığı
##   • Her kartta VIP dahil canlı, şeffaf nadirlik yüzdeleri ve "1x Al & Aç" / "5x Al & Aç (%10 İndirim)"
## Hiçbir yerde garanti / pity sayacı YOKTUR: her açılış bağımsız şanstır.
## Açılış sonuçları CrateOpeningOverlay'de (ayrı CanvasLayer) gösterilir. Panel kendi kendini yeniler.

const COLOR_COIN: Color = Color(1.0, 0.78, 0.20)
const COLOR_DIAMOND: Color = Color(0.35, 0.80, 1.0)
const SOURCE_OWNED: String = "owned"
const SOURCE_BUY: String = "buy"

var _root: VBoxContainer
var _refresh_queued: bool = false
var _owned_box: HFlowContainer
var _owned_empty: PanelContainer
var _part_row: HBoxContainer
var _driver_row: HBoxContainer
var _footnote: Label
var _overlay_layer: CanvasLayer
var _overlay: CrateOpeningOverlay
var _last_source: String = SOURCE_BUY


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS
	_build_ui()
	EventBus.crates_updated.connect(_queue_refresh)
	EventBus.currencies_changed.connect(func(_c: int, _d: int) -> void: _queue_refresh())
	EventBus.vip_changed.connect(func(_v: int) -> void: _queue_refresh())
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


func _refresh_all() -> void:
	_refresh_queued = false
	if not is_inside_tree():
		return
	_rebuild_owned()
	_rebuild_crate_row(_part_row, "part")
	_rebuild_crate_row(_driver_row, "driver")
	var luck: float = float(GameState.get_vip_bonuses().get("rarity_luck_bonus", 0.0))
	if GameState.vip_level > 0:
		_footnote.text = "Her açılış bağımsız şanstır — garanti veya pity sayacı yoktur.  •  VIP %d: Epik, Mitik ve Efsanevi oranları ×%.2f nispi (fark Sıradan/Nadir'den düşülür, toplam %%100)." % [GameState.vip_level, 1.0 + luck]
	else:
		_footnote.text = "Her açılış bağımsız şanstır — garanti veya pity sayacı yoktur.  •  VIP kademeleri üst nadirlik oranlarını nispi olarak artırır (VIP 3: ×1.35)."


# ==============================================================================
# İNŞA
# ==============================================================================
func _build_ui() -> void:
	_root = VBoxContainer.new()
	_root.add_theme_constant_override("separation", 12)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.minimum_size_changed.connect(update_minimum_size)
	add_child(_root)

	# Ücretsiz kutularım
	var owned_panel: PanelContainer = _make_panel(Color(0.08, 0.09, 0.12), UiKit.COLOR_PLAYER.darkened(0.45))
	var owned_vbox: VBoxContainer = VBoxContainer.new()
	owned_vbox.add_theme_constant_override("separation", 8)
	owned_panel.add_child(owned_vbox)
	owned_vbox.add_child(UiKit.make_label("ÜCRETSİZ KAZANILAN KUTULARIM", 14, UiKit.COLOR_PLAYER, true))
	_owned_box = HFlowContainer.new()
	_owned_box.add_theme_constant_override("h_separation", 10)
	_owned_box.add_theme_constant_override("v_separation", 10)
	owned_vbox.add_child(_owned_box)
	_owned_empty = PanelContainer.new()
	_owned_empty.add_theme_stylebox_override("panel", UiKit.make_style(Color(0.12, 0.13, 0.17), 6, UiKit.COLOR_BORDER, 1, 12, 8))
	var empty_label: Label = UiKit.make_label("Yarış tamamlayarak ücretsiz Parça Kutusu ve Pilot Sandığı kazanabilirsin!", 13, UiKit.COLOR_TEXT_DIM)
	_owned_empty.add_child(empty_label)
	owned_vbox.add_child(_owned_empty)
	_root.add_child(owned_panel)

	_root.add_child(_make_section_label("ARAÇ PARÇASI KUTULARI", "6 parçadan rastgele biri: Teker, Ön Kanat, Arka Kanat, Motor, Gövde, ERS"))
	_part_row = HBoxContainer.new()
	_part_row.add_theme_constant_override("separation", 12)
	_root.add_child(_part_row)

	_root.add_child(_make_section_label("F1 PİLOT SANDIKLARI", "Gerçek F1 pilotlarından biri  •  Kopya pilot ustalığı +1 yapar (Sv. 5'te Para tazminatı)"))
	_driver_row = HBoxContainer.new()
	_driver_row.add_theme_constant_override("separation", 12)
	_root.add_child(_driver_row)

	_footnote = UiKit.make_label("", 11, UiKit.COLOR_TEXT_DIM)
	_footnote.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_root.add_child(_footnote)

	# Açılış ekranı (menü kaydırmasından bağımsız, tam ekran)
	_overlay_layer = CanvasLayer.new()
	_overlay_layer.layer = 40
	add_child(_overlay_layer)
	_overlay = CrateOpeningOverlay.new()
	_overlay_layer.add_child(_overlay)
	_overlay.reopen_requested.connect(_on_reopen_requested)


# ==============================================================================
# ÜCRETSİZ KUTULAR
# ==============================================================================
func _rebuild_owned() -> void:
	_clear_children(_owned_box)
	var any: bool = false
	for crate: Dictionary in CrateManager.get_all_crates():
		var crate_id: String = String(crate["id"])
		var count: int = GameState.get_owned_crate_count(crate_id)
		if count <= 0:
			continue
		any = true
		_owned_box.add_child(_create_owned_card(crate, count))
	_owned_box.visible = any
	_owned_empty.visible = not any


func _create_owned_card(crate: Dictionary, count: int) -> Control:
	var crate_id: String = String(crate["id"])
	var accent: Color = crate.get("accent", UiKit.COLOR_TEXT)
	var card: PanelContainer = PanelContainer.new()
	card.custom_minimum_size = Vector2(250.0, 0.0)
	var style: StyleBoxFlat = UiKit.make_style(Color(0.11, 0.125, 0.165), 8, accent, 2, 12, 10)
	style.shadow_color = Color(accent.r, accent.g, accent.b, 0.25)
	style.shadow_size = 6
	card.add_theme_stylebox_override("panel", style)
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	card.add_child(vbox)
	var head: HBoxContainer = HBoxContainer.new()
	var name_label: Label = UiKit.make_label(String(crate["name"]), 14, UiKit.COLOR_TEXT, true)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name_label)
	head.add_child(UiKit.make_label("x%d" % count, 18, UiKit.COLOR_PLAYER, true))
	vbox.add_child(head)
	vbox.add_child(UiKit.make_label("ÜCRETSİZ  •  %s" % ("Parça" if String(crate["kind"]) == "part" else "Pilot"), 10, UiKit.COLOR_TEXT_DIM, true))
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 6)
	var open_one: Button = UiKit.make_button("1 Aç", _open_owned.bind(crate_id, 1), true, 13, 32.0)
	open_one.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(open_one)
	if count > 1:
		var open_all: Button = UiKit.make_button("Hepsini Aç (%d)" % count, _open_owned.bind(crate_id, count), false, 13, 32.0)
		open_all.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		buttons.add_child(open_all)
	vbox.add_child(buttons)
	return card


func _open_owned(crate_id: String, count: int) -> void:
	var results: Array[Dictionary] = GameState.open_owned_crates(crate_id, count)
	if results.is_empty():
		EventBus.notification_pushed.emit("Açılacak ücretsiz kutu kalmadı.", UiKit.COLOR_TEXT_DIM)
		return
	_last_source = SOURCE_OWNED
	_show_overlay(crate_id, results)


# ==============================================================================
# SATIN ALINABİLİR KUTULAR
# ==============================================================================
func _rebuild_crate_row(row: HBoxContainer, kind: String) -> void:
	_clear_children(row)
	for crate: Dictionary in CrateManager.get_crates_by_kind(kind):
		row.add_child(_create_shop_card(crate))


func _create_shop_card(crate: Dictionary) -> Control:
	var crate_id: String = String(crate["id"])
	var accent: Color = crate.get("accent", UiKit.COLOR_TEXT)
	var currency: String = String(crate["currency"])
	var currency_color: Color = COLOR_DIAMOND if currency == "diamonds" else COLOR_COIN

	var card: PanelContainer = PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style: StyleBoxFlat = UiKit.make_style(Color(0.09, 0.10, 0.135), 10, accent, 2, 14, 12)
	style.border_width_top = 4
	card.add_theme_stylebox_override("panel", style)
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	card.add_child(vbox)

	vbox.add_child(UiKit.make_label(String(crate["name"]), 16, UiKit.COLOR_TEXT, true))
	vbox.add_child(UiKit.make_label("%s %s" % [UiKit.format_number(int(crate["price"])), CrateManager.get_currency_name(currency)], 20, currency_color, true))
	var description: Label = UiKit.make_label(String(crate["description"]), 11, UiKit.COLOR_TEXT_DIM)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.custom_minimum_size = Vector2(0.0, 30.0)
	vbox.add_child(description)

	# Şeffaf oranlar (VIP dahil)
	var odds_panel: PanelContainer = PanelContainer.new()
	odds_panel.add_theme_stylebox_override("panel", UiKit.make_style(Color(0.0, 0.0, 0.0, 0.25), 6, UiKit.COLOR_TRANSPARENT, 0, 8, 5))
	var odds_box: VBoxContainer = VBoxContainer.new()
	odds_box.add_theme_constant_override("separation", 1)
	odds_panel.add_child(odds_box)
	var effective: Dictionary = CrateManager.get_effective_odds(crate_id, GameState.vip_level)
	var base_odds: Array = crate["odds"]
	for rarity: int in range(GameConstants.Rarity.LEGENDARY, GameConstants.Rarity.COMMON - 1, -1):
		var row: HBoxContainer = HBoxContainer.new()
		var rarity_label: Label = UiKit.make_label(GameConstants.get_rarity_name(rarity), 12, GameConstants.get_rarity_color(rarity), true)
		rarity_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(rarity_label)
		var value: float = float(effective.get(rarity, 0.0))
		var text: String = CrateManager.format_odds(value)
		if GameState.vip_level > 0 and not is_equal_approx(value, float(base_odds[rarity])):
			text = "%s  (temel %s)" % [text, CrateManager.format_odds(float(base_odds[rarity]))]
		row.add_child(UiKit.make_label(text, 12, UiKit.COLOR_TEXT if value > 0.0 else UiKit.COLOR_TEXT_DIM, true))
		odds_box.add_child(row)
	vbox.add_child(odds_panel)

	var one_price: int = CrateManager.get_bulk_price(crate_id, 1)
	var five_price: int = CrateManager.get_bulk_price(crate_id, CrateManager.BULK_COUNT)
	var currency_name: String = CrateManager.get_currency_name(currency)
	var buy_one: Button = UiKit.make_button("1x Al & Aç  •  %s %s" % [UiKit.format_number(one_price), currency_name], _buy.bind(crate_id, 1), true, 13, 36.0)
	var buy_five: Button = UiKit.make_button("5x Al & Aç (%%10 İndirim)  •  %s %s" % [UiKit.format_number(five_price), currency_name], _buy.bind(crate_id, CrateManager.BULK_COUNT), false, 12, 34.0)
	_dim_if_unaffordable(buy_one, crate_id, 1)
	_dim_if_unaffordable(buy_five, crate_id, CrateManager.BULK_COUNT)
	vbox.add_child(buy_one)
	vbox.add_child(buy_five)
	return card


## Yetersiz bakiyede buton soluk görünür; tıklanırsa GameState net bildirim verir.
func _dim_if_unaffordable(button: Button, crate_id: String, count: int) -> void:
	if GameState.can_afford_crates(crate_id, count):
		return
	button.modulate = Color(1.0, 1.0, 1.0, 0.45)
	button.tooltip_text = "Yetersiz bakiye"


func _buy(crate_id: String, count: int) -> void:
	var outcome: Dictionary = GameState.buy_and_open_crates(crate_id, count)
	if not bool(outcome.get("success", false)):
		return
	_last_source = SOURCE_BUY
	var results: Array[Dictionary] = []
	for result: Variant in outcome.get("results", []):
		results.append(result as Dictionary)
	_show_overlay(crate_id, results)


# ==============================================================================
# AÇILIŞ EKRANI
# ==============================================================================
func _show_overlay(crate_id: String, results: Array[Dictionary]) -> void:
	var crate: Dictionary = CrateManager.get_crate_by_id(crate_id)
	var count: int = results.size()
	var can_reopen: bool = false
	var label: String = "Tekrar Aç"
	if _last_source == SOURCE_OWNED:
		var remaining: int = GameState.get_owned_crate_count(crate_id)
		can_reopen = remaining > 0
		label = "Tekrar Aç (Kalan: %d)" % remaining
	else:
		can_reopen = GameState.can_afford_crates(crate_id, count)
		label = "Tekrar Aç  •  %s %s" % [UiKit.format_number(CrateManager.get_bulk_price(crate_id, count)), CrateManager.get_currency_name(String(crate.get("currency", "coins")))]
	_overlay.show_results(crate, results, can_reopen, label)


func _on_reopen_requested(crate_id: String, count: int) -> void:
	if _last_source == SOURCE_OWNED:
		var remaining: int = GameState.get_owned_crate_count(crate_id)
		if remaining <= 0:
			return
		_open_owned(crate_id, mini(count, remaining))
	else:
		_buy(crate_id, count)


# ==============================================================================
# YARDIMCILAR
# ==============================================================================
func _make_panel(bg: Color, border: Color) -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.make_style(bg, 10, border, 1, 14, 12))
	return panel


func _make_section_label(title: String, hint: String) -> Control:
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.add_child(UiKit.make_label(title, 14, UiKit.COLOR_TEXT, true))
	var hint_label: Label = UiKit.make_label(hint, 11, UiKit.COLOR_TEXT_DIM)
	hint_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(hint_label)
	box.add_child(row)
	var line: ColorRect = ColorRect.new()
	line.color = UiKit.COLOR_BORDER
	line.custom_minimum_size = Vector2(0.0, 1.0)
	box.add_child(line)
	return box


func _clear_children(node: Node) -> void:
	for child: Node in node.get_children():
		node.remove_child(child)
		child.queue_free()
