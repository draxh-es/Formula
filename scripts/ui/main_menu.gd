extends Control
## F1 AutoRace PC — Ana menü (oyun arayüzü).
##
## Düzen: üst bar (logo, lig, VIP, para, elmas) → yatay sekme çubuğu → "SIRADAKİ HEDEF" şeridi → içerik.
## Ana ekran: solda 3D dönen oyuncu aracı (CarShowcase), sağda büyük "Devam Et" kariyer kartı, altta ikonlu
## kutucuklar. Diğer sekmeler kendi panellerini (GaragePanel, ShopPanel ...) kaydırılabilir alanda gösterir.
## Tüm düğümler kodla kurulur; main.tscn yalnızca kök Control'dür. Panel ekranları kendi kendini yeniler
## (SELF_REFRESHING_SCREENS); ana menü onları state_changed'de yeniden kurmaz.

# ==============================================================================
# TEMA
# ==============================================================================
const COLOR_BG: Color = Color(0.0667, 0.0745, 0.0941)
const COLOR_PANEL: Color = Color(0.1059, 0.1216, 0.1647)
const COLOR_PANEL_LIGHT: Color = Color(0.1412, 0.1608, 0.2118)
const COLOR_ACCENT: Color = Color(0.8824, 0.0235, 0.0)
const COLOR_TEXT: Color = Color(0.93, 0.94, 0.96)
const COLOR_TEXT_DIM: Color = Color(0.58, 0.62, 0.70)
const COLOR_BORDER: Color = Color(0.20, 0.23, 0.30)
const COLOR_COIN: Color = Color(1.0, 0.78, 0.20)
const COLOR_DIAMOND: Color = Color(0.35, 0.80, 1.0)
const COLOR_SUCCESS: Color = Color(0.20, 0.85, 0.45)
const COLOR_TRANSPARENT: Color = Color(0.0, 0.0, 0.0, 0.0)

const MAX_TOASTS: int = 5
const TOAST_DURATION_SEC: float = 3.2
## Kendi kendini yenileyen ekranlar: state_changed ile yeniden kurulmaz (seçim, filtre, kaydırma korunur).
const SELF_REFRESHING_SCREENS: Array[String] = ["race_modes", "garage", "design", "drivers", "shop", "missions", "leagues", "vip", "settings"]
const TRACK_PREVIEW_SCENE: String = "res://scenes/track_preview.tscn"
const TEST_DRIVE_SCENE: String = "res://scenes/test_drive.tscn"

const NAV_ITEMS: Array[Dictionary] = [
	{"id": "home", "label": "ANA SAYFA", "icon": "home"},
	{"id": "race_modes", "label": "YARIŞ", "icon": "race"},
	{"id": "garage", "label": "GARAJ", "icon": "garage"},
	{"id": "design", "label": "TASARIM", "icon": "design"},
	{"id": "drivers", "label": "PİLOTLAR", "icon": "drivers"},
	{"id": "shop", "label": "MAĞAZA", "icon": "shop"},
	{"id": "missions", "label": "GÖREVLER", "icon": "missions"},
	{"id": "leagues", "label": "LİGLER", "icon": "leagues"},
	{"id": "vip", "label": "VIP", "icon": "vip"},
	{"id": "settings", "label": "AYARLAR", "icon": "settings"},
]

## Sekme başlıkları (kısa, oyuncuya dönük).
const SCREEN_INFO: Dictionary = {
	"race_modes": {"title": "YARIŞ", "subtitle": "Kariyer yolu, Hızlı Lig ve Gerçek GP — her yarış rastgele bir F1 pistinde"},
	"garage": {"title": "GARAJ", "subtitle": "Parçalarını tak, aynı tür ve seviyedeki iki parçayı birleştirerek yükselt"},
	"design": {"title": "TASARIM STÜDYOSU", "subtitle": "Aracının şeklini, desenini ve renklerini tasarla — performansı etkilemez"},
	"drivers": {"title": "PİLOTLAR", "subtitle": "22 gerçek F1 pilotu — her biri araca bonus ve özel yetenek katar"},
	"shop": {"title": "MAĞAZA", "subtitle": "Parça kutuları ve pilot sandıkları — oranlar açık, saf şans"},
	"missions": {"title": "GÖREVLER", "subtitle": "Günlük, haftalık ve sponsor görevleri — tamamla, ödülünü topla"},
	"leagues": {"title": "LİGLER", "subtitle": "Kupa topla, Bronz'dan Şampiyon'a yüksel — üst ligler daha çok kazandırır"},
	"vip": {"title": "VIP", "subtitle": "Kalıcı güçlendirmeler: daha çok para, daha iyi kutu şansı, ekstra kart hakkı"},
	"settings": {"title": "AYARLAR", "subtitle": "Ekran, ses, kontroller ve kayıt"},
}

## Ana ekran kutucukları: [ekran, ikon, başlık].
const HOME_TILES: Array[Array] = [
	["garage", "garage", "GARAJ"],
	["drivers", "drivers", "PİLOTLAR"],
	["shop", "shop", "MAĞAZA"],
	["missions", "missions", "GÖREVLER"],
	["leagues", "leagues", "LİGLER"],
	["design", "design", "TASARIM"],
]

