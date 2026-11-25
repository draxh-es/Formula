class_name MissionsPanel
extends Control
## F1 AutoRace PC — Görev Merkezi: Günlük / Haftalık / Sponsor Sözleşmeleri (Aşama 10).
##
##   • Üst bant: başlık + VIP yuva özeti + "Tüm Ödülleri Topla (X)"
##   • 3 alt sekme (alınabilir ödül rozetleriyle)
##   • Günlük / Haftalık: kademeli bonus kutusu (3 / 4 görev → BONUS SANDIĞI AL)
##   • Görev kartları: renk şeridi, başlık (+ sponsor rozeti, zorluk), açıklama + ilerleme, ödüller, aksiyon
## Panel kendi kendini yeniler (missions_updated / vip_changed).

const TABS: Array[String] = ["daily", "weekly", "sponsor"]
const TAB_NAMES: Dictionary = {"daily": "Günlük Görevler", "weekly": "Haftalık Görevler", "sponsor": "Sponsor Görevleri"}
const COLOR_CLAIM: Color = Color(0.2, 0.85, 0.45)
const COLOR_GOLD: Color = Color(1.0, 0.80, 0.18)
const TIER_LABELS: Dictionary = {"Standart": "STANDART", "Önemli": "ÖNEMLİ", "Prestij": "PRESTİJ"}
const TIER_COLORS: Dictionary = {"Standart": Color(0.62, 0.65, 0.70), "Önemli": Color(0.30, 0.65, 1.0), "Prestij": Color(1.0, 0.78, 0.2)}

var _root: VBoxContainer
var _refresh_queued: bool = false
var _tab: String = "daily"
var _slot_label: Label
var _claim_all_button: Button
var _tab_buttons: Dictionary = {}
var _milestone_box: PanelContainer
var _list: VBoxContainer


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS
	GameState.ensure_missions_synced()
	_build_ui()
	EventBus.missions_updated.connect(_queue_refresh)
	EventBus.vip_changed.connect(func(_level: int) -> void: _queue_refresh())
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


# ==============================================================================
# İNŞA
# ==============================================================================
func _build_ui() -> void:
	_root = VBoxContainer.new()
	_root.add_theme_constant_override("separation", 12)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.minimum_size_changed.connect(update_minimum_size)
	add_child(_root)

	var header: PanelContainer = PanelContainer.new()
	header.add_theme_stylebox_override("panel", UiKit.make_style(Color(0.08, 0.09, 0.12), 10, UiKit.COLOR_BORDER, 1, 16, 12))
	var header_row: HBoxContainer = HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 12)
	header.add_child(header_row)
	var titles: VBoxContainer = VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_child(UiKit.make_label("GÖREVLER & SPONSOR SÖZLEŞMELERİ", 18, UiKit.COLOR_TEXT, true))
	_slot_label = UiKit.make_label("", 12, UiKit.COLOR_TEXT_DIM, true)
	titles.add_child(_slot_label)
	header_row.add_child(titles)
	_claim_all_button = UiKit.make_button("Tüm Ödülleri Topla", _on_claim_all, false, 14, 40.0)
	_claim_all_button.custom_minimum_size.x = 240.0
	_claim_all_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_claim_all_button.add_theme_stylebox_override("normal", UiKit.make_style(COLOR_CLAIM.darkened(0.15), 6, COLOR_CLAIM.lightened(0.2), 1, 12, 4))
	_claim_all_button.add_theme_stylebox_override("hover", UiKit.make_style(COLOR_CLAIM, 6, Color.WHITE, 1, 12, 4))
	_claim_all_button.add_theme_stylebox_override("disabled", UiKit.make_style(Color(0.09, 0.10, 0.12), 6, UiKit.COLOR_BORDER, 1, 12, 4))
	_claim_all_button.add_theme_color_override("font_disabled_color", UiKit.COLOR_TEXT_DIM)
	header_row.add_child(_claim_all_button)
	_root.add_child(header)

	var tabs: HBoxContainer = HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	for tab: String in TABS:
		var button: Button = UiKit.make_button(String(TAB_NAMES[tab]), _on_tab_pressed.bind(tab), false, 14, 38.0)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tabs.add_child(button)
		_tab_buttons[tab] = button
	_root.add_child(tabs)

	_milestone_box = PanelContainer.new()
	_root.add_child(_milestone_box)

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0.0, 430.0)
	_root.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_list)


