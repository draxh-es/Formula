class_name LeaguesPanel
extends Control
## F1 AutoRace PC — Ligler sekmesi (Aşama 11).
##   • Üst özet: mevcut lig rozeti, kupa, sonraki lige kalan, ilerleme çubuğu, ödül çarpanı, Lig Yarışı Başlat
##   • Sol: 7 lig kademesi + tek seferlik yükselme ödülleri (ÖDÜLÜ AL / ALINDI ✓)
##   • Sağ: 20 kişilik deterministik lig liderlik tablosu (oyuncu sarı vurgulu, yükselme / düşme bölgeleri)

const COLOR_CLAIM: Color = Color(0.2, 0.85, 0.45)
const COLOR_PROMOTION: Color = Color(0.25, 0.92, 0.5)
const COLOR_DEMOTION: Color = Color(1.0, 0.32, 0.28)

var _root: VBoxContainer
var _refresh_queued: bool = false
var _summary: PanelContainer
var _league_list: VBoxContainer
var _board: VBoxContainer
var _board_title: Label
var _view_league: int = -1


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS
	_root = VBoxContainer.new()
	_root.add_theme_constant_override("separation", 12)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.minimum_size_changed.connect(update_minimum_size)
	add_child(_root)
	_summary = PanelContainer.new()
	_root.add_child(_summary)
	var body: HBoxContainer = HBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	_root.add_child(body)

	var left: PanelContainer = _panel()
	left.custom_minimum_size = Vector2(400.0, 0.0)
	_league_list = VBoxContainer.new()
	_league_list.add_theme_constant_override("separation", 6)
	left.add_child(_league_list)
	body.add_child(left)

	var right: PanelContainer = _panel()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var right_box: VBoxContainer = VBoxContainer.new()
	right_box.add_theme_constant_override("separation", 6)
	right.add_child(right_box)
	_board_title = UiKit.make_label("", 14, UiKit.COLOR_TEXT, true)
	right_box.add_child(_board_title)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0.0, 470.0)
	right_box.add_child(scroll)
	_board = VBoxContainer.new()
	_board.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_board.add_theme_constant_override("separation", 2)
	scroll.add_child(_board)
	body.add_child(right)

	EventBus.state_changed.connect(_queue_refresh)
	EventBus.trophies_changed.connect(func(_t: int, _d: int) -> void: _queue_refresh())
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
	if _view_league < 0:
		_view_league = GameState.get_current_league_index()
	_rebuild_summary()
	_rebuild_leagues()
	_rebuild_board()


func _rebuild_summary() -> void:
	_clear(_summary)
	var index: int = GameState.get_current_league_index()
	var league: Dictionary = LeagueManager.get_league(index)
	var color: Color = league.get("color", UiKit.COLOR_TEXT)
	_summary.add_theme_stylebox_override("panel", UiKit.make_style(Color(0.08, 0.09, 0.12), 10, color, 2, 16, 12))
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	_summary.add_child(row)
	var badge: PanelContainer = PanelContainer.new()
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.add_theme_stylebox_override("panel", UiKit.make_style(Color(color.r, color.g, color.b, 0.2), 10, color, 2, 18, 10))
	badge.add_child(UiKit.make_label(_upper_tr(String(league.get("name", ""))), 28, color, true))
	row.add_child(badge)
	var info: VBoxContainer = VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 4)
	var progress: Dictionary = LeagueManager.get_progress_to_next(GameState.trophies)
	info.add_child(UiKit.make_label("%d KUPA  •  Lig Para Ödül Çarpanı ×%.2f" % [GameState.trophies, float(league.get("reward_multiplier", 1.0))], 16, UiKit.COLOR_TEXT, true))
	if int(progress["next_index"]) >= 0:
		info.add_child(UiKit.make_label("%s Lig'e %d kupa kaldı" % [LeagueManager.get_league_name(int(progress["next_index"])), int(progress["remaining"])], 12, UiKit.COLOR_TEXT_DIM))
	else:
		info.add_child(UiKit.make_label("En üst lig: Şampiyon!", 12, color, true))
	var bar: ProgressBar = ProgressBar.new()
	bar.max_value = 1.0
	bar.value = float(progress["ratio"])
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0.0, 10.0)
	bar.add_theme_stylebox_override("background", UiKit.make_style(Color(0.0, 0.0, 0.0, 0.5), 3, UiKit.COLOR_TRANSPARENT, 0, 0, 0))
	bar.add_theme_stylebox_override("fill", UiKit.make_style(color, 3, UiKit.COLOR_TRANSPARENT, 0, 0, 0))
	info.add_child(bar)
	row.add_child(info)
	var start: Button = UiKit.make_button("Lig Yarışı Başlat", func() -> void: GameState.launch_race(GameState.make_league_race_config()), true, 15, 46.0)
	start.custom_minimum_size.x = 220.0
	start.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(start)