# ==============================================================================
# DÜĞÜM REFERANSLARI
# ==============================================================================
var _player_name_label: Label
var _league_chip: PanelContainer
var _league_label: Label
var _vip_chip: PanelContainer
var _vip_label: Label
var _dev_button: Button
var _coins_label: Label
var _diamonds_label: Label
var _shown_coins: int = -1
var _shown_diamonds: int = -1
var _nav_buttons: Dictionary = {}
var _goal_strip: PanelContainer
var _goal_icon: IconGlyph
var _goal_title: Label
var _goal_detail: Label
var _goal_button: Button
var _goal_data: Dictionary = {}
var _body: Control
var _scroll: ScrollContainer
var _content_root: VBoxContainer
var _home_root: VBoxContainer
var _toast_container: VBoxContainer
var _home_tile_labels: Dictionary = {}

var _current_screen: String = "home"
var _refresh_queued: bool = false


# ==============================================================================
# YAŞAM DÖNGÜSÜ
# ==============================================================================
func _ready() -> void:
	AudioManager.stop_engine_audio()
	AudioManager.apply_audio_settings(GameState.audio_settings)
	_build_ui()
	_connect_signals()
	_refresh_top_bar()
	var start_tab: String = GameState.requested_menu_tab
	GameState.requested_menu_tab = ""
	_on_navigation_requested(start_tab if not start_tab.is_empty() else "home", false)
	_refresh_badges()
	EventBus.notification_pushed.emit("Hoş geldin, %s! Garajın hazır." % GameState.player_name, COLOR_ACCENT)
	if not GameState.progress_intro_seen:
		_show_progress_intro.call_deferred()
	# Online yarıştan dönüldü (bağlantı açık): lobi doğrudan açılır.
	if NetSession.is_online:
		(func() -> void: add_child(OnlineLobbyPanel.new())).call_deferred()


func _connect_signals() -> void:
	EventBus.dev_mode_changed.connect(func(_unlocked: bool) -> void: _refresh_top_bar())
	EventBus.currencies_changed.connect(_on_currencies_changed)
	EventBus.vip_changed.connect(func(_vip_level: int) -> void: _refresh_top_bar())
	EventBus.state_changed.connect(_on_state_changed)
	EventBus.navigation_requested.connect(func(screen_id: String) -> void: _on_navigation_requested(screen_id))
	EventBus.notification_pushed.connect(_on_notification_pushed)
	EventBus.garage_updated.connect(_on_state_changed)
	EventBus.driver_selected.connect(func(_driver_id: String) -> void: _on_state_changed())
	EventBus.drivers_updated.connect(_on_state_changed)
	EventBus.crates_updated.connect(_on_state_changed)
	EventBus.missions_updated.connect(_on_state_changed)
	EventBus.trophies_changed.connect(func(_t: int, _d: int) -> void: _on_state_changed())
	EventBus.league_changed.connect(func(_old: int, _new: int) -> void: _on_state_changed())


# ==============================================================================
# ARAYÜZ İNŞASI
# ==============================================================================
func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)

	# Arka plan: koyu degrade + çapraz ince çizgiler (yarış hissi).
	var background: TextureRect = TextureRect.new()
	var gradient: Gradient = Gradient.new()
	gradient.set_color(0, Color(0.105, 0.115, 0.15))
	gradient.set_color(1, Color(0.045, 0.05, 0.065))
	var texture: GradientTexture2D = GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.3, 0.25)
	texture.fill_to = Vector2(1.1, 1.1)
	texture.width = 256
	texture.height = 256
	background.texture = texture
	background.stretch_mode = TextureRect.STRETCH_SCALE
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	var stripes: Control = _StripeLayer.new()
	stripes.set_anchors_preset(Control.PRESET_FULL_RECT)
	stripes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stripes)

	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side: String in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(side, 14)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 12)
	add_child(margin)

	var root_vbox: VBoxContainer = VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 8)
	margin.add_child(root_vbox)
	root_vbox.add_child(_build_top_bar())
	root_vbox.add_child(_build_tab_bar())
	root_vbox.add_child(_build_goal_strip())

	_body = Control.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vbox.add_child(_body)

	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	_body.add_child(_scroll)
	var scroll_margin: MarginContainer = MarginContainer.new()
	scroll_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_margin.add_theme_constant_override("margin_right", 12)
	scroll_margin.add_theme_constant_override("margin_left", 4)
	scroll_margin.add_theme_constant_override("margin_top", 6)
	scroll_margin.add_theme_constant_override("margin_bottom", 12)
	_scroll.add_child(scroll_margin)
	_content_root = VBoxContainer.new()
	_content_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_root.add_theme_constant_override("separation", 16)
	scroll_margin.add_child(_content_root)

	_home_root = VBoxContainer.new()
	_home_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_home_root.add_theme_constant_override("separation", 12)
	_body.add_child(_home_root)

	_build_toast_area()


func _build_top_bar() -> Control:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.custom_minimum_size = Vector2(0, 52)

	# Logo: eğik kırmızı "F1" plakası + oyun adı.
	var logo: PanelContainer = PanelContainer.new()
	logo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var logo_style: StyleBoxFlat = GameTheme.make_style(COLOR_ACCENT, 2, COLOR_TRANSPARENT, 0, 12, 2)
	logo_style.skew = Vector2(0.25, 0.0)
	logo.add_theme_stylebox_override("panel", logo_style)
	logo.add_child(UiKit.make_label("F1", 26, Color.WHITE, true))
	row.add_child(logo)
	var title_box: VBoxContainer = VBoxContainer.new()
	title_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_box.add_theme_constant_override("separation", -4)
	title_box.add_child(UiKit.make_label("AUTORACE", 24, COLOR_TEXT, true))
	_player_name_label = UiKit.make_label("", 12, COLOR_TEXT_DIM, true)
	title_box.add_child(_player_name_label)
	row.add_child(title_box)

	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)

	# Geliştirici modu açıkken [DEV F12] kısayolu.
	_dev_button = UiKit.make_button("DEV  F12", func() -> void: EventBus.dev_console_toggle_requested.emit(), false, 12, 32.0)
	_dev_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_dev_button.add_theme_color_override("font_color", Color(1.0, 0.7, 0.3))
	row.add_child(_dev_button)

	_league_label = UiKit.make_label("", 14, COLOR_TEXT, true)
	_league_chip = _make_clickable_chip(_league_label, "leagues", "Ligler")
	row.add_child(_league_chip)
	_vip_label = UiKit.make_label("", 14, COLOR_TEXT, true)
	_vip_chip = _make_clickable_chip(_vip_label, "vip", "VIP")
	row.add_child(_vip_chip)

	_coins_label = UiKit.make_label("", 18, COLOR_COIN, true)
	row.add_child(_make_currency_chip("coin", _coins_label, COLOR_COIN, "shop"))
	_diamonds_label = UiKit.make_label("", 18, COLOR_DIAMOND, true)
	row.add_child(_make_currency_chip("diamond", _diamonds_label, COLOR_DIAMOND, "vip"))
	return row


