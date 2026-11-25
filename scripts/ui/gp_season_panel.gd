class_name GPSeasonPanel
extends Control
## F1 AutoRace PC — Tam F1 GP Sezonu ekranı (Aşama 13). Yarış Modları içinde açılır.
##   • Üst: SEZON X • YARIŞ Y / 25 + geri dön
##   • Kayıtlı yarış ortası GP banner'ı (Devam Et / Kaydı Sil)
##   • Sıradaki GP kartı veya sezon sonu ödülü + yeni sezon
##   • 3 sekme: Takvim / Pilotlar Şampiyonası (22) / Takımlar Şampiyonası (11)

signal back_requested()

const COLOR_GOLD: Color = Color(1.0, 0.8, 0.18)
const COLOR_DONE: Color = Color(0.25, 0.92, 0.5)
const TAB_NAMES: Array[String] = ["Takvim", "Pilotlar Şampiyonası", "Takımlar Şampiyonası"]

var _root: VBoxContainer
var _refresh_queued: bool = false
var _tab: int = 0
var _confirm_delete_until: int = 0


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS
	_root = VBoxContainer.new()
	_root.add_theme_constant_override("separation", 10)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.minimum_size_changed.connect(update_minimum_size)
	add_child(_root)
	GameState.ensure_gp_season_initialized()
	EventBus.state_changed.connect(_queue_refresh)
	EventBus.gp_season_updated.connect(_queue_refresh)
	_refresh()


func _get_minimum_size() -> Vector2:
	if _root == null:
		return Vector2.ZERO
	return _root.get_combined_minimum_size()


func _queue_refresh() -> void:
	if _refresh_queued:
		return
	_refresh_queued = true
	_refresh.call_deferred()


func _refresh() -> void:
	_refresh_queued = false
	if not is_inside_tree():
		return
	for child: Node in _root.get_children():
		_root.remove_child(child)
		child.queue_free()
	var state: Dictionary = GameState.gp_season_state
	var calendar: Array = state.get("calendar", [])
	var round_index: int = int(state.get("round_index", 0))

	# Başlık
	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	var back: Button = UiKit.make_button("← Yarış Modları", func() -> void: back_requested.emit(), false, 13, 34.0)
	header.add_child(back)
	var title: Label = UiKit.make_label("F1 GP SEZONU %d  •  YARIŞ %d / %d" % [int(state.get("season_index", 1)), mini(round_index + 1, calendar.size()), calendar.size()], 20, UiKit.COLOR_TEXT, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	header.add_child(UiKit.make_label("Şampiyona sıran: P%d" % GPSeasonManager.get_player_rank(state), 15, COLOR_GOLD, true))
	_root.add_child(header)

	if GameState.has_saved_mid_race_gp():
		_root.add_child(_build_saved_banner())
	_root.add_child(_build_next_card(state))

	var tabs: HBoxContainer = HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	for i: int in range(TAB_NAMES.size()):
		var active: bool = i == _tab
		var button: Button = UiKit.make_button(TAB_NAMES[i], _on_tab.bind(i), active, 13, 32.0)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tabs.add_child(button)
	_root.add_child(tabs)
	match _tab:
		0:
			_root.add_child(_build_calendar(calendar, round_index))
		1:
			_root.add_child(_build_driver_standings(state))
		2:
			_root.add_child(_build_team_standings(state))


func _on_tab(index: int) -> void:
	_tab = index
	_refresh()


func _build_saved_banner() -> Control:
	var saved: Dictionary = GameState.get_saved_mid_race_gp()
	var panel: PanelContainer = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.make_style(Color(0.05, 0.12, 0.08), 10, COLOR_DONE, 2, 14, 10))
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	panel.add_child(row)
	var info: VBoxContainer = VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_child(UiKit.make_label("KAYDEDİLMİŞ GP YARIŞI", 14, COLOR_DONE, true))
	var race_type: String = String((saved.get("race_config", {}) as Dictionary).get("race_type", "gp"))
	info.add_child(_clip(UiKit.make_label("%s  •  Tur %d / %d  •  %s  •  Kayıt: %s" % [String(saved.get("track_name", "")), int(saved.get("lap", 1)), int(saved.get("total_laps", 1)),
		"Sezon yarışı" if race_type == "gp_season" else "Tekil GP", String(saved.get("saved_at", ""))], 12, UiKit.COLOR_TEXT_DIM)))
	row.add_child(info)
	row.add_child(UiKit.make_button("YARIŞA DEVAM ET", func() -> void: GameState.resume_saved_mid_race_gp(), true, 14, 40.0))
	var confirming: bool = Time.get_ticks_msec() < _confirm_delete_until
	row.add_child(UiKit.make_button("Emin misin? Sil" if confirming else "Kaydı Sil", _on_delete_saved, false, 13, 40.0))
	return panel