func _rebuild_leagues() -> void:
	_clear(_league_list)
	_league_list.add_child(UiKit.make_label("7 LİG KADEMESİ & YÜKSELME ÖDÜLLERİ", 13, UiKit.COLOR_TEXT, true))
	var current: int = GameState.get_current_league_index()
	for index: int in range(LeagueManager.get_league_count()):
		var league: Dictionary = LeagueManager.get_league(index)
		var color: Color = league.get("color", UiKit.COLOR_TEXT)
		var card: PanelContainer = PanelContainer.new()
		var style: StyleBoxFlat = UiKit.make_style(Color(0.13, 0.15, 0.2) if index == current else Color(0.09, 0.10, 0.13), 6, color, 0, 10, 6)
		style.border_width_left = 5
		card.add_theme_stylebox_override("panel", style)
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		card.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
				_view_league = index
				_refresh_all())
		card.set_meta("pad_key", "league:%d" % index)
		PadInput.make_clickable(card, func() -> void:
			_view_league = index
			_refresh_all())
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		card.add_child(row)
		var text_box: VBoxContainer = VBoxContainer.new()
		text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text_box.add_child(UiKit.make_label("%s Lig%s" % [String(league["name"]), "  (MEVCUT)" if index == current else ""], 13, color, true))
		var reward: Dictionary = LeagueManager.get_league_promotion_reward(index)
		var detail: String = "%s+ kupa  •  ×%.2f ödül" % [UiKit.format_number(int(league["trophy_threshold"])), float(league["reward_multiplier"])]
		if not reward.is_empty():
			detail += "\nİlk ulaşma: %s" % MissionDatabase.format_rewards(reward)
		var detail_label: Label = UiKit.make_label(detail, 10, UiKit.COLOR_TEXT_DIM)
		detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text_box.add_child(detail_label)
		row.add_child(text_box)
		if index >= 1:
			var button: Button
			if GameState.claimed_league_rewards.has(index):
				button = _disabled("ALINDI ✓")
			elif GameState.can_claim_league_reward(index):
				button = UiKit.make_button("ÖDÜLÜ AL", func() -> void: GameState.claim_league_promotion_reward(index), false, 12, 32.0)
				button.add_theme_stylebox_override("normal", UiKit.make_style(COLOR_CLAIM, 6, Color.WHITE, 1, 10, 3))
				button.add_theme_color_override("font_color", Color(0.02, 0.08, 0.03))
			else:
				button = _disabled("Kilitli")
			button.custom_minimum_size = Vector2(110.0, 32.0)
			button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(button)
		_ignore_labels(text_box)
		_league_list.add_child(card)


func _rebuild_board() -> void:
	_clear(_board)
	var index: int = _view_league
	var stats: Dictionary = GameState.calculate_base_car_stats()
	var driver: Dictionary = GameState.get_active_driver_data()
	var in_league: bool = index == GameState.get_current_league_index()
	_board_title.text = "%s LİGİ LİDERLİK TABLOSU%s" % [_upper_tr(LeagueManager.get_league_name(index)), "" if in_league else "  (önizleme)"]
	var player_trophies: int = GameState.trophies if in_league else -1
	var rows: Array[Dictionary] = LeagueManager.get_league_leaderboard(index, GameState.player_name, player_trophies, int(stats.get("total_pr", 0)), String(driver.get("short_name", "")))
	_board.add_child(_row({"rank": "#", "driver_short": "PİLOT", "name": "OYUNCU", "pr": "PR", "trophies": "KUPA"}, true, false, ""))
	for entry: Dictionary in rows:
		if bool(entry["is_player"]) and not in_league:
			continue
		_board.add_child(_row(entry, false, bool(entry["is_player"]), String(entry["zone"])))


func _row(entry: Dictionary, header: bool, is_player: bool, zone: String) -> Control:
	var panel: PanelContainer = PanelContainer.new()
	var bg: Color = UiKit.COLOR_PLAYER if is_player else (Color(0, 0, 0, 0) if header else Color(0.09, 0.10, 0.13))
	var style: StyleBoxFlat = UiKit.make_style(bg, 4, UiKit.COLOR_TRANSPARENT, 0, 8, 3)
	if zone == "promotion":
		style.border_width_left = 4
		style.border_color = COLOR_PROMOTION
	elif zone == "demotion":
		style.border_width_left = 4
		style.border_color = COLOR_DEMOTION
	panel.add_theme_stylebox_override("panel", style)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	panel.add_child(row)
	var color: Color = UiKit.COLOR_PLAYER_TEXT if is_player else (UiKit.COLOR_TEXT_DIM if header else UiKit.COLOR_TEXT)
	var size: int = 11 if header else 13
	var cells: Array = [[str(entry["rank"]), 34.0], [str(entry["driver_short"]), 52.0], [str(entry["name"]), 0.0], [str(entry["pr"]), 70.0], [str(entry["trophies"]), 70.0]]
	for i: int in range(cells.size()):
		var label: Label = UiKit.make_label(String(cells[i][0]), size, color, true)
		if float(cells[i][1]) > 0.0:
			label.custom_minimum_size = Vector2(float(cells[i][1]), 0.0)
		else:
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			label.clip_text = true
		if i >= 3:
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(label)
	return panel


func _panel() -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.make_style(Color(0.08, 0.09, 0.12), 10, UiKit.COLOR_BORDER, 1, 14, 12))
	return panel


func _disabled(text: String) -> Button:
	var button: Button = UiKit.make_button(text, func() -> void: pass, false, 12, 32.0)
	button.disabled = true
	button.add_theme_stylebox_override("disabled", UiKit.make_style(Color(0.09, 0.10, 0.12), 6, UiKit.COLOR_BORDER, 1, 10, 3))
	button.add_theme_color_override("font_disabled_color", COLOR_CLAIM if text.begins_with("ALINDI") else UiKit.COLOR_TEXT_DIM)
	return button


func _upper_tr(text: String) -> String:
	return text.replace("i", "İ").replace("ı", "I").to_upper()


func _clear(node: Node) -> void:
	for child: Node in node.get_children():
		node.remove_child(child)
		child.queue_free()


func _ignore_labels(node: Node) -> void:
	if node is Control:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child: Node in node.get_children():
		_ignore_labels(child)
