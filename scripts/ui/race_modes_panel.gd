class_name RaceModesPanel
extends Control
## F1 AutoRace PC — Yarış Modları merkezi (Aşama 11).
##
##   • Üst: Hızlı Lig Yarışı (5 tur / 8 araç / rastgele pist) + Gerçek GP Mücadelesi (40–60 tur / 22 araç)
##   • Alt: 30 Aşamalı Kariyer Yolu (6 bölüm sekmesi, 5 aşama kartı, seçili aşamayı başlat)
##   • En alt: 25 Pisti 3D İncele / Serbest Sürüş Testi yardımcı butonları

const TRACK_PREVIEW_SCENE: String = "res://scenes/track_preview.tscn"
const TEST_DRIVE_SCENE: String = "res://scenes/test_drive.tscn"
const COLOR_GOLD: Color = Color(1.0, 0.8, 0.18)
const COLOR_DONE: Color = Color(0.25, 0.92, 0.5)
const COLOR_WARN: Color = Color(1.0, 0.6, 0.15)

var _root: VBoxContainer
var _refresh_queued: bool = false
var _chapter: int = 0
var _selected_stage: int = 1
var _top_row: HBoxContainer
var _chapter_buttons: Array[Button] = []
var _stages_row: HBoxContainer
var _stage_detail: PanelContainer
var _season_panel: GPSeasonPanel


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS
	_selected_stage = GameState.career_stage
	_chapter = CareerDatabase.get_chapter_index(_selected_stage)
	_build_ui()
	EventBus.state_changed.connect(_queue_refresh)
	_refresh_all()
	# Aşama 13: yarış sonucundaki "Sezon Ekranına Dön" doğrudan sezon görünümünü açar.
	if GameState.requested_race_modes_view == "season":
		GameState.requested_race_modes_view = ""
		_open_season.call_deferred()


func _get_minimum_size() -> Vector2:
	if _season_panel != null:
		return _season_panel.get_combined_minimum_size()
	if _root == null:
		return Vector2.ZERO
	return _root.get_combined_minimum_size()


func _queue_refresh() -> void:
	if _refresh_queued:
		return
	_refresh_queued = true
	_refresh_all.call_deferred()


func _build_ui() -> void:
	_root = VBoxContainer.new()
	_root.add_theme_constant_override("separation", 12)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.minimum_size_changed.connect(update_minimum_size)
	add_child(_root)

	_top_row = HBoxContainer.new()
	_top_row.add_theme_constant_override("separation", 12)
	_root.add_child(_top_row)

	var career_header: HBoxContainer = HBoxContainer.new()
	var career_title: Label = UiKit.make_label("30 AŞAMALI KARİYER YOLU", 15, UiKit.COLOR_TEXT, true)
	career_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	career_header.add_child(career_title)
	career_header.add_child(UiKit.make_label("Her aşama: 5 tur • 8 araç • Rastgele Pist (25 Pist)", 12, UiKit.COLOR_TEXT_DIM))
	_root.add_child(career_header)

	var tabs: HBoxContainer = HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	for i: int in range(CareerDatabase.CHAPTERS.size()):
		var first: int = i * CareerDatabase.STAGES_PER_CHAPTER + 1
		var button: Button = UiKit.make_button("%d–%d" % [first, first + CareerDatabase.STAGES_PER_CHAPTER - 1], _on_chapter_pressed.bind(i), false, 13, 32.0)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tabs.add_child(button)
		_chapter_buttons.append(button)
	_root.add_child(tabs)

	_stages_row = HBoxContainer.new()
	_stages_row.add_theme_constant_override("separation", 8)
	_root.add_child(_stages_row)

	_stage_detail = PanelContainer.new()
	_root.add_child(_stage_detail)

	var helpers: HBoxContainer = HBoxContainer.new()
	helpers.add_theme_constant_override("separation", 8)
	helpers.add_child(UiKit.make_label("Yardımcı araçlar:", 12, UiKit.COLOR_TEXT_DIM))
	helpers.add_child(UiKit.make_button("25 Pisti 3D İncele", func() -> void: get_tree().change_scene_to_file(TRACK_PREVIEW_SCENE), false, 12, 30.0))
	helpers.add_child(UiKit.make_button("Serbest Sürüş Testi", func() -> void: get_tree().change_scene_to_file(TEST_DRIVE_SCENE), false, 12, 30.0))
	_root.add_child(helpers)