func _build_tab_bar() -> Control:
	var bar: PanelContainer = PanelContainer.new()
	var style: StyleBoxFlat = GameTheme.make_style(Color(0.06, 0.065, 0.085, 0.85), 4, COLOR_TRANSPARENT, 0, 6, 0)
	style.border_width_bottom = 1
	style.border_color = COLOR_BORDER
	bar.add_theme_stylebox_override("panel", style)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	bar.add_child(row)
	for item: Dictionary in NAV_ITEMS:
		var screen_id: String = String(item["id"])
		var button: Button = Button.new()
		button.text = String(item["label"])
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(0, 40)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(func() -> void: _on_navigation_requested(screen_id))
		_apply_tab_style(button, false)
		row.add_child(button)
		_nav_buttons[screen_id] = button
	return bar


func _build_goal_strip() -> Control:
	_goal_strip = PanelContainer.new()
	var style: StyleBoxFlat = GameTheme.make_style(Color(0.10, 0.11, 0.145, 0.92), 4, COLOR_ACCENT, 0, 14, 6)
	style.border_width_left = 4
	_goal_strip.add_theme_stylebox_override("panel", style)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_goal_strip.add_child(row)
	var caption: Label = UiKit.make_label("SIRADAKİ\nHEDEF", 11, COLOR_TEXT_DIM, true)
	caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(caption)
	_goal_icon = IconGlyph.new("race", COLOR_ACCENT, 30.0)
	_goal_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_goal_icon)
	var texts: VBoxContainer = VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.add_theme_constant_override("separation", -2)
	_goal_title = UiKit.make_label("", 17, COLOR_TEXT, true)
	texts.add_child(_goal_title)
	_goal_detail = UiKit.make_label("", 13, COLOR_TEXT_DIM)
	_goal_detail.clip_text = true
	texts.add_child(_goal_detail)
	row.add_child(texts)
	_goal_button = UiKit.make_button("", _on_goal_pressed, true, 15, 38.0)
	_goal_button.custom_minimum_size.x = 190
	_goal_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_goal_button)
	return _goal_strip


func _build_toast_area() -> void:
	_toast_container = VBoxContainer.new()
	_toast_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_container.alignment = BoxContainer.ALIGNMENT_END
	_toast_container.add_theme_constant_override("separation", 8)
	_toast_container.set_anchor(SIDE_LEFT, 1.0)
	_toast_container.set_anchor(SIDE_TOP, 1.0)
	_toast_container.set_anchor(SIDE_RIGHT, 1.0)
	_toast_container.set_anchor(SIDE_BOTTOM, 1.0)
	_toast_container.offset_left = -370.0
	_toast_container.offset_top = -520.0
	_toast_container.offset_right = -24.0
	# Ana ekrandaki alt kutucukların üstünde kalsın.
	_toast_container.offset_bottom = -118.0
	_toast_container.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_toast_container.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_toast_container)


# ==============================================================================
# EKRAN YÖNETİMİ
# ==============================================================================
func _on_navigation_requested(screen_id: String, animate: bool = true) -> void:
	var is_known: bool = screen_id == "home" or SCREEN_INFO.has(screen_id)
	var target: String = screen_id if is_known else "home"
	var changed: bool = target != _current_screen
	_current_screen = target
	_update_nav_highlight()
	_refresh_badges()
	_render_current_screen()
	if _scroll != null:
		_scroll.scroll_vertical = 0
	if animate and changed:
		AudioManager.play_ui_swipe()
		UiFx.enter(_home_root if _current_screen == "home" else _content_root, 0.0, 0.2)


func _update_nav_highlight() -> void:
	for screen_id: String in _nav_buttons.keys():
		var button: Button = _nav_buttons[screen_id]
		if is_instance_valid(button):
			_apply_tab_style(button, screen_id == _current_screen)


func _render_current_screen() -> void:
	if _content_root == null:
		return
	for child: Node in _content_root.get_children():
		_content_root.remove_child(child)
		child.queue_free()
	for child: Node in _home_root.get_children():
		_home_root.remove_child(child)
		child.queue_free()
	var is_home: bool = _current_screen == "home"
	_home_root.visible = is_home
	_scroll.visible = not is_home
	match _current_screen:
		"home":
			_build_home_screen()
		"garage":
			_build_panel_screen("garage", GaragePanel.new())
		"race_modes":
			_build_panel_screen("race_modes", RaceModesPanel.new())
			_content_root.add_child(_make_online_section())
			_content_root.add_child(_make_practice_section())
		"leagues":
			_build_panel_screen("leagues", LeaguesPanel.new())
		"missions":
			_build_panel_screen("missions", MissionsPanel.new())
		"vip":
			_build_panel_screen("vip", VipPanel.new())
		"design":
			_build_panel_screen("design", CarDesignPanel.new())
		"settings":
			_build_panel_screen("settings", SettingsPanel.new())
			_content_root.add_child(_make_settings_extra())
		"shop":
			_build_panel_screen("shop", ShopPanel.new())
		"drivers":
			_build_panel_screen("drivers", DriversPanel.new())
		_:
			_build_home_screen()


