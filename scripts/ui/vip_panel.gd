class_name VipPanel
extends Control
## F1 AutoRace PC — VIP sekmesi (Aşama 9).
##
##   • Üst özet bandı: mevcut VIP rozeti, aktif güçlendirmeler, günlük VIP ödülü butonu
##   • 3 kademe kartı (Bronz / Gümüş / Altın Paddock): kalıcı güçlendirmeler + Elmasla yükseltme
## PC sürümünde gerçek para ödemesi yoktur; VIP kademeleri oyun içi Elmasla (veya F12 panelinden) açılır.
## Panel kendi kendini yeniler (vip_changed / currencies_changed / state_changed).

const COLOR_ACTIVE: Color = Color(0.25, 0.92, 0.5)

var _root: VBoxContainer
var _refresh_queued: bool = false
var _summary_box: HBoxContainer
var _tiers_row: HBoxContainer


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS
	_root = VBoxContainer.new()
	_root.add_theme_constant_override("separation", 14)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.minimum_size_changed.connect(update_minimum_size)
	add_child(_root)

	var summary_panel: PanelContainer = PanelContainer.new()
	summary_panel.add_theme_stylebox_override("panel", UiKit.make_style(Color(0.08, 0.09, 0.12), 10, UiKit.COLOR_BORDER, 1, 16, 14))
	_summary_box = HBoxContainer.new()
	_summary_box.add_theme_constant_override("separation", 16)
	summary_panel.add_child(_summary_box)
	_root.add_child(summary_panel)

	_tiers_row = HBoxContainer.new()
	_tiers_row.add_theme_constant_override("separation", 12)
	_root.add_child(_tiers_row)

	var note: Label = UiKit.make_label("PC sürümünde gerçek para ile ödeme yoktur; VIP seviyeleri oyun içinde kazandığın Elmaslarla (veya Geliştirici Panelinden) açılır.  •  VIP şans bonusu yalnızca nispi çarpandır (garanti / pity sayacı yoktur).", 12, UiKit.COLOR_TEXT_DIM)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_root.add_child(note)

	EventBus.vip_changed.connect(func(_level: int) -> void: _queue_refresh())
	EventBus.currencies_changed.connect(func(_c: int, _d: int) -> void: _queue_refresh())
	EventBus.state_changed.connect(_queue_refresh)
	_refresh_all()


func _get_minimum_size() -> Vector2:
	if _root == null:
		return Vector2.ZERO
	return _root.get_combined_minimum_size()


func _queue_refresh() -> void:
	if _refresh_queued:
		return
	_refresh_queued = true
	_refresh_all.call_deferred()


func _refresh_all() -> void:
	_refresh_queued = false
	if not is_inside_tree():
		return
	_rebuild_summary()
	_rebuild_tiers()