func _refresh_all() -> void:
	_refresh_queued = false
	if not is_inside_tree():
		return
	_rebuild_top()
	for i: int in range(_chapter_buttons.size()):
		var active: bool = i == _chapter
		var button: Button = _chapter_buttons[i]
		var unlocked: bool = GameState.is_career_stage_unlocked(i * CareerDatabase.STAGES_PER_CHAPTER + 1)
		button.text = "%s  %d–%d" % ["" if unlocked else "🔒", i * 5 + 1, i * 5 + 5] if not unlocked else "Bölüm %d  •  %d–%d" % [i + 1, i * 5 + 1, i * 5 + 5]
		var base: Color = UiKit.COLOR_ACCENT if active else UiKit.COLOR_PANEL_LIGHT
		button.add_theme_stylebox_override("normal", UiKit.make_style(base, 6, UiKit.COLOR_BORDER, 0 if active else 1, 10, 3))
		button.add_theme_color_override("font_color", Color.WHITE if active else (UiKit.COLOR_TEXT if unlocked else UiKit.COLOR_TEXT_DIM))
	_rebuild_stages()
	_rebuild_detail()


# ==============================================================================
# ÜST MOD KARTLARI
# ==============================================================================
func _rebuild_top() -> void:
	_clear(_top_row)
	var league: Dictionary = GameState.get_current_league()
	var league_color: Color = league.get("color", UiKit.COLOR_TEXT)
	var pace: Dictionary = LeagueManager.get_league_ai_pace_range(GameState.get_current_league_index())

	var league_card: PanelContainer = _make_card(league_color)
	var lv: VBoxContainer = league_card.get_child(0) as VBoxContainer
	lv.add_child(UiKit.make_label("HIZLI LİG YARIŞI", 16, UiKit.COLOR_TEXT, true))
	lv.add_child(UiKit.make_label("5 Tur • 8 Araç • Rastgele Pist", 12, UiKit.COLOR_TEXT_DIM))
	lv.add_child(UiKit.make_label("%s Lig  •  %d Kupa  •  Ödül ×%.2f" % [String(league.get("name", "")), GameState.trophies, float(league.get("reward_multiplier", 1.0))], 13, league_color, true))
	lv.add_child(UiKit.make_label("AI seviyesi: tempo %.3f – %.3f" % [float(pace["ai_pace_min"]), float(pace["ai_pace_max"])], 12, UiKit.COLOR_TEXT_DIM))
	var filler: Control = Control.new()
	filler.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lv.add_child(filler)
	lv.add_child(UiKit.make_button("LİG YARIŞI BAŞLAT", func() -> void: GameState.launch_race(GameState.make_league_race_config()), true, 15, 44.0))
	_top_row.add_child(league_card)

	var gp_card: PanelContainer = _make_card(UiKit.COLOR_ACCENT)
	var gv: VBoxContainer = gp_card.get_child(0) as VBoxContainer
	gv.add_child(UiKit.make_label("GERÇEK GP MÜCADELESİ", 16, UiKit.COLOR_TEXT, true))
	gv.add_child(UiKit.make_label("40–60 Tur • 22 Araç • Yumuşak/Orta/Sert Lastik Stratejisi & Pit Stop AKTİF • 5 Turda Bir Kart • 4x–6x Yüksek Gelir", 12, UiKit.COLOR_TEXT_DIM))
	_add_gp_extras(gv)
	var gp_filler: Control = Control.new()
	gp_filler.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gv.add_child(gp_filler)
	var gp_buttons: HBoxContainer = HBoxContainer.new()
	gp_buttons.add_theme_constant_override("separation", 8)
	var random_gp: Button = UiKit.make_button("Rastgele Pist GP", func() -> void: GameState.launch_race(_gp_config("random")), true, 14, 44.0)
	random_gp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gp_buttons.add_child(random_gp)
	var istanbul: Button = UiKit.make_button("İstanbul Park GP", func() -> void: GameState.launch_race(_gp_config("istanbul_park")), false, 14, 44.0)
	istanbul.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gp_buttons.add_child(istanbul)
	gv.add_child(gp_buttons)
	_top_row.add_child(gp_card)