## Kendi kendini yenileyen panel ekranları: statik başlık + panel.
func _build_panel_screen(screen_id: String, panel: Control) -> void:
	var info: Dictionary = SCREEN_INFO.get(screen_id, {})
	_content_root.add_child(_make_screen_header(String(info.get("title", "")), String(info.get("subtitle", ""))))
	panel.name = "%sPanel" % screen_id.capitalize()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_root.add_child(panel)


# ------------------------------------------------------------------------------
# ANA EKRAN
# ------------------------------------------------------------------------------
func _build_home_screen() -> void:
	var hero: HBoxContainer = HBoxContainer.new()
	hero.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hero.add_theme_constant_override("separation", 14)
	_home_root.add_child(hero)

	# Sol: 3D araç vitrini + pilot / güç bilgisi.
	var showcase_frame: Control = Control.new()
	showcase_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	showcase_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hero.add_child(showcase_frame)
	var showcase: CarShowcase = CarShowcase.new()
	showcase.h_offset = -1.5
	showcase.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	showcase_frame.add_child(showcase)
	showcase_frame.add_child(_make_car_info_overlay())

	# Sağ: kariyer kartı + hızlı yarışlar.
	var right: VBoxContainer = VBoxContainer.new()
	right.custom_minimum_size = Vector2(430, 0)
	right.add_theme_constant_override("separation", 10)
	hero.add_child(right)
	right.add_child(_make_career_card())
	var quick: HBoxContainer = HBoxContainer.new()
	quick.add_theme_constant_override("separation", 10)
	var league_button: Button = UiKit.make_button("HIZLI LİG YARIŞI", func() -> void: GameState.launch_race(GameState.make_league_race_config()), false, 15, 50.0)
	league_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	league_button.tooltip_text = "5 tur • 8 araç • rastgele pist • lig ödülleri"
	quick.add_child(league_button)
	var gp_button: Button = UiKit.make_button("GERÇEK GP", func() -> void: _on_navigation_requested("race_modes"), false, 15, 50.0)
	gp_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gp_button.tooltip_text = "40–60 tur • 22 araç • lastik, pit stop ve bayraklar"
	quick.add_child(gp_button)
	right.add_child(quick)

	# Alt: ikonlu kutucuklar.
	var tiles: HBoxContainer = HBoxContainer.new()
	tiles.add_theme_constant_override("separation", 10)
	tiles.custom_minimum_size = Vector2(0, 92)
	_home_root.add_child(tiles)
	_home_tile_labels.clear()
	var tile_nodes: Array = []
	for entry: Array in HOME_TILES:
		var tile: Button = _make_home_tile(String(entry[0]), String(entry[1]), String(entry[2]))
		tiles.add_child(tile)
		tile_nodes.append(tile)
	_refresh_home_tiles()
	UiFx.enter_staggered(tile_nodes, 0.035, 0.22)


func _make_car_info_overlay() -> Control:
	var driver: Dictionary = GameState.get_active_driver_data()
	var stats: Dictionary = GameState.calculate_base_car_stats()
	var box: VBoxContainer = VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.position = Vector2(18, 14)
	box.add_theme_constant_override("separation", -2)
	box.add_child(UiKit.make_label("AKTİF PİLOT", 12, COLOR_TEXT_DIM, true))
	box.add_child(UiKit.make_label(String(driver.get("name", "")).to_upper(), 30, COLOR_TEXT, true))
	var rarity: int = int(driver.get("rarity", 0))
	box.add_child(UiKit.make_label("%s  •  %s" % [String(driver.get("team_name", "")), GameConstants.get_rarity_name(rarity)], 14, GameConstants.get_rarity_color(rarity), true))
	var gap: Control = Control.new()
	gap.custom_minimum_size = Vector2(0, 10)
	box.add_child(gap)
	box.add_child(UiKit.make_label("ARAÇ GÜCÜ", 12, COLOR_TEXT_DIM, true))
	var pr_row: HBoxContainer = HBoxContainer.new()
	pr_row.add_theme_constant_override("separation", 8)
	var pr_label: Label = UiKit.make_label("0", 46, COLOR_COIN, true)
	pr_row.add_child(pr_label)
	var pr_unit: Label = UiKit.make_label("PR", 18, COLOR_COIN, true)
	pr_unit.size_flags_vertical = Control.SIZE_SHRINK_END
	pr_row.add_child(pr_unit)
	box.add_child(pr_row)
	box.add_child(UiKit.make_label("~%d km/s düzlük hızı" % roundi(float(stats.get("est_top_speed_kmh", 0.0))), 13, COLOR_TEXT_DIM))
	UiFx.count_up(pr_label, 0, int(stats.get("total_pr", 0)), 0.9)
	var hint: Label = UiKit.make_label("Sürükleyerek döndür", 11, Color(1, 1, 1, 0.35))
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(hint)
	return box