# ==============================================================================
# ÜST ÖZET BANDI
# ==============================================================================
func _rebuild_summary() -> void:
	_clear_children(_summary_box)
	var data: Dictionary = GameState.get_vip_bonuses()
	var color: Color = data.get("color", UiKit.COLOR_TEXT_DIM)

	var badge: PanelContainer = PanelContainer.new()
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var badge_style: StyleBoxFlat = UiKit.make_style(Color(color.r, color.g, color.b, 0.18), 10, color, 2, 18, 10)
	badge_style.shadow_color = Color(color.r, color.g, color.b, 0.35)
	badge_style.shadow_size = 8 if GameState.vip_level > 0 else 0
	badge.add_theme_stylebox_override("panel", badge_style)
	var badge_box: VBoxContainer = VBoxContainer.new()
	badge_box.add_theme_constant_override("separation", -2)
	badge_box.add_child(UiKit.make_label("VIP %d" % GameState.vip_level, 32, color, true))
	badge_box.add_child(UiKit.make_label(String(data.get("name", "")), 13, UiKit.COLOR_TEXT, true))
	badge.add_child(badge_box)
	_summary_box.add_child(badge)

	var info: VBoxContainer = VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 3)
	info.add_child(UiKit.make_label("AKTİF GÜÇLENDİRMELER", 11, UiKit.COLOR_TEXT_DIM, true))
	if GameState.vip_level == 0:
		info.add_child(UiKit.make_label("VIP ayrıcalığın yok. Elmas biriktirip Bronz Paddock'tan başlayabilirsin.", 13, UiKit.COLOR_TEXT))
	else:
		info.add_child(UiKit.make_label("Para ×%.2f  •  Nispi şans ×%.2f  •  Statlar +%%%.1f  •  %d Kart Yenileme  •  Pit -%%%d" % [
			float(data.get("coin_multiplier", 1.0)), 1.0 + float(data.get("rarity_luck_bonus", 0.0)), float(data.get("stat_bonus", 0.0)) * 100.0,
			int(data.get("card_rerolls", 0)), roundi(float(data.get("pit_speed_bonus", 0.0)) * 100.0)], 13, UiKit.COLOR_TEXT, true))
		info.add_child(UiKit.make_label("Görev yuvası +%d  •  Çift Sponsor: %s  •  Günlük: +%s Para, +%d Elmas" % [
			int(data.get("extra_mission_slots", 0)), "Evet" if bool(data.get("double_sponsor_missions", false)) else "Hayır",
			UiKit.format_number(int(data.get("daily_coins", 0))), int(data.get("daily_diamonds", 0))], 12, UiKit.COLOR_TEXT_DIM))
	info.add_child(UiKit.make_label("Elmas bakiyen: %s" % UiKit.format_number(GameState.diamonds), 12, Color(0.35, 0.8, 1.0), true))
	_summary_box.add_child(info)

	if GameState.vip_level > 0:
		var daily: Button
		if GameState.can_claim_vip_daily():
			daily = _make_button("Günlük VIP Ödülünü Al (+%s Para, +%d Elmas)" % [UiKit.format_number(int(data.get("daily_coins", 0))), int(data.get("daily_diamonds", 0))], _on_claim_daily, true)
		else:
			daily = _make_button("Bugünkü Ödül Alındı ✓", func() -> void: pass, false)
			daily.disabled = true
		daily.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		daily.custom_minimum_size = Vector2(320.0, 44.0)
		_summary_box.add_child(daily)


# ==============================================================================
# KADEME KARTLARI
# ==============================================================================
func _rebuild_tiers() -> void:
	_clear_children(_tiers_row)
	for level: int in range(1, GameConstants.MAX_VIP_LEVEL + 1):
		_tiers_row.add_child(_create_tier_card(level))