## GP kartı ek butonları (Aşama 13): tam sezon + kayıtlı GP'ye devam.
func _add_gp_extras(parent: VBoxContainer) -> void:
	parent.add_child(UiKit.make_label("Kazalar • Sarı Bayrak • VSC • Güvenlik Aracı • Kırmızı Bayrak • ESC ile Kaydet & Devam Et", 11, COLOR_WARN))
	GameState.ensure_gp_season_initialized()
	var state: Dictionary = GameState.gp_season_state
	var season_button: Button = UiKit.make_button("Tam F1 GP Sezonu (25 Yarış • Puan Durumu)  —  Sezon %d, Yarış %d/%d" % [
		int(state.get("season_index", 1)), mini(int(state.get("round_index", 0)) + 1, 25), (state.get("calendar", []) as Array).size()], _open_season, true, 13, 38.0)
	parent.add_child(season_button)
	if GameState.has_saved_mid_race_gp():
		var saved: Dictionary = GameState.get_saved_mid_race_gp()
		parent.add_child(UiKit.make_button("Kaydedilmiş GP'ye Devam Et (Tur %d/%d • %s)" % [int(saved.get("lap", 1)), int(saved.get("total_laps", 1)), String(saved.get("track_name", ""))],
			func() -> void: GameState.resume_saved_mid_race_gp(), false, 13, 36.0))


# ==============================================================================
# GP SEZONU GÖRÜNÜMÜ (Aşama 13)
# ==============================================================================
func _open_season() -> void:
	if _season_panel != null:
		return
	_root.visible = false
	_season_panel = GPSeasonPanel.new()
	_season_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_season_panel.back_requested.connect(_close_season)
	_season_panel.minimum_size_changed.connect(update_minimum_size)
	add_child(_season_panel)
	update_minimum_size()


func _close_season() -> void:
	if _season_panel != null:
		_season_panel.queue_free()
		_season_panel = null
	_root.visible = true
	update_minimum_size()
	_queue_refresh()


func _gp_config(track_id: String) -> Dictionary:
	return {"mode": "grand_prix", "race_type": "gp", "track_id": track_id, "car_count": 22, "total_laps": -1}


# ==============================================================================
# KARİYER
# ==============================================================================
func _rebuild_stages() -> void:
	_clear(_stages_row)
	var first: int = _chapter * CareerDatabase.STAGES_PER_CHAPTER + 1
	for stage_number: int in range(first, first + CareerDatabase.STAGES_PER_CHAPTER):
		_stages_row.add_child(_create_stage_card(CareerDatabase.get_stage(stage_number)))


func _create_stage_card(stage: Dictionary) -> Control:
	var number: int = int(stage["stage"])
	var cleared: bool = number <= GameState.highest_career_stage_cleared
	var unlocked: bool = GameState.is_career_stage_unlocked(number)
	var is_next: bool = number == GameState.highest_career_stage_cleared + 1
	var is_boss: bool = bool(stage["is_boss"])
	var selected: bool = number == _selected_stage
	var accent: Color = COLOR_GOLD if is_boss else (COLOR_DONE if cleared else (UiKit.COLOR_PLAYER if is_next else UiKit.COLOR_BORDER))

	var card: PanelContainer = PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(0.0, 150.0)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if unlocked else Control.CURSOR_ARROW
	var style: StyleBoxFlat = UiKit.make_style(Color(0.15, 0.17, 0.22) if selected else Color(0.09, 0.10, 0.135), 8, accent, 3 if selected else 2, 10, 8)
	if is_next or (is_boss and unlocked):
		style.shadow_color = Color(accent.r, accent.g, accent.b, 0.35)
		style.shadow_size = 8
	card.add_theme_stylebox_override("panel", style)
	if not unlocked:
		card.modulate = Color(0.6, 0.6, 0.65, 0.8)
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 3)
	card.add_child(vbox)
	vbox.add_child(UiKit.make_label("AŞAMA %d" % number, 12, accent if unlocked else UiKit.COLOR_TEXT_DIM, true))
	var title: Label = UiKit.make_label(String(stage["title"]), 13, UiKit.COLOR_TEXT, true)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.custom_minimum_size = Vector2(130.0, 0.0)
	vbox.add_child(title)
	if is_boss:
		var boss: Dictionary = DriverDatabase.get_driver_by_id(String(stage["boss_driver_id"]))
		vbox.add_child(_chip("★ BOSS: %s" % String(boss.get("name", "")), COLOR_GOLD, Color(0.08, 0.06, 0.0)))
	var filler: Control = Control.new()
	filler.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(filler)
	if cleared:
		vbox.add_child(UiKit.make_label("TAMAMLANDI ✓", 12, COLOR_DONE, true))
	elif is_next:
		vbox.add_child(UiKit.make_label("SIRADAKİ AŞAMA", 12, UiKit.COLOR_PLAYER, true))
	else:
		vbox.add_child(UiKit.make_label("KİLİTLİ", 12, UiKit.COLOR_TEXT_DIM, true))
	_ignore_mouse(vbox)
	if unlocked:
		card.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
				_selected_stage = number
				_refresh_all())
	return card