func _make_career_card() -> Control:
	var card_data: Dictionary = ProgressGuide.get_career_card()
	var panel: PanelContainer = PanelContainer.new()
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var style: StyleBoxFlat = GameTheme.make_style(Color(0.09, 0.10, 0.13, 0.94), 6, COLOR_ACCENT, 0, 22, 18)
	style.border_width_top = 4
	style.shadow_color = Color(0, 0, 0, 0.45)
	style.shadow_size = 14
	panel.add_theme_stylebox_override("panel", style)
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	panel.add_child(vbox)

	var top: HBoxContainer = HBoxContainer.new()
	var chapter: Label = UiKit.make_label("KARİYER  •  %s" % String(card_data["chapter"]).to_upper(), 13, COLOR_ACCENT, true)
	chapter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(chapter)
	top.add_child(UiKit.make_label("AŞAMA %d / %d" % [int(card_data["stage"]), int(card_data["total"])], 13, COLOR_TEXT_DIM, true))
	vbox.add_child(top)
	var title: Label = UiKit.make_label(String(card_data["title"]).to_upper(), 32, Color.WHITE, true)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(title)
	if bool(card_data["is_boss"]):
		var boss: Label = UiKit.make_label("★ BOSS YARIŞI: %s" % String(card_data["boss_name"]), 14, COLOR_COIN, true)
		vbox.add_child(boss)

	vbox.add_child(_make_card_row("target", "Hedef", "%s bitir" % String(card_data["target"]), COLOR_TEXT))
	var my_pr: int = int(card_data["player_pr"])
	var rec_pr: int = int(card_data["recommended_pr"])
	var pr_color: Color = COLOR_SUCCESS if my_pr >= rec_pr else (COLOR_COIN if my_pr + ProgressGuide.PR_GAP_WARNING >= rec_pr else Color(1.0, 0.4, 0.3))
	vbox.add_child(_make_card_row("garage", "Araç gücü", "%d PR  /  önerilen %d" % [my_pr, rec_pr], pr_color))
	vbox.add_child(_make_card_row("race", "Format", "5 tur  •  8 araç  •  rastgele pist", COLOR_TEXT))
	var skill: float = F1AIDriver.skill_for_career_stage(int(card_data["stage"]))
	vbox.add_child(_make_card_row("drivers", "Rakipler", F1AIDriver.get_skill_level_name(skill), COLOR_TEXT))

	var spacer: Control = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(spacer)

	if bool(card_data["first_clear"]):
		vbox.add_child(UiKit.make_label("İLK GEÇİŞ ÖDÜLÜ", 12, COLOR_TEXT_DIM, true))
		var rewards: HBoxContainer = HBoxContainer.new()
		rewards.add_theme_constant_override("separation", 16)
		rewards.add_child(_make_reward_chip("coin", "+%s" % UiKit.format_number(int(card_data["coins"])), COLOR_COIN))
		rewards.add_child(_make_reward_chip("diamond", "+%d" % int(card_data["diamonds"]), COLOR_DIAMOND))
		if int(card_data["crates"]) > 0:
			rewards.add_child(_make_reward_chip("shop", "%dx kutu" % int(card_data["crates"]), COLOR_TEXT))
		vbox.add_child(rewards)
	var go: Button = UiKit.make_button("YARIŞA BAŞLA  ▶", func() -> void: GameState.launch_race(GameState.make_career_race_config(GameState.career_stage)), true, 22, 62.0)
	vbox.add_child(go)
	return panel


func _make_card_row(icon: String, caption: String, value: String, value_color: Color) -> Control:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var glyph: IconGlyph = IconGlyph.new(icon, COLOR_TEXT_DIM, 18.0)
	glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(glyph)
	var key: Label = UiKit.make_label(caption, 14, COLOR_TEXT_DIM)
	key.custom_minimum_size = Vector2(92, 0)
	row.add_child(key)
	row.add_child(UiKit.make_label(value, 15, value_color, true))
	return row


func _make_reward_chip(icon: String, text: String, color: Color) -> Control:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var glyph: IconGlyph = IconGlyph.new(icon, color, 20.0)
	glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(glyph)
	row.add_child(UiKit.make_label(text, 17, color, true))
	return row


func _make_home_tile(screen_id: String, icon: String, title: String) -> Button:
	var tile: Button = Button.new()
	tile.focus_mode = Control.FOCUS_NONE
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.size_flags_vertical = Control.SIZE_EXPAND_FILL
	GameTheme.apply_button_style(tile, GameTheme.Kind.SECONDARY)
	for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
		var box: StyleBoxFlat = (tile.get_theme_stylebox(state) as StyleBoxFlat).duplicate() as StyleBoxFlat
		box.skew = Vector2(0.08, 0.0)
		box.bg_color = Color(box.bg_color.r, box.bg_color.g, box.bg_color.b, 0.92)
		tile.add_theme_stylebox_override(state, box)
	tile.pressed.connect(func() -> void: _on_navigation_requested(screen_id))
	var content: HBoxContainer = HBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.set_anchors_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 16
	content.offset_right = -10
	content.add_theme_constant_override("separation", 12)
	tile.add_child(content)
	var glyph: IconGlyph = IconGlyph.new(icon, COLOR_TEXT, 34.0)
	glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	content.add_child(glyph)
	var texts: VBoxContainer = VBoxContainer.new()
	texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.add_theme_constant_override("separation", -2)
	texts.add_child(UiKit.make_label(title, 17, COLOR_TEXT, true))
	var sub: Label = UiKit.make_label("", 12, COLOR_TEXT_DIM, true)
	sub.clip_text = true
	texts.add_child(sub)
	content.add_child(texts)
	_home_tile_labels[screen_id] = sub
	return tile