func _on_delete_saved() -> void:
	if Time.get_ticks_msec() < _confirm_delete_until:
		_confirm_delete_until = 0
		GameState.clear_saved_mid_race_gp()
	else:
		_confirm_delete_until = Time.get_ticks_msec() + 5000
		_refresh()


func _build_next_card(state: Dictionary) -> Control:
	var panel: PanelContainer = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.make_style(UiKit.COLOR_PANEL, 10, UiKit.COLOR_ACCENT, 2, 16, 12))
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)
	var info: VBoxContainer = VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(info)
	if not GPSeasonManager.is_season_finished(state):
		var next: Dictionary = GPSeasonManager.get_current_round(state)
		info.add_child(UiKit.make_label("SIRADAKİ GP • YARIŞ %d" % int(next.get("round", 1)), 13, UiKit.COLOR_TEXT_DIM, true))
		info.add_child(UiKit.make_label("%s  (%s)" % [String(next.get("name", "")), String(next.get("country", ""))], 20, UiKit.COLOR_TEXT, true))
		var desc: Label = UiKit.make_label("%d Tur • 22 Araç • Lastik & Pit • Kazalar, VSC, Güvenlik Aracı, Kırmızı Bayrak • Puanlar: 25-18-15-12-10-8-6-4-2-1 (+1 en hızlı tur)" % int(next.get("laps", 50)), 12, UiKit.COLOR_TEXT_DIM)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.custom_minimum_size.x = 200.0
		info.add_child(desc)
		var start: Button = UiKit.make_button("SIRADAKİ GP'Yİ BAŞLAT", func() -> void: GameState.launch_race(GameState.make_gp_season_race_config()), true, 16, 48.0)
		start.custom_minimum_size.x = 280.0
		row.add_child(start)
		return panel
	var rank: int = GPSeasonManager.get_player_rank(state)
	var rewards: Dictionary = GPSeasonManager.get_season_championship_rewards(rank)
	info.add_child(UiKit.make_label("SEZON TAMAMLANDI — %s" % String(rewards.get("title", "")), 20, COLOR_GOLD, true))
	var crate_parts: PackedStringArray = PackedStringArray()
	var crates: Dictionary = rewards.get("crates", {})
	for crate_id: String in crates.keys():
		crate_parts.append("%d× %s" % [int(crates[crate_id]), String(CrateManager.get_crate_by_id(crate_id).get("name", crate_id))])
	info.add_child(UiKit.make_label("Ödül: %s Para • %d Elmas • %s" % [UiKit.format_number(int(rewards.get("coins", 0))), int(rewards.get("diamonds", 0)), ", ".join(crate_parts)], 13, UiKit.COLOR_TEXT))
	if GameState.can_claim_gp_season_rewards():
		var claim: Button = UiKit.make_button("ŞAMPİYONLUK ÖDÜLÜNÜ AL", func() -> void: GameState.claim_gp_season_rewards(), true, 15, 46.0)
		claim.custom_minimum_size.x = 260.0
		row.add_child(claim)
	else:
		info.add_child(UiKit.make_label("✓ Ödül alındı", 12, COLOR_DONE, true))
		var new_season: Button = UiKit.make_button("YENİ SEZON BAŞLAT", func() -> void: GameState.start_new_gp_season(), true, 15, 46.0)
		new_season.custom_minimum_size.x = 240.0
		row.add_child(new_season)
	return panel