# ==============================================================================
# YENİLEME
# ==============================================================================
func _refresh_all() -> void:
	_refresh_queued = false
	if not is_inside_tree():
		return
	var state: Dictionary = GameState.missions
	var slots: Dictionary = MissionManager.get_slot_counts(GameState.get_vip_bonuses())
	var double_sponsor: bool = bool(GameState.get_vip_bonuses().get("double_sponsor_missions", false))
	_slot_label.text = "VIP %d  •  %d Günlük / %d Haftalık / %d %sSponsor  •  Bugünkü sponsor yenileme hakkı: %d" % [
		GameState.vip_level, int(slots["daily"]), int(slots["weekly"]), int(slots["sponsor"]), "Çift " if double_sponsor else "",
		int(state.get("sponsor_refreshes_left", 0))]

	var claimable: int = GameState.get_claimable_mission_count()
	_claim_all_button.text = "Tüm Ödülleri Topla (%d)" % claimable
	_claim_all_button.disabled = claimable <= 0

	for tab: String in TABS:
		var button: Button = _tab_buttons[tab]
		var count: int = MissionManager.count_claimable_in(state, tab)
		button.text = "%s%s" % [String(TAB_NAMES[tab]), "  [%d]" % count if count > 0 else ""]
		var active: bool = tab == _tab
		var base: Color = UiKit.COLOR_ACCENT if active else UiKit.COLOR_PANEL_LIGHT
		button.add_theme_stylebox_override("normal", UiKit.make_style(base, 6, COLOR_CLAIM if count > 0 else UiKit.COLOR_BORDER, 1 if count > 0 or not active else 0, 12, 4))
		button.add_theme_color_override("font_color", Color.WHITE if active else (COLOR_CLAIM if count > 0 else UiKit.COLOR_TEXT_DIM))

	_rebuild_milestone()
	_rebuild_list()


func _rebuild_milestone() -> void:
	for child: Node in _milestone_box.get_children():
		_milestone_box.remove_child(child)
		child.queue_free()
	_milestone_box.visible = _tab != "sponsor"
	if not _milestone_box.visible:
		return
	var config: Dictionary = MissionDatabase.get_milestone_config(_tab)
	var required: int = int(config.get("required", 3))
	var completed: int = MissionManager.count_completed(GameState.missions.get(_tab, []))
	var claimed: bool = bool(GameState.missions.get("%s_bonus_claimed" % _tab, false))
	var ready: bool = MissionManager.is_milestone_ready(GameState.missions, _tab)
	_milestone_box.add_theme_stylebox_override("panel", UiKit.make_style(Color(0.12, 0.10, 0.04) if ready else Color(0.08, 0.09, 0.12), 10, COLOR_GOLD if ready else UiKit.COLOR_BORDER, 2 if ready else 1, 14, 10))
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	_milestone_box.add_child(row)
	var info: VBoxContainer = VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 4)
	info.add_child(UiKit.make_label("%s  •  Tamamlanan: %d / %d" % [String(config.get("title", "")), mini(completed, required), required], 13, COLOR_GOLD, true))
	var bar: ProgressBar = _make_bar(float(mini(completed, required)) / float(required), COLOR_GOLD)
	info.add_child(bar)
	info.add_child(UiKit.make_label("Ödül: %s" % MissionDatabase.format_rewards(config.get("rewards", {})), 12, UiKit.COLOR_TEXT))
	row.add_child(info)
	var button: Button
	if claimed:
		button = _make_disabled_button("ALINDI ✓")
	elif ready:
		button = UiKit.make_button("BONUS SANDIĞI AL", _on_claim_milestone.bind(_tab), false, 14, 42.0)
		button.add_theme_stylebox_override("normal", UiKit.make_style(COLOR_GOLD, 6, Color.WHITE, 1, 12, 4))
		button.add_theme_stylebox_override("hover", UiKit.make_style(COLOR_GOLD.lightened(0.15), 6, Color.WHITE, 1, 12, 4))
		button.add_theme_color_override("font_color", Color(0.1, 0.07, 0.0))
	else:
		button = _make_disabled_button("%d görev daha" % (required - completed))
	button.custom_minimum_size = Vector2(200.0, 42.0)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(button)