func _refresh_home_tiles() -> void:
	if _home_tile_labels.is_empty():
		return
	var pairs: int = GameState.count_mergeable_pairs()
	var crates: int = GameState.get_total_owned_crates()
	var missions: int = GameState.get_claimable_mission_count()
	var league: Dictionary = GameState.get_current_league()
	var texts: Dictionary = {
		"garage": ["%d birleştirme hazır" % pairs, COLOR_SUCCESS] if pairs > 0 else ["%d parça" % GameState.part_inventory.size(), COLOR_TEXT_DIM],
		"drivers": [String(GameState.get_active_driver_data().get("short_name", "")), COLOR_TEXT_DIM],
		"shop": ["%d ücretsiz kutu" % crates, COLOR_COIN] if crates > 0 else ["Kutu ve sandıklar", COLOR_TEXT_DIM],
		"missions": ["%d ödül hazır" % missions, COLOR_SUCCESS] if missions > 0 else ["Günlük / haftalık", COLOR_TEXT_DIM],
		"leagues": ["%s  •  %s kupa" % [String(league.get("name", "")), UiKit.format_number(GameState.trophies)], league.get("color", COLOR_TEXT_DIM)],
		"design": ["Görünümü değiştir", COLOR_TEXT_DIM],
	}
	for screen_id: String in _home_tile_labels.keys():
		var label: Label = _home_tile_labels[screen_id]
		if not is_instance_valid(label) or not texts.has(screen_id):
			continue
		var entry: Array = texts[screen_id]
		label.text = String(entry[0])
		label.add_theme_color_override("font_color", entry[1])


# ------------------------------------------------------------------------------
# YARIŞ SEKMESİ EKİ: antrenman + pist rehberi
# ------------------------------------------------------------------------------
## Yarış sekmesi: Online Yarış girişi (lobi kur / katıl).
func _make_online_section() -> Control:
	var panel: PanelContainer = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", GameTheme.make_style(Color(0.09, 0.10, 0.13, 0.9), 6, COLOR_BORDER, 1, 18, 14))
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	panel.add_child(row)
	var texts: VBoxContainer = VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.add_child(UiKit.make_label("ONLINE YARIŞ", 16, COLOR_TEXT, true))
	var detail: Label = UiKit.make_label("Arkadaşlarınla aynı pistte yarış: 2–8 oyuncu, boş yerlerde rakip pilotlar. Lobi kur ya da bir lobiye katıl.", 13, COLOR_TEXT_DIM)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	texts.add_child(detail)
	row.add_child(texts)
	var open: Button = UiKit.make_button("Lobiye Git" if NetSession.is_online else "Online Yarış", func() -> void: add_child(OnlineLobbyPanel.new()), true, 15, 44.0)
	open.custom_minimum_size.x = 200
	open.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(open)
	return panel


func _make_practice_section() -> Control:
	var panel: PanelContainer = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", GameTheme.make_style(Color(0.09, 0.10, 0.13, 0.9), 6, COLOR_BORDER, 1, 18, 14))
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	panel.add_child(row)
	var texts: VBoxContainer = VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.add_child(UiKit.make_label("ANTRENMAN", 16, COLOR_TEXT, true))
	var detail: Label = UiKit.make_label("Öğretici ile sürüşü adım adım öğren, zamana karşı hayaletinle yarış, ödülsüz serbest sürüşle aracı tanı veya 25 pisti 3D olarak incele.", 13, COLOR_TEXT_DIM)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	texts.add_child(detail)
	row.add_child(texts)
	var tutorial: Button = UiKit.make_button("Öğretici" if GameState.tutorial_completed else "Öğretici  (+%d Para)" % GameState.TUTORIAL_REWARD_COINS,
		func() -> void: GameState.launch_race(GameState.make_tutorial_race_config()), not GameState.tutorial_completed, 15, 44.0)
	tutorial.custom_minimum_size.x = 200
	tutorial.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(tutorial)
	var time_trial: Button = UiKit.make_button("Zamana Karşı", func() -> void: add_child(TimeTrialPanel.new()), false, 15, 44.0)
	time_trial.custom_minimum_size.x = 170
	time_trial.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(time_trial)
	var practice: Button = UiKit.make_button("Serbest Antrenman", func() -> void: get_tree().change_scene_to_file(TEST_DRIVE_SCENE), false, 15, 44.0)
	practice.custom_minimum_size.x = 200
	practice.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(practice)
	var tracks: Button = UiKit.make_button("Pist Rehberi", func() -> void: get_tree().change_scene_to_file(TRACK_PREVIEW_SCENE), false, 15, 44.0)
	tracks.custom_minimum_size.x = 170
	tracks.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(tracks)
	return panel


# ------------------------------------------------------------------------------
# AYARLAR EKİ: kontroller + nasıl ilerlerim + çıkış
# ------------------------------------------------------------------------------
func _make_settings_extra() -> Control:
	var panel: PanelContainer = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", GameTheme.make_style(Color(0.09, 0.10, 0.13, 0.9), 6, COLOR_BORDER, 1, 18, 14))
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	panel.add_child(row)
	var texts: VBoxContainer = VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.add_child(UiKit.make_label("OYUN", 16, COLOR_TEXT, true))
	texts.add_child(UiKit.make_label("F1 AutoRace PC v%s  •  Otomatik kayıt açık" % GameConstants.GAME_VERSION, 13, COLOR_TEXT_DIM))
	row.add_child(texts)
	var intro: Button = UiKit.make_button("Nasıl İlerlerim?", _show_progress_intro, false, 15, 44.0)
	intro.custom_minimum_size.x = 190
	intro.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(intro)
	var quit: Button = UiKit.make_button("Oyundan Çık", _quit_game, false, 15, 44.0)
	GameTheme.apply_button_style(quit, GameTheme.Kind.SECONDARY, Color(0.32, 0.06, 0.06))
	quit.custom_minimum_size.x = 170
	quit.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(quit)
	return panel