func _build_calendar(calendar: Array, round_index: int) -> Control:
	var grid: GridContainer = GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	for i: int in range(calendar.size()):
		var round_data: Dictionary = calendar[i]
		var done: bool = bool(round_data.get("completed", false))
		var current: bool = i == round_index
		var border: Color = COLOR_DONE if done else (UiKit.COLOR_ACCENT if current else UiKit.COLOR_BORDER)
		var cell: PanelContainer = PanelContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_stylebox_override("panel", UiKit.make_style(UiKit.COLOR_PANEL_LIGHT if not current else Color(0.14, 0.1, 0.12), 6, border, 2 if current else 1, 8, 5))
		var box: VBoxContainer = VBoxContainer.new()
		box.add_theme_constant_override("separation", 1)
		cell.add_child(box)
		box.add_child(_clip(UiKit.make_label("%d. %s" % [int(round_data.get("round", i + 1)), String(round_data.get("name", ""))], 12, UiKit.COLOR_TEXT, true)))
		var status: String
		var color: Color = UiKit.COLOR_TEXT_DIM
		if done:
			status = "P%d • +%d puan" % [int(round_data.get("player_position", 0)), int(round_data.get("player_points", 0))]
			color = COLOR_DONE
		elif current:
			status = "SIRADAKİ • %d tur" % int(round_data.get("laps", 50))
			color = UiKit.COLOR_ACCENT
		else:
			status = "%s • %d tur" % [String(round_data.get("country", "")), int(round_data.get("laps", 50))]
		box.add_child(_clip(UiKit.make_label(status, 11, color)))
		if done and not String(round_data.get("winner", "")).is_empty():
			box.add_child(_clip(UiKit.make_label("Kazanan: %s" % String(round_data["winner"]), 10, UiKit.COLOR_TEXT_DIM)))
		grid.add_child(cell)
	return grid


func _build_driver_standings(state: Dictionary) -> Control:
	var table: VBoxContainer = VBoxContainer.new()
	table.add_theme_constant_override("separation", 2)
	table.add_child(_make_row("P", "PİLOT", "TAKIM", "GALİBİYET", "PODYUM", "PUAN", Color(0, 0, 0, 0), false, true))
	var sorted: Array[Dictionary] = GPSeasonManager.get_sorted_driver_standings(state)
	for i: int in range(sorted.size()):
		var row: Dictionary = sorted[i]
		table.add_child(_make_row("%d" % (i + 1), "%s  %s" % [String(row.get("short_name", "")), String(row.get("name", ""))], String(row.get("team", "")),
			"%d" % int(row.get("wins", 0)), "%d" % int(row.get("podiums", 0)), "%d" % int(row.get("points", 0)),
			Color.html(String(row.get("color", "ffffff"))), bool(row.get("is_player", false)), false))
	return table


func _build_team_standings(state: Dictionary) -> Control:
	var table: VBoxContainer = VBoxContainer.new()
	table.add_theme_constant_override("separation", 2)
	table.add_child(_make_row("P", "TAKIM", "", "GALİBİYET", "", "PUAN", Color(0, 0, 0, 0), false, true))
	var sorted: Array[Dictionary] = GPSeasonManager.get_sorted_team_standings(state)
	for i: int in range(sorted.size()):
		var row: Dictionary = sorted[i]
		table.add_child(_make_row("%d" % (i + 1), String(row.get("name", "")), "", "%d" % int(row.get("wins", 0)), "", "%d" % int(row.get("points", 0)),
			Color.html(String(row.get("color", "ffffff"))), bool(row.get("is_player_team", false)), false))
	return table


func _make_row(pos: String, main: String, team: String, wins: String, podiums: String, points: String, strip_color: Color, highlight: bool, header: bool) -> Control:
	var panel: PanelContainer = PanelContainer.new()
	var bg: Color = Color(0.0, 0.0, 0.0, 0.0) if header else (Color(0.25, 0.18, 0.04) if highlight else UiKit.COLOR_PANEL_LIGHT)
	panel.add_theme_stylebox_override("panel", UiKit.make_style(bg, 4, COLOR_GOLD if highlight else UiKit.COLOR_TRANSPARENT, 1 if highlight else 0, 8, 3))
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	panel.add_child(row)
	var font_size: int = 11 if header else 13
	var color: Color = UiKit.COLOR_TEXT_DIM if header else (COLOR_GOLD if highlight else UiKit.COLOR_TEXT)
	var p: Label = UiKit.make_label(pos, font_size, color, true)
	p.custom_minimum_size.x = 32.0
	row.add_child(p)
	var strip: ColorRect = ColorRect.new()
	strip.color = strip_color
	strip.custom_minimum_size = Vector2(4.0, 16.0)
	row.add_child(strip)
	var name_label: Label = UiKit.make_label(main, font_size, color, true)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_label)
	var team_label: Label = UiKit.make_label(team, font_size, UiKit.COLOR_TEXT_DIM)
	team_label.custom_minimum_size.x = 210.0
	row.add_child(team_label)
	for value: String in [wins, podiums]:
		var label: Label = UiKit.make_label(value, font_size, color)
		label.custom_minimum_size.x = 80.0
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(label)
	var pts: Label = UiKit.make_label(points, font_size + 1, COLOR_GOLD if not header else color, true)
	pts.custom_minimum_size.x = 60.0
	pts.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(pts)
	return panel


func _clip(label: Label) -> Label:
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.custom_minimum_size.x = 60.0
	return label