func _rebuild_list() -> void:
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	var missions: Array = GameState.missions.get(_tab, [])
	if missions.is_empty():
		_list.add_child(UiKit.make_label("Bu sekmede görev yok.", 13, UiKit.COLOR_TEXT_DIM))
		return
	for value: Variant in missions:
		_list.add_child(_create_mission_card(value as Dictionary))


func _create_mission_card(mission: Dictionary) -> Control:
	var color: Color = MissionDatabase.get_mission_color(mission)
	var completed: bool = bool(mission.get("completed", false))
	var claimed: bool = bool(mission.get("claimed", false))
	var is_sponsor: bool = String(mission.get("category", "")) == "sponsor"

	var card: PanelContainer = PanelContainer.new()
	var style: StyleBoxFlat = UiKit.make_style(Color(0.10, 0.115, 0.155) if not claimed else Color(0.08, 0.085, 0.10), 8, COLOR_CLAIM if completed and not claimed else UiKit.COLOR_BORDER, 1, 12, 10)
	style.border_width_left = 7
	style.border_color = color if not claimed else color.darkened(0.5)
	if completed and not claimed:
		style.shadow_color = Color(COLOR_CLAIM.r, COLOR_CLAIM.g, COLOR_CLAIM.b, 0.25)
		style.shadow_size = 6
	card.add_theme_stylebox_override("panel", style)
	if claimed:
		card.modulate = Color(1.0, 1.0, 1.0, 0.65)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	card.add_child(row)

	var body: VBoxContainer = VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 4)
	row.add_child(body)

	var top: HBoxContainer = HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	if is_sponsor:
		top.add_child(_make_chip(String(mission.get("sponsor_name", "")).to_upper(), color, Color(0.05, 0.05, 0.07) if color.get_luminance() > 0.45 else Color.WHITE))
	var title: Label = UiKit.make_label(String(mission.get("title", "")), 15, UiKit.COLOR_TEXT, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	if is_sponsor:
		var tier: String = String(mission.get("tier", "Standart"))
		top.add_child(_make_chip(String(TIER_LABELS.get(tier, tier)), TIER_COLORS.get(tier, UiKit.COLOR_TEXT_DIM), Color(0.05, 0.05, 0.07)))
	body.add_child(top)

	var progress: int = int(mission.get("progress", 0))
	var target: int = int(mission.get("target", 1))
	var middle: HBoxContainer = HBoxContainer.new()
	middle.add_theme_constant_override("separation", 10)
	var description: Label = UiKit.make_label(String(mission.get("description", "")), 12, UiKit.COLOR_TEXT_DIM)
	description.custom_minimum_size = Vector2(300.0, 0.0)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	middle.add_child(description)
	var bar: ProgressBar = _make_bar(float(progress) / float(maxi(target, 1)), COLOR_CLAIM if completed else color)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	middle.add_child(bar)
	middle.add_child(UiKit.make_label("%d / %d" % [progress, target], 13, UiKit.COLOR_TEXT, true))
	body.add_child(middle)

	var rewards: HBoxContainer = HBoxContainer.new()
	rewards.add_theme_constant_override("separation", 6)
	var reward_data: Dictionary = mission.get("rewards", {})
	if int(reward_data.get("coins", 0)) > 0:
		rewards.add_child(_make_chip("+%s Para" % UiKit.format_number(int(reward_data["coins"])), Color(1.0, 0.78, 0.2, 0.2), Color(1.0, 0.78, 0.2)))
	if int(reward_data.get("diamonds", 0)) > 0:
		rewards.add_child(_make_chip("+%d Elmas" % int(reward_data["diamonds"]), Color(0.35, 0.8, 1.0, 0.2), Color(0.35, 0.8, 1.0)))
	for crate_id: Variant in reward_data.get("crates", []):
		var crate: Dictionary = CrateManager.get_crate_by_id(String(crate_id))
		var accent: Color = crate.get("accent", UiKit.COLOR_TEXT)
		rewards.add_child(_make_chip("+1 %s" % String(crate.get("name", crate_id)), Color(accent.r, accent.g, accent.b, 0.2), accent.lightened(0.2)))
	body.add_child(rewards)

	var actions: VBoxContainer = VBoxContainer.new()
	actions.custom_minimum_size = Vector2(170.0, 0.0)
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 6)
	row.add_child(actions)
	var uid: String = String(mission.get("uid", ""))
	if claimed:
		actions.add_child(_make_disabled_button("ALINDI ✓"))
		if is_sponsor:
			actions.add_child(UiKit.make_button("Yeni Sözleşme Al", _on_new_sponsor.bind(uid), true, 12, 32.0))
	elif completed:
		var claim: Button = UiKit.make_button("ÖDÜLÜ AL", _on_claim.bind(String(mission.get("category", _tab)), uid), false, 15, 42.0)
		claim.add_theme_stylebox_override("normal", UiKit.make_style(COLOR_CLAIM, 6, Color.WHITE, 1, 12, 4))
		claim.add_theme_stylebox_override("hover", UiKit.make_style(COLOR_CLAIM.lightened(0.15), 6, Color.WHITE, 1, 12, 4))
		claim.add_theme_color_override("font_color", Color(0.02, 0.08, 0.03))
		actions.add_child(claim)
	else:
		actions.add_child(_make_disabled_button("Devam Ediyor"))
		if is_sponsor and int(GameState.missions.get("sponsor_refreshes_left", 0)) > 0:
			actions.add_child(UiKit.make_button("Değiştir (%d hak)" % int(GameState.missions.get("sponsor_refreshes_left", 0)), _on_reroll.bind(uid), false, 12, 30.0))
	return card