func _show_progress_intro() -> void:
	if has_node("ProgressIntro"):
		return
	var overlay: ProgressIntroOverlay = ProgressIntroOverlay.new()
	overlay.name = "ProgressIntro"
	add_child(overlay)


# ==============================================================================
# SİNYAL DİNLEYİCİLERİ
# ==============================================================================
func _on_currencies_changed(coins: int, diamonds: int) -> void:
	if _coins_label != null:
		if _shown_coins < 0:
			_coins_label.text = UiKit.format_number(coins)
		elif coins != _shown_coins:
			UiFx.count_up(_coins_label, _shown_coins, coins, 0.7)
			UiFx.pulse(_coins_label.get_parent().get_parent() as Control, 1.08, 0.3)
		_shown_coins = coins
	if _diamonds_label != null:
		if _shown_diamonds < 0:
			_diamonds_label.text = UiKit.format_number(diamonds)
		elif diamonds != _shown_diamonds:
			UiFx.count_up(_diamonds_label, _shown_diamonds, diamonds, 0.7)
			UiFx.pulse(_diamonds_label.get_parent().get_parent() as Control, 1.08, 0.3)
		_shown_diamonds = diamonds


func _on_state_changed() -> void:
	if _refresh_queued:
		return
	_refresh_queued = true
	_deferred_refresh.call_deferred()


func _deferred_refresh() -> void:
	_refresh_queued = false
	_refresh_top_bar()
	_refresh_badges()
	if _current_screen in SELF_REFRESHING_SCREENS:
		return
	if _current_screen == "home":
		_refresh_home_tiles()
		return
	_render_current_screen()


func _on_goal_pressed() -> void:
	var screen: String = String(_goal_data.get("screen", ""))
	if not screen.is_empty():
		_on_navigation_requested(screen)
		return
	match String(_goal_data.get("action", "")):
		"tutorial":
			GameState.launch_race(GameState.make_tutorial_race_config())
		"career":
			GameState.launch_race(GameState.make_career_race_config(GameState.career_stage))
		"league":
			GameState.launch_race(GameState.make_league_race_config())


func _on_notification_pushed(message: String, color: Color) -> void:
	if _toast_container == null:
		return
	while _toast_container.get_child_count() >= MAX_TOASTS:
		var oldest: Node = _toast_container.get_child(0)
		_toast_container.remove_child(oldest)
		oldest.queue_free()
	var toast: PanelContainer = PanelContainer.new()
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast.custom_minimum_size = Vector2(320, 0)
	var style: StyleBoxFlat = GameTheme.make_style(Color(0.09, 0.10, 0.13, 0.96), 4, color, 0, 14, 10)
	style.border_width_left = 4
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	style.shadow_size = 8
	toast.add_theme_stylebox_override("panel", style)
	var label: Label = UiKit.make_label(message, 14, COLOR_TEXT, true)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast.add_child(label)
	toast.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_toast_container.add_child(toast)
	var tween: Tween = toast.create_tween()
	tween.tween_property(toast, "modulate:a", 1.0, 0.25)
	tween.tween_interval(TOAST_DURATION_SEC)
	tween.tween_property(toast, "modulate:a", 0.0, 0.4)
	tween.tween_callback(toast.queue_free)


# ==============================================================================
# ÜST BAR / ROZETLER / HEDEF ŞERİDİ
# ==============================================================================
func _refresh_top_bar() -> void:
	if _player_name_label == null:
		return
	_player_name_label.text = "PİLOT: %s" % GameState.player_name.to_upper()
	if _dev_button != null:
		_dev_button.visible = GameState.dev_mode_unlocked
	var league: Dictionary = GameState.get_current_league()
	var league_color: Color = league.get("color", COLOR_TEXT)
	_league_label.text = "%s LİG  •  %s KUPA" % [String(league.get("name", "")).to_upper(), UiKit.format_number(GameState.trophies)]
	_league_label.add_theme_color_override("font_color", league_color)
	_set_chip_style(_league_chip, league_color)
	var vip: Dictionary = GameState.get_vip_bonuses()
	var vip_color: Color = vip.get("color", COLOR_TEXT_DIM)
	_vip_label.text = "VIP %d" % GameState.vip_level if GameState.vip_level > 0 else "VIP YOK"
	_vip_label.add_theme_color_override("font_color", vip_color)
	_set_chip_style(_vip_chip, vip_color)
	_on_currencies_changed(GameState.coins, GameState.diamonds)
	_refresh_goal_strip()


## Sekme sayaçları: Mağaza (ücretsiz kutu), Görevler (alınabilir ödül), Ligler (lig ödülü), Garaj (birleştirme).
func _refresh_badges() -> void:
	_set_nav_badge("shop", GameState.get_total_owned_crates(), COLOR_COIN)
	_set_nav_badge("missions", GameState.get_claimable_mission_count(), COLOR_SUCCESS)
	_set_nav_badge("leagues", GameState.get_claimable_league_reward_count(), COLOR_SUCCESS)
	_set_nav_badge("garage", GameState.count_mergeable_pairs(), COLOR_SUCCESS)


func _set_nav_badge(screen_id: String, count: int, color: Color) -> void:
	if not _nav_buttons.has(screen_id):
		return
	var button: Button = _nav_buttons[screen_id]
	var base_label: String = ""
	for item: Dictionary in NAV_ITEMS:
		if String(item["id"]) == screen_id:
			base_label = String(item["label"])
	button.text = "%s  %d" % [base_label, count] if count > 0 else base_label
	var active: bool = _current_screen == screen_id
	if count > 0 and not active:
		button.add_theme_color_override("font_color", color)
	else:
		button.add_theme_color_override("font_color", Color.WHITE if active else COLOR_TEXT_DIM)