func _create_tier_card(level: int) -> Control:
	var data: Dictionary = GameState.get_vip_data(level)
	var color: Color = data.get("color", UiKit.COLOR_TEXT)
	var unlocked: bool = GameState.vip_level >= level
	var is_next: bool = level == GameState.vip_level + 1
	var cost: int = int(data.get("unlock_diamond_cost", 0))

	var card: PanelContainer = PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style: StyleBoxFlat = UiKit.make_style(Color(0.09, 0.10, 0.135), 10, color if (unlocked or is_next) else color.darkened(0.45), 2, 16, 14)
	style.border_width_top = 5
	if unlocked:
		style.shadow_color = Color(color.r, color.g, color.b, 0.30)
		style.shadow_size = 8
	card.add_theme_stylebox_override("panel", style)
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	card.add_child(vbox)

	vbox.add_child(UiKit.make_label("VIP %d" % level, 13, color, true))
	vbox.add_child(UiKit.make_label(String(data.get("name", "")), 22, UiKit.COLOR_TEXT, true))
	var line: ColorRect = ColorRect.new()
	line.color = Color(color.r, color.g, color.b, 0.5)
	line.custom_minimum_size = Vector2(0.0, 2.0)
	vbox.add_child(line)

	var perks: Array = [
		"+%%%d Yarış Parası" % roundi((float(data.get("coin_multiplier", 1.0)) - 1.0) * 100.0),
		"Nispi Şans Çarpanı: Epik+ ×%.2f" % (1.0 + float(data.get("rarity_luck_bonus", 0.0))),
		"Kart Yenileme Hakkı: %d / yarış" % int(data.get("card_rerolls", 0)),
		"Temel Araç Stat Artışı: +%%%.1f" % (float(data.get("stat_bonus", 0.0)) * 100.0),
		"Pit Stop Hız Bonusu: %s" % ("-%%%d" % roundi(float(data.get("pit_speed_bonus", 0.0)) * 100.0) if float(data.get("pit_speed_bonus", 0.0)) > 0.0 else "—"),
		"Ek Görev Yuvası: %s" % ("+%d Günlük / +%d Haftalık" % [int(data.get("extra_mission_slots", 0)), int(data.get("extra_mission_slots", 0))] if int(data.get("extra_mission_slots", 0)) > 0 else "—"),
		"Çift Sponsor Sözleşmesi: %s" % ("Evet (4 eşzamanlı)" if bool(data.get("double_sponsor_missions", false)) else "—"),
		"Günlük Bonus: +%s Para, +%d Elmas" % [UiKit.format_number(int(data.get("daily_coins", 0))), int(data.get("daily_diamonds", 0))],
	]
	for perk: Variant in perks:
		var perk_label: Label = UiKit.make_label("▸ " + String(perk), 13, UiKit.COLOR_TEXT if not String(perk).ends_with("—") else UiKit.COLOR_TEXT_DIM)
		perk_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vbox.add_child(perk_label)

	var filler: Control = Control.new()
	filler.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(filler)
	vbox.add_child(UiKit.make_label("Açılış: %s Elmas" % UiKit.format_number(cost), 13, Color(0.35, 0.8, 1.0), true))

	var button: Button
	if level == GameState.vip_level:
		button = _make_button("AKTİF ✓", func() -> void: pass, false)
		button.disabled = true
		button.add_theme_color_override("font_disabled_color", COLOR_ACTIVE)
	elif unlocked:
		button = _make_button("AÇILDI", func() -> void: pass, false)
		button.disabled = true
		button.add_theme_color_override("font_disabled_color", COLOR_ACTIVE)
	elif is_next:
		button = _make_button("Elmas ile Yükselt (%s Elmas)" % UiKit.format_number(cost), _on_upgrade.bind(level), true)
		if GameState.diamonds < cost:
			button.modulate = Color(1.0, 1.0, 1.0, 0.5)
			vbox.add_child(UiKit.make_label("%s Elmas daha gerekli" % UiKit.format_number(cost - GameState.diamonds), 11, UiKit.COLOR_BRAKE, true))
	else:
		button = _make_button("Önce VIP %d" % (level - 1), func() -> void: pass, false)
		button.disabled = true
	vbox.add_child(button)
	return card


func _on_claim_daily() -> void:
	GameState.claim_vip_daily_bonus()


func _on_upgrade(level: int) -> void:
	GameState.upgrade_vip_with_diamonds(level)


# ==============================================================================
# YARDIMCILAR
# ==============================================================================
func _make_button(text: String, callback: Callable, accent: bool) -> Button:
	var button: Button = UiKit.make_button(text, callback, accent, 14, 42.0)
	button.add_theme_stylebox_override("disabled", UiKit.make_style(Color(0.09, 0.10, 0.12), 6, UiKit.COLOR_BORDER, 1, 12, 4))
	button.add_theme_color_override("font_disabled_color", UiKit.COLOR_TEXT_DIM)
	return button


func _clear_children(node: Node) -> void:
	for child: Node in node.get_children():
		node.remove_child(child)
		child.queue_free()