func _rebuild_detail() -> void:
	_clear(_stage_detail)
	var stage: Dictionary = CareerDatabase.get_stage(_selected_stage)
	var unlocked: bool = GameState.is_career_stage_unlocked(_selected_stage)
	var cleared: bool = _selected_stage <= GameState.highest_career_stage_cleared
	var is_boss: bool = bool(stage["is_boss"])
	var accent: Color = COLOR_GOLD if is_boss else UiKit.COLOR_ACCENT
	_stage_detail.add_theme_stylebox_override("panel", UiKit.make_style(Color(0.08, 0.09, 0.12), 10, accent.darkened(0.2), 1, 16, 12))
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	_stage_detail.add_child(row)
	var info: VBoxContainer = VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 3)
	info.add_child(UiKit.make_label("%s  •  AŞAMA %d / %d  •  %s" % [String(stage["chapter_name"]), _selected_stage, CareerDatabase.TOTAL_STAGES, String(stage["title"])], 15, UiKit.COLOR_TEXT, true))
	var player_pr: int = int(GameState.calculate_base_car_stats().get("total_pr", 0))
	var recommended: int = int(stage["recommended_pr"])
	info.add_child(UiKit.make_label("Önerilen PR: %d  (Senin PR: %d)" % [recommended, player_pr], 13, COLOR_DONE if player_pr >= recommended else COLOR_WARN, true))
	info.add_child(UiKit.make_label("Geçiş Hedefi: %s  •  AI Temposu: %.3f – %.3f  •  Rastgele Pist (25 Pist)" % [
		CareerDatabase.get_pass_text(stage), float(stage["ai_pace_min"]), float(stage["ai_pace_max"])], 12, UiKit.COLOR_TEXT_DIM))
	var reward_text: String = MissionDatabase.format_rewards(stage["first_clear_rewards"])
	info.add_child(UiKit.make_label("İlk Geçiş Ödülü: %s%s" % [reward_text, "  (alındı)" if cleared else ""], 12, UiKit.COLOR_TEXT_DIM if cleared else UiKit.COLOR_PLAYER))
	row.add_child(info)
	var button: Button = UiKit.make_button("AŞAMAYI BAŞLAT (5 Tur • 8 Araç)", func() -> void: GameState.launch_race(GameState.make_career_race_config(_selected_stage)), true, 15, 48.0)
	button.custom_minimum_size.x = 300.0
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.disabled = not unlocked
	button.add_theme_stylebox_override("disabled", UiKit.make_style(Color(0.09, 0.10, 0.12), 6, UiKit.COLOR_BORDER, 1, 12, 4))
	if not unlocked:
		button.text = "KİLİTLİ — Önceki aşamayı geç"
	row.add_child(button)


func _on_chapter_pressed(chapter: int) -> void:
	_chapter = chapter
	var first: int = chapter * CareerDatabase.STAGES_PER_CHAPTER + 1
	var next_stage: int = GameState.highest_career_stage_cleared + 1
	_selected_stage = clampi(next_stage, first, first + CareerDatabase.STAGES_PER_CHAPTER - 1) if GameState.is_career_stage_unlocked(first) else first
	_refresh_all()


# ==============================================================================
# YARDIMCILAR
# ==============================================================================
func _make_card(accent: Color) -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.custom_minimum_size = Vector2(0.0, 190.0)
	var style: StyleBoxFlat = UiKit.make_style(Color(0.08, 0.09, 0.12), 10, accent, 1, 16, 12)
	style.border_width_top = 4
	panel.add_theme_stylebox_override("panel", style)
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 5)
	panel.add_child(vbox)
	return panel


func _chip(text: String, bg: Color, fg: Color) -> PanelContainer:
	var chip: PanelContainer = PanelContainer.new()
	chip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	chip.add_theme_stylebox_override("panel", UiKit.make_style(bg, 4, UiKit.COLOR_TRANSPARENT, 0, 6, 1))
	chip.add_child(UiKit.make_label(text, 10, fg, true))
	return chip


func _clear(node: Node) -> void:
	for child: Node in node.get_children():
		node.remove_child(child)
		child.queue_free()


func _ignore_mouse(node: Node) -> void:
	if node is Control:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child: Node in node.get_children():
		_ignore_mouse(child)