func _refresh_goal_strip() -> void:
	if _goal_strip == null:
		return
	_goal_data = ProgressGuide.get_next_goal()
	var color: Color = _goal_data.get("color", COLOR_ACCENT)
	_goal_icon.set_icon(String(_goal_data.get("icon", "race")), color)
	_goal_title.text = String(_goal_data.get("title", ""))
	_goal_detail.text = String(_goal_data.get("detail", ""))
	_goal_button.text = String(_goal_data.get("button", ""))
	var style: StyleBoxFlat = (_goal_strip.get_theme_stylebox("panel") as StyleBoxFlat)
	if style != null:
		style.border_color = color


func _apply_tab_style(button: Button, active: bool) -> void:
	var normal: StyleBoxFlat = GameTheme.make_style(COLOR_TRANSPARENT, 0, COLOR_TRANSPARENT, 0, 8, 4)
	var hover: StyleBoxFlat = GameTheme.make_style(Color(1, 1, 1, 0.05), 0, COLOR_ACCENT, 0, 8, 4)
	hover.border_width_bottom = 2
	if active:
		normal = GameTheme.make_style(Color(COLOR_ACCENT.r, COLOR_ACCENT.g, COLOR_ACCENT.b, 0.16), 0, COLOR_ACCENT, 0, 8, 4)
		normal.border_width_bottom = 3
		hover = normal
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", normal)
	button.add_theme_stylebox_override("hover_pressed", normal)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_font_override("font", GameTheme.get_bold_font())
	button.add_theme_font_size_override("font_size", 14)
	button.add_theme_color_override("font_color", Color.WHITE if active else COLOR_TEXT_DIM)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)
	button.add_theme_color_override("font_hover_pressed_color", Color.WHITE)
	# Sekmeler büyümesin (yan yana dar); yalnızca ses.
	button.set_meta("ui_tab", true)


# ==============================================================================
# ARAYÜZ YARDIMCILARI
# ==============================================================================
func _make_clickable_chip(label: Label, screen_id: String, tooltip: String) -> PanelContainer:
	var chip: PanelContainer = PanelContainer.new()
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.mouse_filter = Control.MOUSE_FILTER_STOP
	chip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	chip.tooltip_text = tooltip
	chip.add_child(label)
	chip.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			AudioManager.play_ui_click()
			_on_navigation_requested(screen_id))
	chip.set_meta("pad_key", "chip:" + screen_id)
	PadInput.make_clickable(chip, func() -> void: _on_navigation_requested(screen_id))
	return chip


func _set_chip_style(chip: PanelContainer, color: Color) -> void:
	var style: StyleBoxFlat = GameTheme.make_style(Color(0.09, 0.10, 0.13, 0.9), 3, color, 1, 14, 7)
	style.skew = Vector2(0.18, 0.0)
	chip.add_theme_stylebox_override("panel", style)


func _make_currency_chip(icon: String, value_label: Label, accent: Color, screen_id: String) -> PanelContainer:
	var chip: PanelContainer = PanelContainer.new()
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.mouse_filter = Control.MOUSE_FILTER_STOP
	chip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var style: StyleBoxFlat = GameTheme.make_style(Color(0.09, 0.10, 0.13, 0.9), 3, accent, 0, 12, 5)
	style.border_width_bottom = 2
	style.skew = Vector2(0.18, 0.0)
	chip.add_theme_stylebox_override("panel", style)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var glyph: IconGlyph = IconGlyph.new(icon, accent, 20.0)
	glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(glyph)
	value_label.custom_minimum_size = Vector2(64, 0)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value_label)
	chip.add_child(row)
	chip.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			AudioManager.play_ui_click()
			_on_navigation_requested(screen_id))
	chip.set_meta("pad_key", "chip:" + screen_id)
	PadInput.make_clickable(chip, func() -> void: _on_navigation_requested(screen_id))
	return chip


func _make_screen_header(title: String, subtitle: String) -> Control:
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	var title_row: HBoxContainer = HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 12)
	var marker: Panel = Panel.new()
	var marker_style: StyleBoxFlat = GameTheme.make_style(COLOR_ACCENT, 0, COLOR_TRANSPARENT, 0, 0, 0)
	marker_style.skew = Vector2(0.35, 0.0)
	marker.add_theme_stylebox_override("panel", marker_style)
	marker.custom_minimum_size = Vector2(10, 30)
	marker.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_row.add_child(marker)
	var title_label: Label = UiKit.make_label(title, 34, COLOR_TEXT, true)
	title_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_row.add_child(title_label)
	vbox.add_child(title_row)
	if not subtitle.is_empty():
		var subtitle_label: Label = UiKit.make_label(subtitle, 14, COLOR_TEXT_DIM)
		subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vbox.add_child(subtitle_label)
	return vbox


func _quit_game() -> void:
	GameState.save_now()
	get_tree().quit()


## Arka plandaki çok soluk çapraz çizgiler (yarış grafiği hissi).
class _StripeLayer:
	extends Control

	func _draw() -> void:
		var spacing: float = 46.0
		var color: Color = Color(1.0, 1.0, 1.0, 0.018)
		var x: float = -size.y
		while x < size.x:
			draw_line(Vector2(x, size.y), Vector2(x + size.y * 0.55, 0.0), color, 14.0)
			x += spacing

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			queue_redraw()