# ==============================================================================
# ETKİLEŞİM
# ==============================================================================
func _on_tab_pressed(tab: String) -> void:
	_tab = tab
	_refresh_all()


func _on_claim_all() -> void:
	GameState.claim_all_ready_missions()


func _on_claim(category: String, uid: String) -> void:
	GameState.claim_mission_reward(category, uid)


func _on_claim_milestone(category: String) -> void:
	GameState.claim_milestone_bonus(category)


func _on_new_sponsor(uid: String) -> void:
	GameState.reroll_or_replace_sponsor(uid, true)


func _on_reroll(uid: String) -> void:
	GameState.reroll_or_replace_sponsor(uid, false)


# ==============================================================================
# YARDIMCILAR
# ==============================================================================
func _make_bar(ratio: float, color: Color) -> ProgressBar:
	var bar: ProgressBar = ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.value = clampf(ratio, 0.0, 1.0)
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0.0, 10.0)
	bar.add_theme_stylebox_override("background", UiKit.make_style(Color(0.0, 0.0, 0.0, 0.5), 3, UiKit.COLOR_TRANSPARENT, 0, 0, 0))
	bar.add_theme_stylebox_override("fill", UiKit.make_style(color, 3, UiKit.COLOR_TRANSPARENT, 0, 0, 0))
	return bar


func _make_chip(text: String, bg: Color, fg: Color) -> PanelContainer:
	var chip: PanelContainer = PanelContainer.new()
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.add_theme_stylebox_override("panel", UiKit.make_style(bg, 4, UiKit.COLOR_TRANSPARENT, 0, 7, 2))
	chip.add_child(UiKit.make_label(text, 11, fg, true))
	return chip


func _make_disabled_button(text: String) -> Button:
	var button: Button = UiKit.make_button(text, func() -> void: pass, false, 13, 36.0)
	button.disabled = true
	button.add_theme_stylebox_override("disabled", UiKit.make_style(Color(0.09, 0.10, 0.12), 6, UiKit.COLOR_BORDER, 1, 12, 4))
	button.add_theme_color_override("font_disabled_color", UiKit.COLOR_TEXT_DIM)
	return button
