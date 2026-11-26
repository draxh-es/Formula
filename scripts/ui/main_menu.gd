extends Control
## F1 AutoRace PC — Ana menü (Aşama 1 iskeleti, Aşama 6 Garaj entegrasyonu).
## Tüm arayüz düğümleri bu script tarafından kodla oluşturulur; main.tscn yalnızca kök Control'dür.
## "Garaj" sekmesi GaragePanel'i yerleştirir; garaj kendi kendini yeniler (ana menü onu yeniden kurmaz),
## Ana Menü özeti ve üst bar ise EventBus.garage_updated ile güncel kalır.

# ==============================================================================
# TEMA RENKLERİ (F1 telemetri teması)
# ==============================================================================
const COLOR_BG: Color = Color(0.0667, 0.0745, 0.0941)          # #111318
const COLOR_PANEL: Color = Color(0.1059, 0.1216, 0.1647)       # #1B1F2A
const COLOR_PANEL_LIGHT: Color = Color(0.1412, 0.1608, 0.2118) # #242936
const COLOR_ACCENT: Color = Color(0.8824, 0.0235, 0.0)         # #E10600
const COLOR_TEXT: Color = Color(0.93, 0.94, 0.96)
const COLOR_TEXT_DIM: Color = Color(0.58, 0.62, 0.70)
const COLOR_BORDER: Color = Color(0.20, 0.23, 0.30)
const COLOR_COIN: Color = Color(1.0, 0.78, 0.20)
const COLOR_DIAMOND: Color = Color(0.35, 0.80, 1.0)
const COLOR_SUCCESS: Color = Color(0.20, 0.85, 0.45)
const COLOR_TRANSPARENT: Color = Color(0.0, 0.0, 0.0, 0.0)

const MAX_TOASTS: int = 5
## Kendi kendini yenileyen ekranlar: state_changed ile yeniden kurulmaz (seçim, filtre, kaydırma korunur).
const SELF_REFRESHING_SCREENS: Array[String] = ["race_modes", "garage", "design", "drivers", "shop", "missions", "leagues", "vip", "settings"]
const TOAST_DURATION_SEC: float = 3.2
const TRACK_PREVIEW_SCENE: String = "res://scenes/track_preview.tscn"
const TRACK_PREVIEW_BUTTON_TEXT: String = "25 F1 Pistini 3D İncele (Aşama 2 Test)"
const TEST_DRIVE_SCENE: String = "res://scenes/test_drive.tscn"
const TEST_DRIVE_BUTTON_TEXT: String = "F1 Sürüş Testi (Aşama 3)"
const RACE_SCENE: String = "res://scenes/race_scene.tscn"
const NORMAL_RACE_BUTTON_TEXT: String = "Normal Yarış Başlat (5 Tur • 8 Araç • Rastgele Pist)"
const GP_RACE_BUTTON_TEXT: String = "Gerçek GP Grid Testi (40–60 Tur • 22 Araç • Rastgele Pist)"

const NAV_ITEMS: Array[Dictionary] = [
	{"id": "home", "label": "Ana Menü"},
	{"id": "race_modes", "label": "Yarış Modları"},
	{"id": "garage", "label": "Garaj"},
	{"id": "design", "label": "Tasarım Stüdyosu"},
	{"id": "drivers", "label": "Pilotlar"},
	{"id": "shop", "label": "Mağaza & Sandık"},
	{"id": "missions", "label": "Görevler"},
	{"id": "leagues", "label": "Ligler"},
	{"id": "vip", "label": "VIP"},
	{"id": "settings", "label": "Ayarlar"},
]

const SCREEN_INFO: Dictionary = {
	"race_modes": {
		"title": "YARIŞ MODLARI",
		"subtitle": "Hızlı Lig Yarışı, Gerçek GP Mücadelesi ve 30 Aşamalı Kariyer Yolu  •  Her yarış rastgele pistte",
		"stage_label": "AKTİF (AŞAMA 11)",
		"description": "3D pist, araç arkası kamera ve serbest yatay sürüşle 25 F1 pistinde yarış. Normal modda 5 tur / 8 araç, GP modunda 40–60 tur / 22 araç. Pist motoru Aşama 2 ile hazır; aşağıdaki butonla 3D olarak inceleyebilirsin.",
		"features": [
			"25 gerçek ölçekli F1 pisti (İstanbul Park dahil), tur başı 60–90 sn — HAZIR",
			"Yarış çizgisi takibi + A/D ile -1.0 ↔ +1.0 serbest yatay konum — HAZIR",
			"8 / 22 araçlık yapay zeka gridi, 5 ışıklı start ve canlı sıralama — HAZIR",
			"Normal modda her turun belirli sektöründe yetenek kartı seçimi",
			"GP modunda lastik stratejisi, pit stop, bayraklar ve Güvenlik Aracı",
			"Uzun GP yarışları için yarış ortası kaydet / devam et",
		],
	},
	"garage": {
		"title": "GARAJ",
		"subtitle": "6 parça, Seviye 1 → 13 birleştirme sistemi  •  Parça statları doğrudan F1 fiziğine bağlı",
		"stage_label": "AKTİF (AŞAMA 6)",
		"description": "Teker, Ön Kanat, Arka Kanat, Motor, Gövde ve ERS parçalarını tak, çıkar ve aynı tür + aynı seviyedeki iki parçayı birleştirerek bir üst seviyeye yükselt.",
		"features": [
			"Parça envanteri, takma / çıkarma ve karşılaştırma",
			"Aynı tür + aynı seviye 2 parça → +1 seviye (maks. 13)",
			"Birleştirmede en yüksek nadirlik korunur",
			"Canlı stat önizlemesi ve birleştirme maliyeti",
		],
	},
	"drivers": {
		"title": "PİLOTLAR",
		"subtitle": "22 gerçek F1 pilotu, 5 nadirlik  •  Genel stat bonusu + pilota özel yetenek + ustalık (Sv. 1→5)",
		"stage_label": "AKTİF (AŞAMA 7)",
		"description": "Sıradan'dan Efsanevi'ye kadar pilotlar araç statlarına bonus ve özel yetenekler kazandırır. Pilotlar yarış sandıklarından veya pilot sandıklarından çıkar.",
		"features": [
			"Pilot koleksiyonu ve aktif pilot seçimi",
			"Nadirliğe göre genel stat bonusu",
			"Pilota özel pasif yetenekler",
			"Efsanevi: Max Verstappen — tüm statlara bonus + virajlarda geç frenleme",
		],
	},
	"shop": {
		"title": "MAĞAZA & SANDIK",
		"subtitle": "Araç parçası kutuları ve F1 pilot sandıkları  •  Saf şans, garanti/pity sayacı yok  •  Şeffaf oranlar",
		"stage_label": "AKTİF (AŞAMA 8)",
		"description": "Para ve elmasla rastgele parça kutuları ve pilot sandıkları satın al. VIP kademen nadirlik şansını kalıcı olarak artırır.",
		"features": [
			"Rastgele parça kutuları (6 parça türü)",
			"Rastgele pilot sandıkları",
			"Yarış sonu ödül kutuları açılış animasyonu",
			"VIP şans bonusu ile ağırlıklı nadirlik zarı",
		],
	},
	"missions": {
		"title": "GÖREVLER",
		"subtitle": "Günlük, Haftalık ve Sponsor sözleşmeleri  •  Otomatik ilerleme takibi  •  VIP ek yuvaları",
		"stage_label": "AKTİF (AŞAMA 10)",
		"description": "Sollama, podyum, galibiyet ve GP hedefleri içeren görevleri tamamlayarak para, elmas ve sandık kazan.",
		"features": [
			"Günlük görevler (her gün yenilenir)",
			"Haftalık görevler (daha büyük ödüller)",
			"Sponsor görevleri (uzun vadeli hedefler)",
			"Otomatik ilerleme takibi ve ödül toplama",
		],
	},
	"leagues": {
		"title": "LİGLER",
		"subtitle": "Bronz → Şampiyon: 7 lig, kupa sistemi, yükselme ödülleri ve liderlik tablosu",
		"stage_label": "AKTİF (AŞAMA 11)",
		"description": "Yarışlardan kupa kazanarak ligler arasında yüksel. Her lig daha yüksek ödül çarpanı ve daha güçlü rakipler getirir.",
		"features": [
			"7 lig: Bronz, Gümüş, Altın, Platin, Elmas, Usta, Şampiyon",
			"30 aşamalı kariyer haritası",
			"Lige göre ödül çarpanı ve AI zorluğu",
		],
	},
	"vip": {
		"title": "VIP",
		"subtitle": "3 kademeli kalıcı güçlendirme: Bronz, Gümüş ve Altın Paddock  •  Oyun içi Elmasla açılır",
		"stage_label": "AKTİF (AŞAMA 9)",
		"description": "VIP kademeleri yarış parasını, nispi kutu şansını, kart yenileme hakkını, araç statlarını ve pit hızını artırır.",
		"features": [],
	},
	"design": {
		"title": "TASARIM STÜDYOSU",
		"subtitle": "Ön kanat, burun, sidepod, arka kanat, motor kapağı, jant, Halo ve 15 desen  •  12 hazır tasarım  •  Saf görsel",
		"stage_label": "GÖRSEL PAKET 3",
		"description": "Aracının şeklini, desenini ve renklerini tasarla. Tasarım yarışta aracına uygulanır; performansa etkisi yoktur.",
		"features": [],
	},
	"settings": {
		"title": "AYARLAR",
		"subtitle": "Profil, kontroller ve Geliştirici Modu",
		"stage_label": "AKTİF (AŞAMA 9)",
		"description": "Grafik kalitesi, FPS sınırı, ses seviyeleri, kontrol tuşları ve kayıt yönetimi. Gizli kodla Geliştirici Paneli de bu aşamada açılır.",
		"features": [
			"Çözünürlük, tam ekran, V-Sync ve FPS sınırı",
			"Ses ve müzik seviyeleri",
			"Kalıcı kayıt / yükleme sistemi",
			"Gizli kodla Geliştirici Hile Paneli",
		],
	},
}

# ==============================================================================
# DÜĞÜM REFERANSLARI
# ==============================================================================
var _player_name_label: Label
var _league_chip: PanelContainer
var _league_label: Label
var _vip_chip: PanelContainer
var _dev_button: Button
var _vip_label: Label
var _coins_label: Label
var _diamonds_label: Label
var _scroll: ScrollContainer
var _content_root: VBoxContainer
var _toast_container: VBoxContainer
var _nav_buttons: Dictionary = {}

var _current_screen: String = "home"
var _refresh_queued: bool = false


# ==============================================================================
# YAŞAM DÖNGÜSÜ
# ==============================================================================
func _ready() -> void:
	# Aşama 14: menüde motor sesi kapalı, kayıtlı ses ayarları uygulanır.
	AudioManager.stop_engine_audio()
	AudioManager.apply_audio_settings(GameState.audio_settings)
	_build_ui()
	_connect_signals()
	_refresh_top_bar()
	# Yarış sonundan "Mağaza & Sandık'a Git" gibi yönlendirmeler: istenen sekmeye geç ve alanı temizle.
	var start_tab: String = GameState.requested_menu_tab
	GameState.requested_menu_tab = ""
	_on_navigation_requested(start_tab if not start_tab.is_empty() else "home")
	_refresh_shop_badge()
	print("[F1 AutoRace PC] Aşama 1 başarıyla başlatıldı.")
	EventBus.notification_pushed.emit("Hoş geldin, %s! Garajın hazır." % GameState.player_name, COLOR_ACCENT)


## F12 Geliştirici Paneli artık her sahnede DevConsole autoload'u tarafından yönetilir (Aşama 9).


func _connect_signals() -> void:
	EventBus.dev_mode_changed.connect(func(_unlocked: bool) -> void: _refresh_top_bar())
	EventBus.currencies_changed.connect(_on_currencies_changed)
	EventBus.vip_changed.connect(_on_vip_changed)
	EventBus.state_changed.connect(_on_state_changed)
	EventBus.navigation_requested.connect(_on_navigation_requested)
	EventBus.notification_pushed.connect(_on_notification_pushed)
	EventBus.garage_updated.connect(_on_garage_updated)
	EventBus.driver_selected.connect(func(_driver_id: String) -> void: _on_state_changed())
	EventBus.drivers_updated.connect(_on_state_changed)
	EventBus.crates_updated.connect(_refresh_shop_badge)
	EventBus.missions_updated.connect(_refresh_shop_badge)
	EventBus.trophies_changed.connect(func(_t: int, _d: int) -> void:
		_refresh_top_bar()
		_refresh_shop_badge())
	EventBus.league_changed.connect(func(_old: int, _new: int) -> void: _refresh_top_bar())


# ==============================================================================
# ARAYÜZ İNŞASI
# ==============================================================================
func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var background: ColorRect = ColorRect.new()
	background.color = COLOR_BG
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side: String in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 12)
	add_child(margin)

	var root_vbox: VBoxContainer = VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 12)
	margin.add_child(root_vbox)

	root_vbox.add_child(_build_top_bar())

	var body: HBoxContainer = HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	root_vbox.add_child(body)

	body.add_child(_build_nav_panel())
	body.add_child(_build_content_panel())

	_build_toast_area()


func _build_top_bar() -> Control:
	var bar: PanelContainer = PanelContainer.new()
	bar.custom_minimum_size = Vector2(0, 64)
	bar.add_theme_stylebox_override("panel", _make_style(COLOR_PANEL, 10, COLOR_BORDER, 1, 16, 8))

	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	bar.add_child(row)

	# Logo
	var logo: PanelContainer = PanelContainer.new()
	logo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	logo.add_theme_stylebox_override("panel", _make_style(COLOR_ACCENT, 6, COLOR_TRANSPARENT, 0, 10, 4))
	logo.add_child(_make_label("F1", 22, Color.WHITE, true))
	row.add_child(logo)

	# Başlık + oyuncu adı
	var title_box: VBoxContainer = VBoxContainer.new()
	title_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_box.add_theme_constant_override("separation", -2)
	title_box.add_child(_make_label("AUTORACE PC", 18, COLOR_TEXT, true))
	_player_name_label = _make_label("", 13, COLOR_TEXT_DIM)
	title_box.add_child(_player_name_label)
	row.add_child(title_box)

	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)

	# Geliştirici modu açıkken [DEV F12] kısayolu (Aşama 9)
	_dev_button = Button.new()
	_dev_button.text = "[DEV F12]"
	_dev_button.focus_mode = Control.FOCUS_NONE
	_dev_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_dev_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_dev_button.add_theme_stylebox_override("normal", _make_style(Color(0.35, 0.15, 0.02), 6, Color(1.0, 0.55, 0.15), 1, 10, 4))
	_dev_button.add_theme_stylebox_override("hover", _make_style(Color(0.5, 0.22, 0.03), 6, Color(1.0, 0.7, 0.3), 1, 10, 4))
	_dev_button.add_theme_stylebox_override("pressed", _make_style(Color(0.25, 0.1, 0.0), 6, Color(1.0, 0.55, 0.15), 1, 10, 4))
	_dev_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_dev_button.add_theme_color_override("font_color", Color(1.0, 0.7, 0.3))
	_dev_button.add_theme_font_size_override("font_size", 13)
	_dev_button.pressed.connect(func() -> void: EventBus.dev_console_toggle_requested.emit())
	row.add_child(_dev_button)

	# Lig rozeti
	_league_label = _make_label("", 14, COLOR_TEXT, true)
	_league_chip = _make_chip(_league_label, COLOR_BORDER)
	row.add_child(_league_chip)

	# VIP rozeti (tıklanabilir → VIP sekmesi)
	_vip_label = _make_label("", 14, COLOR_TEXT, true)
	_vip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vip_chip = _make_chip(_vip_label, COLOR_BORDER)
	_vip_chip.mouse_filter = Control.MOUSE_FILTER_STOP
	_vip_chip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_vip_chip.tooltip_text = "VIP ekranını aç"
	_vip_chip.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			EventBus.navigation_requested.emit("vip"))
	row.add_child(_vip_chip)

	# Para
	_coins_label = _make_label("", 15, COLOR_COIN, true)
	row.add_child(_make_currency_chip("PARA", _coins_label, COLOR_COIN))

	# Elmas
	_diamonds_label = _make_label("", 15, COLOR_DIAMOND, true)
	row.add_child(_make_currency_chip("ELMAS", _diamonds_label, COLOR_DIAMOND))

	return bar


func _build_nav_panel() -> Control:
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(230, 0)
	panel.add_theme_stylebox_override("panel", _make_style(COLOR_PANEL, 10, COLOR_BORDER, 1, 12, 16))

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	panel.add_child(vbox)

	vbox.add_child(_make_label("NAVİGASYON", 12, COLOR_TEXT_DIM, true))
	var accent_line: ColorRect = ColorRect.new()
	accent_line.color = COLOR_ACCENT
	accent_line.custom_minimum_size = Vector2(40, 3)
	accent_line.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	vbox.add_child(accent_line)

	var gap: Control = Control.new()
	gap.custom_minimum_size = Vector2(0, 6)
	vbox.add_child(gap)

	for item: Dictionary in NAV_ITEMS:
		var screen_id: String = String(item.get("id", "home"))
		var button: Button = Button.new()
		button.text = String(item.get("label", screen_id))
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size = Vector2(0, 42)
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.pressed.connect(func() -> void: EventBus.navigation_requested.emit(screen_id))
		_apply_nav_style(button, false)
		vbox.add_child(button)
		_nav_buttons[screen_id] = button

	var filler: Control = Control.new()
	filler.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(filler)

	# Aşama 15: çıkış düğmesi + sürüm / oto-kayıt alt bilgisi.
	var quit_button: Button = UiKit.make_button("Oyundan Çık", _quit_game, false, 13, 36.0)
	quit_button.add_theme_stylebox_override("normal", _make_style(Color(0.35, 0.06, 0.06), 6, Color(0.85, 0.15, 0.12), 1, 12, 4))
	quit_button.add_theme_stylebox_override("hover", _make_style(Color(0.55, 0.08, 0.08), 6, Color(1.0, 0.3, 0.25), 1, 12, 4))
	quit_button.add_theme_color_override("font_color", Color(1.0, 0.82, 0.8))
	vbox.add_child(quit_button)
	vbox.add_child(_make_label("F1 AutoRace PC v%s  •  Oto-Kayıt Aktif" % GameConstants.GAME_VERSION, 11, COLOR_TEXT_DIM))
	vbox.add_child(_make_label("F12: Geliştirici Paneli", 11, COLOR_TEXT_DIM))

	return panel


func _build_content_panel() -> Control:
	var panel: PanelContainer = PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _make_style(COLOR_PANEL, 10, COLOR_BORDER, 1, 22, 18))

	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(_scroll)

	_content_root = VBoxContainer.new()
	_content_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_root.add_theme_constant_override("separation", 16)
	_scroll.add_child(_content_root)

	return panel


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
	_toast_container.offset_top = -420.0
	_toast_container.offset_right = -24.0
	_toast_container.offset_bottom = -24.0
	_toast_container.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_toast_container.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_toast_container)


# ==============================================================================
# EKRAN YÖNETİMİ
# ==============================================================================
func _on_navigation_requested(screen_id: String) -> void:
	var is_known: bool = screen_id == "home" or SCREEN_INFO.has(screen_id)
	_current_screen = screen_id if is_known else "home"
	_update_nav_highlight()
	_refresh_shop_badge()
	_render_current_screen()
	if _scroll != null:
		_scroll.scroll_vertical = 0


func _update_nav_highlight() -> void:
	for screen_id: String in _nav_buttons.keys():
		var button: Button = _nav_buttons[screen_id]
		if is_instance_valid(button):
			_apply_nav_style(button, screen_id == _current_screen)


func _render_current_screen() -> void:
	if _content_root == null:
		return
	for child: Node in _content_root.get_children():
		_content_root.remove_child(child)
		child.queue_free()

	if _current_screen == "home":
		_build_home_screen()
	elif _current_screen == "garage":
		_build_garage_screen()
	elif _current_screen == "race_modes":
		_build_panel_screen("race_modes", RaceModesPanel.new())
	elif _current_screen == "leagues":
		_build_panel_screen("leagues", LeaguesPanel.new())
	elif _current_screen == "missions":
		_build_panel_screen("missions", MissionsPanel.new())
	elif _current_screen == "vip":
		_build_panel_screen("vip", VipPanel.new())
	elif _current_screen == "design":
		_build_panel_screen("design", CarDesignPanel.new())
	elif _current_screen == "settings":
		_build_panel_screen("settings", SettingsPanel.new())
	elif _current_screen == "shop":
		_build_shop_screen()
	elif _current_screen == "drivers":
		_build_drivers_screen()
	else:
		_build_info_screen(_current_screen)


# ------------------------------------------------------------------------------
# MAĞAZA & SANDIK (Aşama 8)
# ------------------------------------------------------------------------------
func _build_shop_screen() -> void:
	# Başlık statiktir; mağaza paneli kendi kendini yeniler (kutu sayıları, bakiye, VIP oranları).
	var info: Dictionary = SCREEN_INFO.get("shop", {})
	_content_root.add_child(_make_screen_header(String(info.get("title", "MAĞAZA & SANDIK")), String(info.get("subtitle", ""))))
	var panel: ShopPanel = ShopPanel.new()
	panel.name = "ShopPanel"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_root.add_child(panel)


## Kendi kendini yenileyen panel ekranları (VIP, Ayarlar ...): statik başlık + panel.
func _build_panel_screen(screen_id: String, panel: Control) -> void:
	var info: Dictionary = SCREEN_INFO.get(screen_id, {})
	_content_root.add_child(_make_screen_header(String(info.get("title", "")), String(info.get("subtitle", ""))))
	panel.name = "%sPanel" % screen_id.capitalize()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_root.add_child(panel)


## Sol menü canlı sayaçları: "Mağaza & Sandık [2]" (ücretsiz kutu), "Görevler [3]" (alınabilir ödül),
## "Ligler [1]" (alınabilir lig ödülü). Adı geriye dönük uyumluluk için korunur.
func _refresh_shop_badge() -> void:
	_set_nav_badge("shop", "Mağaza & Sandık", GameState.get_total_owned_crates(), COLOR_COIN)
	_set_nav_badge("missions", "Görevler", GameState.get_claimable_mission_count(), COLOR_SUCCESS)
	if GameState.has_method("get_claimable_league_reward_count"):
		_set_nav_badge("leagues", "Ligler", int(GameState.call("get_claimable_league_reward_count")), COLOR_SUCCESS)


func _set_nav_badge(screen_id: String, label: String, count: int, color: Color) -> void:
	if not _nav_buttons.has(screen_id):
		return
	var button: Button = _nav_buttons[screen_id]
	button.text = "%s [%d]" % [label, count] if count > 0 else label
	if count > 0:
		button.add_theme_color_override("font_color", color)
	else:
		button.add_theme_color_override("font_color", COLOR_TEXT if _current_screen == screen_id else COLOR_TEXT_DIM)


# ------------------------------------------------------------------------------
# PİLOTLAR (Aşama 7)
# ------------------------------------------------------------------------------
func _build_drivers_screen() -> void:
	# Başlık statiktir; pilot paneli kendi kendini yeniler.
	var info: Dictionary = SCREEN_INFO.get("drivers", {})
	_content_root.add_child(_make_screen_header(String(info.get("title", "PİLOTLAR")), String(info.get("subtitle", ""))))
	var panel: DriversPanel = DriversPanel.new()
	panel.name = "DriversPanel"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_root.add_child(panel)


## Ana Menü: aktif pilot + Toplam PR (parça + pilot) özet kartı.
func _make_driver_summary_card() -> Control:
	var driver: Dictionary = GameState.get_active_driver_data()
	var stats: Dictionary = GameState.calculate_base_car_stats()
	var driver_id: String = String(driver.get("id", ""))
	var rarity: int = int(driver.get("rarity", 0))
	var rarity_color: Color = GameConstants.get_rarity_color(rarity)
	var mastery: int = int(driver.get("mastery_level", 1))

	var panel: PanelContainer = PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style: StyleBoxFlat = _make_style(COLOR_PANEL_LIGHT, 10, rarity_color, 0, 18, 12)
	style.border_width_left = 4
	panel.add_theme_stylebox_override("panel", style)

	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	panel.add_child(row)

	# Takım renk şeridi
	var livery: VBoxContainer = VBoxContainer.new()
	livery.add_theme_constant_override("separation", 0)
	var primary: ColorRect = ColorRect.new()
	primary.color = driver.get("primary_color", COLOR_ACCENT)
	primary.custom_minimum_size = Vector2(8, 46)
	livery.add_child(primary)
	var secondary: ColorRect = ColorRect.new()
	secondary.color = driver.get("secondary_color", COLOR_TEXT)
	secondary.custom_minimum_size = Vector2(8, 18)
	livery.add_child(secondary)
	row.add_child(livery)

	var info: VBoxContainer = VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 2)
	info.add_child(_make_label("AKTİF PİLOT", 11, COLOR_TEXT_DIM, true))
	info.add_child(_make_label("%s  (%s)" % [String(driver.get("name", "")), String(driver.get("short_name", ""))], 20, COLOR_TEXT, true))
	info.add_child(_make_label("%s  •  %s  •  Ustalık Sv. %d/%d  •  %s" % [
		String(driver.get("team_name", "")), GameConstants.get_rarity_name(rarity), mastery, DriverDatabase.MASTERY_MAX,
		DriverDatabase.get_all_stat_text(driver_id, mastery)], 13, rarity_color, true))
	var ability: Label = _make_label("%s: %s" % [String(driver.get("special_name", "")), String(driver.get("special_desc", ""))], 12, COLOR_TEXT_DIM)
	ability.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(ability)
	row.add_child(info)

	# Parçalar PR + Pilot PR = Toplam Araç Gücü (PR)
	var total_box: VBoxContainer = VBoxContainer.new()
	total_box.add_theme_constant_override("separation", -2)
	var caption: Label = _make_label("TOPLAM ARAÇ GÜCÜ (PR)", 11, COLOR_TEXT_DIM, true)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	total_box.add_child(caption)
	var total: Label = _make_label("%d" % int(stats.get("total_pr", 0)), 34, COLOR_COIN, true)
	total.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	total_box.add_child(total)
	var breakdown: Label = _make_label("Parçalar %d + Pilot %d" % [int(stats.get("parts_pr", 0)), int(stats.get("driver_pr", 0))], 12, COLOR_TEXT_DIM)
	breakdown.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	total_box.add_child(breakdown)
	var speed: Label = _make_label("~%d km/s düzlük" % roundi(float(stats.get("est_top_speed_kmh", 0.0))), 12, COLOR_TEXT_DIM)
	speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	total_box.add_child(speed)
	row.add_child(total_box)

	var button: Button = _make_secondary_button("Pilotlar", func() -> void: EventBus.navigation_requested.emit("drivers"), 13, 36)
	button.custom_minimum_size.x = 110
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(button)
	return panel


# ------------------------------------------------------------------------------
# GARAJ (Aşama 6)
# ------------------------------------------------------------------------------
func _build_garage_screen() -> void:
	# Başlık statiktir; canlı değerler (PR, hız, para) GaragePanel ve üst barda kendiliğinden yenilenir.
	var info: Dictionary = SCREEN_INFO.get("garage", {})
	_content_root.add_child(_make_screen_header(String(info.get("title", "GARAJ")), String(info.get("subtitle", ""))))
	var garage: GaragePanel = GaragePanel.new()
	garage.name = "GaragePanel"
	garage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_root.add_child(garage)


# ------------------------------------------------------------------------------
# ANA MENÜ (GARAJ ÖZETİ)
# ------------------------------------------------------------------------------
func _build_home_screen() -> void:
	var league: Dictionary = GameState.get_current_league()
	var subtitle: String = "Aktif Pilot: %s   •   Kariyer Aşaması %d / %d   •   %s Lig" % [
		GameState.get_active_driver_display_name(),
		GameState.career_stage,
		GameConstants.MAX_CAREER_STAGE,
		String(league.get("name", "")),
	]
	_content_root.add_child(_make_screen_header("ANA MENÜ — GARAJ ÖZETİ", subtitle))

	# Aktif pilot + Toplam PR (EventBus.driver_selected / drivers_updated ile canlı)
	_content_root.add_child(_make_driver_summary_card())

	# Hızlı eylemler: yarış başlatma + test sahneleri + pist özeti
	_content_root.add_child(_make_section_title("HIZLI EYLEMLER"))
	_content_root.add_child(_make_race_launch_card())
	_content_root.add_child(_make_track_summary_card())

	# Takılı parçalar (EventBus.garage_updated ile canlı)
	_content_root.add_child(_make_parts_section_header())
	var grid: GridContainer = GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	for part_type: int in GameConstants.PartType.values():
		grid.add_child(_make_part_card(part_type))
	_content_root.add_child(grid)

	# Statlar + VIP
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_make_stats_panel())
	row.add_child(_make_vip_panel())
	_content_root.add_child(row)

	# Kariyer özeti
	_content_root.add_child(_make_section_title("KARİYER ÖZETİ"))
	_content_root.add_child(_make_career_row())


func _make_part_card(part_type: int) -> Control:
	var part: Dictionary = GameState.get_equipped_part(part_type)
	var level: int = int(part.get("level", 1))
	var rarity: int = int(part.get("rarity", GameConstants.Rarity.COMMON))
	var rarity_color: Color = GameConstants.get_rarity_color(rarity)

	var card: PanelContainer = PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style: StyleBoxFlat = _make_style(COLOR_PANEL_LIGHT, 8, rarity_color, 0, 14, 10)
	style.border_width_left = 4
	card.add_theme_stylebox_override("panel", style)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	card.add_child(vbox)

	var header: HBoxContainer = HBoxContainer.new()
	var name_label: Label = _make_label(GameConstants.get_part_name(part_type).to_upper(), 14, COLOR_TEXT, true)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(name_label)
	header.add_child(_make_label(GameConstants.get_rarity_name(rarity), 12, rarity_color, true))
	vbox.add_child(header)

	if part.is_empty():
		vbox.add_child(_make_label("Takılı parça yok", 13, COLOR_TEXT_DIM))
		return card

	var level_row: HBoxContainer = HBoxContainer.new()
	level_row.add_theme_constant_override("separation", 8)
	var level_label: Label = _make_label("Seviye %d / %d" % [level, GameConstants.MAX_PART_LEVEL], 20, COLOR_TEXT, true)
	level_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	level_row.add_child(level_label)
	level_row.add_child(_make_label("%d PR" % PartManager.get_part_power_rating(part), 16, COLOR_COIN, true))
	vbox.add_child(level_row)
	vbox.add_child(_make_progress_bar(float(level), float(GameConstants.MAX_PART_LEVEL), rarity_color, 8))

	# Gerçek F1 görevi: ana + ikincil stat katkısı (Sv.1 Sıradan'a göre).
	var bonuses: Dictionary = PartManager.get_part_stat_bonuses(part)
	var effect_lines: PackedStringArray = PackedStringArray()
	for bonus: Variant in bonuses.get("bonuses", []):
		var entry: Dictionary = bonus
		effect_lines.append("%s: %s" % [String(entry.get("role", "")), String(entry.get("text", ""))])
	var effect_label: Label = _make_label("\n".join(effect_lines), 11, COLOR_TEXT_DIM)
	effect_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(effect_label)

	if not GameState.get_merge_candidates(String(part.get("uid", ""))).is_empty():
		vbox.add_child(_make_label("↑ BİRLEŞTİRİLEBİLİR (envanterde eşi var)", 11, COLOR_SUCCESS, true))
	return card


func _make_stats_panel() -> Control:
	var stats: Dictionary = GameState.calculate_base_car_stats()

	var panel: PanelContainer = PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _make_style(COLOR_PANEL_LIGHT, 8, COLOR_BORDER, 1, 16, 14))

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	panel.add_child(vbox)

	var header: HBoxContainer = HBoxContainer.new()
	var title: Label = _make_label("ARAÇ PERFORMANSI", 14, COLOR_TEXT, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	header.add_child(_make_label("ARAÇ GÜCÜ  %d PR  •  ~%d km/s" % [int(stats.get("power_rating", 0)), roundi(float(stats.get("est_top_speed_kmh", 0.0)))], 14, COLOR_ACCENT, true))
	vbox.add_child(header)

	for score_key: String in PartManager.SCORE_ORDER:
		var value: float = float(stats.get(score_key, 0.0))
		var stat_color: Color = PartManager.SCORE_COLORS.get(score_key, COLOR_ACCENT)

		var stat_row: HBoxContainer = HBoxContainer.new()
		stat_row.add_theme_constant_override("separation", 10)

		var name_label: Label = _make_label(String(PartManager.SCORE_NAMES.get(score_key, score_key)), 13, COLOR_TEXT)
		name_label.custom_minimum_size = Vector2(170, 0)
		stat_row.add_child(name_label)

		var bar: ProgressBar = _make_progress_bar(value, GameConstants.STAT_SCORE_MAX, stat_color, 12)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		stat_row.add_child(bar)

		var value_label: Label = _make_label("%d" % roundi(value), 13, COLOR_TEXT, true)
		value_label.custom_minimum_size = Vector2(50, 0)
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		stat_row.add_child(value_label)

		vbox.add_child(stat_row)

	var vip_bonus: float = float(stats.get("vip_stat_bonus", 0.0))
	var note: String = "Skor: Sv.1 Sıradan = 30, Sv.13 Efsanevi = 100  •  Pilot: %s" % "%s (%s)" % [DriverDatabase.get_all_stat_text(GameState.active_driver_id, GameState.get_driver_mastery(GameState.active_driver_id)), String(GameState.get_active_driver_data().get("name", ""))]
	if vip_bonus > 0.0:
		note = "VIP stat bonusu dahil: +%d%%  •  %s" % [roundi(vip_bonus * 100.0), note]
	vbox.add_child(_make_label(note, 11, COLOR_TEXT_DIM))
	return panel


func _make_vip_panel() -> Control:
	var bonuses: Dictionary = GameState.get_vip_bonuses()
	var vip_color: Color = bonuses.get("color", COLOR_TEXT_DIM)

	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(300, 0)
	var style: StyleBoxFlat = _make_style(COLOR_PANEL_LIGHT, 8, vip_color, 0, 16, 14)
	style.border_width_top = 3
	panel.add_theme_stylebox_override("panel", style)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	panel.add_child(vbox)

	vbox.add_child(_make_label("AKTİF VIP KADEMESİ", 12, COLOR_TEXT_DIM, true))
	vbox.add_child(_make_label(String(bonuses.get("name", "Standart")).to_upper(), 22, vip_color, true))

	vbox.add_child(_make_key_value_row("Para Çarpanı", "x%.2f" % float(bonuses.get("coin_multiplier", 1.0))))
	vbox.add_child(_make_key_value_row("Nadirlik Şansı (nispi)", "×%.2f" % (1.0 + float(bonuses.get("rarity_luck_bonus", 0.0)))))
	vbox.add_child(_make_key_value_row("Araç Stat Bonusu", "+%%%.1f" % (float(bonuses.get("stat_bonus", 0.0)) * 100.0)))
	vbox.add_child(_make_key_value_row("Kart Yenileme", "%d hak" % int(bonuses.get("card_rerolls", 0))))
	vbox.add_child(_make_key_value_row("Pit Stop Hızı", "+%d%%" % roundi(float(bonuses.get("pit_speed_bonus", 0.0)) * 100.0)))

	var description: Label = _make_label(String(bonuses.get("description", "")), 11, COLOR_TEXT_DIM)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(description)
	return panel


func _make_career_row() -> Control:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var stats: Dictionary = GameState.career_stats
	row.add_child(_make_stat_tile("Toplam Yarış", _format_number(int(stats.get("total_races", 0))), COLOR_TEXT))
	row.add_child(_make_stat_tile("Galibiyet", _format_number(int(stats.get("wins", 0))), COLOR_COIN))
	row.add_child(_make_stat_tile("Podyum", _format_number(int(stats.get("podiums", 0))), COLOR_SUCCESS))
	row.add_child(_make_stat_tile("Sollama", _format_number(int(stats.get("total_overtakes", 0))), COLOR_DIAMOND))
	row.add_child(_make_stat_tile("Kupa", _format_number(GameState.trophies), COLOR_ACCENT))
	row.add_child(_make_stat_tile("Envanter", "%d parça" % GameState.part_inventory.size(), COLOR_TEXT))
	row.add_child(_make_stat_tile("Birleştirilebilir", "%d çift" % GameState.count_mergeable_pairs(), COLOR_SUCCESS))
	return row


# ------------------------------------------------------------------------------
# BİLGİ EKRANLARI (sonraki aşamalarda aktif olacak modüller)
# ------------------------------------------------------------------------------
func _build_info_screen(screen_id: String) -> void:
	var info: Dictionary = SCREEN_INFO.get(screen_id, {})
	if info.is_empty():
		_build_home_screen()
		return

	_content_root.add_child(_make_screen_header(String(info.get("title", "")), String(info.get("subtitle", ""))))

	var card: PanelContainer = PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style: StyleBoxFlat = _make_style(COLOR_PANEL_LIGHT, 10, COLOR_ACCENT, 0, 20, 18)
	style.border_width_top = 3
	card.add_theme_stylebox_override("panel", style)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	card.add_child(vbox)

	var badge_row: HBoxContainer = HBoxContainer.new()
	badge_row.add_theme_constant_override("separation", 10)
	var badge: PanelContainer = PanelContainer.new()
	badge.add_theme_stylebox_override("panel", _make_style(COLOR_ACCENT, 4, COLOR_TRANSPARENT, 0, 10, 4))
	badge.add_child(_make_label(String(info.get("stage_label", "")), 12, Color.WHITE, true))
	badge_row.add_child(badge)
	var status: Label = _make_label("Modül iskeleti hazır  •  Geliştirme planında", 12, COLOR_TEXT_DIM)
	status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge_row.add_child(status)
	vbox.add_child(badge_row)

	var description: Label = _make_label(String(info.get("description", "")), 14, COLOR_TEXT)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(description)

	vbox.add_child(_make_label("PLANLANAN ÖZELLİKLER", 12, COLOR_TEXT_DIM, true))
	var features: Array = info.get("features", [])
	for feature: Variant in features:
		var feature_row: HBoxContainer = HBoxContainer.new()
		feature_row.add_theme_constant_override("separation", 8)
		var bullet: ColorRect = ColorRect.new()
		bullet.color = COLOR_ACCENT
		bullet.custom_minimum_size = Vector2(6, 6)
		bullet.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		feature_row.add_child(bullet)
		var feature_label: Label = _make_label(String(feature), 13, COLOR_TEXT)
		feature_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		feature_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		feature_row.add_child(feature_label)
		vbox.add_child(feature_row)

	_content_root.add_child(card)

	var extra: Control = _build_screen_extra(screen_id)
	if extra != null:
		_content_root.add_child(extra)


func _build_screen_extra(screen_id: String) -> Control:
	match screen_id:
		"race_modes":
			return _build_race_modes_extra()
		"leagues":
			return _build_leagues_extra()
		"settings":
			return _build_settings_extra()
	return null


func _build_race_modes_extra() -> Control:
	var wrapper: VBoxContainer = VBoxContainer.new()
	wrapper.add_theme_constant_override("separation", 14)
	wrapper.add_child(_make_race_launch_card())
	wrapper.add_child(_make_track_summary_card())

	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	for mode: int in GameConstants.RaceMode.values():
		var config: Dictionary = GameConstants.get_race_mode_config(mode)
		var panel: PanelContainer = _make_sub_panel()
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var vbox: VBoxContainer = panel.get_child(0) as VBoxContainer

		vbox.add_child(_make_label(String(config.get("name", "")).to_upper(), 15, COLOR_TEXT, true))
		var description: Label = _make_label(String(config.get("description", "")), 12, COLOR_TEXT_DIM)
		description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vbox.add_child(description)

		var min_laps: int = int(config.get("min_laps", 5))
		var max_laps: int = int(config.get("max_laps", 5))
		var laps_text: String = "%d" % min_laps if min_laps == max_laps else "%d–%d" % [min_laps, max_laps]
		vbox.add_child(_make_key_value_row("Tur Sayısı", laps_text))
		vbox.add_child(_make_key_value_row("Araç Sayısı", "%d" % int(config.get("car_count", 8))))
		var interval: int = int(config.get("card_interval_laps", 1))
		vbox.add_child(_make_key_value_row("Yetenek Kartı", "Her tur" if interval <= 1 else "Her %d turda bir" % interval))
		vbox.add_child(_make_key_value_row("Ödül Çarpanı", "x%.1f" % float(config.get("reward_multiplier", 1.0))))
		vbox.add_child(_make_key_value_row("Lastik / Pit", "Var" if bool(config.get("pit_stops", false)) else "Yok"))
		vbox.add_child(_make_key_value_row("Bayrak / Güvenlik Aracı", "Var" if bool(config.get("race_flags", false)) else "Yok"))
		vbox.add_child(_make_key_value_row("Yarış Ortası Kayıt", "Var" if bool(config.get("mid_race_save", false)) else "Yok"))
		row.add_child(panel)
	wrapper.add_child(row)

	var calendar: Array[Dictionary] = TrackDatabase.get_season_calendar()
	wrapper.add_child(_make_section_title("GP SEZON TAKVİMİ — %d YARIŞ" % calendar.size()))
	wrapper.add_child(_build_track_calendar_grid(calendar))
	return wrapper


# ------------------------------------------------------------------------------
# PİST VERİTABANI (Aşama 2)
# ------------------------------------------------------------------------------
func _open_track_preview() -> void:
	get_tree().change_scene_to_file(TRACK_PREVIEW_SCENE)


func _make_track_summary_card() -> Control:
	var tracks: Array[Dictionary] = TrackDatabase.get_all_tracks()
	var shortest: Dictionary = {}
	var longest: Dictionary = {}
	var night_count: int = 0
	var street_count: int = 0
	for track: Dictionary in tracks:
		var length: float = float(track.get("length_meters", 0.0))
		if shortest.is_empty() or length < float(shortest.get("length_meters", 0.0)):
			shortest = track
		if longest.is_empty() or length > float(longest.get("length_meters", 0.0)):
			longest = track
		if String(track.get("theme", "")) == "night":
			night_count += 1
		if float(track.get("track_width", 20.0)) <= 15.0:
			street_count += 1

	var istanbul_round: int = TrackDatabase.SEASON_ORDER.find("istanbul_park") + 1

	var panel: PanelContainer = PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style: StyleBoxFlat = _make_style(COLOR_PANEL_LIGHT, 10, COLOR_ACCENT, 0, 18, 14)
	style.border_width_left = 4
	panel.add_theme_stylebox_override("panel", style)

	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	panel.add_child(row)

	var info: VBoxContainer = VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 4)
	info.add_child(_make_label("PİST VERİTABANI — %d F1 PİSTİ HAZIR" % tracks.size(), 15, COLOR_TEXT, true))
	if istanbul_round > 0:
		info.add_child(_make_label("İstanbul Park (Türkiye GP) dahil — sezonun %d. yarışı" % istanbul_round, 13, COLOR_SUCCESS, true))
	info.add_child(_make_key_value_row("En uzun pist", "%s  •  %s m" % [
		String(longest.get("name", "-")), _format_number(roundi(float(longest.get("length_meters", 0.0))))]))
	info.add_child(_make_key_value_row("En kısa pist", "%s  •  %s m" % [
		String(shortest.get("name", "-")), _format_number(roundi(float(shortest.get("length_meters", 0.0))))]))
	info.add_child(_make_key_value_row("Gece yarışı / Cadde pisti", "%d / %d" % [night_count, street_count]))
	info.add_child(_make_key_value_row("Toplam sezon mesafesi (1 tur)", "%.1f km" % TrackDatabase.get_total_season_length_km()))
	row.add_child(info)
	return panel


# ------------------------------------------------------------------------------
# YARIŞ BAŞLATMA (Aşama 4) + TEST SAHNELERİ (Aşama 2–3)
# ------------------------------------------------------------------------------
func _make_race_launch_card() -> Control:
	var panel: PanelContainer = PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style: StyleBoxFlat = _make_style(COLOR_PANEL_LIGHT, 10, COLOR_ACCENT, 0, 18, 14)
	style.border_width_top = 3
	panel.add_theme_stylebox_override("panel", style)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)
	vbox.add_child(_make_label("YARIŞ BAŞLAT", 15, COLOR_TEXT, true))

	# Aşama 11: Kariyer devam + Hızlı Lig Yarışı (5 tur / 8 araç / rastgele pist).
	var quick_row: HBoxContainer = HBoxContainer.new()
	quick_row.add_theme_constant_override("separation", 10)
	var career_button: Button = _make_action_button("Kariyer Devam Et (Aşama %d/%d)" % [GameState.career_stage, CareerDatabase.TOTAL_STAGES],
		func() -> void: GameState.launch_race(GameState.make_career_race_config(GameState.career_stage)))
	career_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quick_row.add_child(career_button)
	var normal_button: Button = _make_action_button("Hızlı Lig Yarışı (5 Tur)", _start_normal_race)
	normal_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quick_row.add_child(normal_button)
	vbox.add_child(quick_row)

	var gp_row: HBoxContainer = HBoxContainer.new()
	gp_row.add_theme_constant_override("separation", 10)
	var gp_button: Button = _make_action_button(GP_RACE_BUTTON_TEXT, func() -> void: _start_gp_race("random"))
	gp_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gp_row.add_child(gp_button)
	var istanbul_button: Button = _make_secondary_button("İstanbul Park 22 Araç GP Testi", func() -> void: _start_gp_race("istanbul_park"))
	istanbul_button.custom_minimum_size = Vector2(250, 46)
	gp_row.add_child(istanbul_button)
	vbox.add_child(gp_row)

	var helper_row: HBoxContainer = HBoxContainer.new()
	helper_row.add_theme_constant_override("separation", 8)
	helper_row.add_child(_make_label("Test sahneleri:", 12, COLOR_TEXT_DIM))
	helper_row.add_child(_make_secondary_button(TRACK_PREVIEW_BUTTON_TEXT, _open_track_preview, 12, 32))
	helper_row.add_child(_make_secondary_button(TEST_DRIVE_BUTTON_TEXT, _open_test_drive, 12, 32))
	vbox.add_child(helper_row)
	return panel


## Hızlı lig yarışı: 5 tur / 8 araç / rastgele pist, lig AI temposu.
func _start_normal_race() -> void:
	GameState.launch_race(GameState.make_league_race_config())


## track_id: "random" veya pist kimliği. Tur sayısı pistin GP tur sayısıdır (40–60).
func _start_gp_race(track_id: String) -> void:
	GameState.launch_race({
		"mode": "grand_prix",
		"race_type": "gp",
		"track_id": track_id,
		"car_count": 22,
		"total_laps": -1,
	})


func _open_test_drive() -> void:
	get_tree().change_scene_to_file(TEST_DRIVE_SCENE)


func _make_secondary_button(text: String, callback: Callable, font_size: int = 14, height: int = 46) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.custom_minimum_size = Vector2(0, height)
	button.add_theme_stylebox_override("normal", _make_style(COLOR_PANEL, 8, COLOR_BORDER, 1, 14, 6))
	button.add_theme_stylebox_override("hover", _make_style(COLOR_PANEL.lightened(0.08), 8, COLOR_ACCENT, 1, 14, 6))
	button.add_theme_stylebox_override("pressed", _make_style(COLOR_PANEL.darkened(0.2), 8, COLOR_ACCENT, 1, 14, 6))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_font_size_override("font_size", font_size)
	button.add_theme_color_override("font_color", COLOR_TEXT)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.pressed.connect(callback)
	return button


func _build_track_calendar_grid(calendar: Array[Dictionary]) -> Control:
	var grid: GridContainer = GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	for track: Dictionary in calendar:
		var is_istanbul: bool = String(track.get("id", "")) == "istanbul_park"
		var cell: PanelContainer = PanelContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cell_style: StyleBoxFlat = _make_style(COLOR_PANEL_LIGHT, 6, COLOR_ACCENT if is_istanbul else COLOR_BORDER, 1, 10, 6)
		if is_istanbul:
			cell_style.border_width_left = 4
		cell.add_theme_stylebox_override("panel", cell_style)

		var vbox: VBoxContainer = VBoxContainer.new()
		vbox.add_theme_constant_override("separation", 0)
		var title_label: Label = _make_label("%02d  %s" % [int(track.get("round", 0)), String(track.get("name", ""))], 13, COLOR_TEXT, true)
		title_label.clip_text = true
		vbox.add_child(title_label)
		var detail: Label = _make_label("%s  •  %s m  •  %d tur  •  %s" % [
			String(track.get("country", "")),
			_format_number(roundi(float(track.get("length_meters", 0.0)))),
			int(track.get("gp_laps", 0)),
			TrackDatabase.get_theme_name(String(track.get("theme", ""))),
		], 11, COLOR_TEXT_DIM)
		detail.clip_text = true
		vbox.add_child(detail)
		cell.add_child(vbox)
		grid.add_child(cell)
	return grid


## Ana Menü "Takılı Parçalar" başlığı + "Garaja Git" kısayolu.
func _make_parts_section_header() -> Control:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var title: Control = _make_section_title("TAKILI PARÇALAR")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	var pairs: int = GameState.count_mergeable_pairs()
	if pairs > 0:
		var hint: Label = _make_label("↑ %d birleştirilebilir çift" % pairs, 12, COLOR_SUCCESS, true)
		hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(hint)
	var button: Button = _make_secondary_button("Garaja Git", func() -> void: EventBus.navigation_requested.emit("garage"), 12, 30)
	button.custom_minimum_size.x = 130
	row.add_child(button)
	return row


func _build_leagues_extra() -> Control:
	var current_index: int = int(GameState.get_current_league().get("index", 0))
	var panel: PanelContainer = _make_sub_panel()
	var vbox: VBoxContainer = panel.get_child(0) as VBoxContainer
	vbox.add_child(_make_label("LİG TABLOSU  •  Kupan: %s" % _format_number(GameState.trophies), 13, COLOR_TEXT, true))
	for i: int in range(GameConstants.LEAGUES.size()):
		var league: Dictionary = GameConstants.LEAGUES[i]
		var league_color: Color = league.get("color", COLOR_TEXT)
		var is_current: bool = i == current_index

		var item: PanelContainer = PanelContainer.new()
		var item_style: StyleBoxFlat = _make_style(COLOR_PANEL if is_current else COLOR_TRANSPARENT, 6, league_color, 0, 12, 6)
		item_style.border_width_left = 4
		item.add_theme_stylebox_override("panel", item_style)

		var item_row: HBoxContainer = HBoxContainer.new()
		item_row.add_theme_constant_override("separation", 10)
		var name_label: Label = _make_label("%s Lig%s" % [String(league.get("name", "")), "  (MEVCUT)" if is_current else ""], 14, league_color, true)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		item_row.add_child(name_label)
		item_row.add_child(_make_label("%s+ kupa" % _format_number(int(league.get("trophy_threshold", 0))), 13, COLOR_TEXT_DIM))
		var mult_label: Label = _make_label("x%.2f ödül" % float(league.get("reward_multiplier", 1.0)), 13, COLOR_TEXT)
		mult_label.custom_minimum_size = Vector2(90, 0)
		mult_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		item_row.add_child(mult_label)
		item.add_child(item_row)
		vbox.add_child(item)
	vbox.add_child(_make_key_value_row("Kariyer Aşaması", "%d / %d" % [GameState.career_stage, GameConstants.MAX_CAREER_STAGE]))
	return panel


func _build_settings_extra() -> Control:
	var panel: PanelContainer = _make_sub_panel()
	var vbox: VBoxContainer = panel.get_child(0) as VBoxContainer
	vbox.add_child(_make_label("KONTROLLER", 13, COLOR_TEXT, true))
	vbox.add_child(_make_key_value_row("Sola Kay", "A  /  Sol Ok"))
	vbox.add_child(_make_key_value_row("Sağa Kay", "D  /  Sağ Ok"))
	vbox.add_child(_make_key_value_row("Pit Stop İsteği (GP)", "P"))
	vbox.add_child(_make_key_value_row("Yarışı Duraklat", "Escape"))
	vbox.add_child(_make_key_value_row("Geliştirici Konsolu", "F12"))
	return panel


# ==============================================================================
# SİNYAL DİNLEYİCİLERİ
# ==============================================================================
func _on_currencies_changed(coins: int, diamonds: int) -> void:
	if _coins_label != null:
		_coins_label.text = _format_number(coins)
	if _diamonds_label != null:
		_diamonds_label.text = _format_number(diamonds)


func _on_vip_changed(_vip_level: int) -> void:
	_refresh_top_bar()


func _on_state_changed() -> void:
	# Aynı karede gelen birden fazla değişikliği tek yenilemede birleştir.
	if _refresh_queued:
		return
	_refresh_queued = true
	_deferred_refresh.call_deferred()


func _deferred_refresh() -> void:
	_refresh_queued = false
	_refresh_top_bar()
	# Garaj ekranı kendi kendini yeniler (seçim, filtre ve kaydırma konumu korunur).
	if _current_screen in SELF_REFRESHING_SCREENS:
		return
	_render_current_screen()


## Garajda parça takıldı / birleştirildi / satıldı: üst bar ve Ana Menü özeti güncel kalır.
func _on_garage_updated() -> void:
	_on_state_changed()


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
	var style: StyleBoxFlat = _make_style(COLOR_PANEL_LIGHT, 8, color, 1, 14, 10)
	style.border_width_left = 4
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	style.shadow_size = 8
	toast.add_theme_stylebox_override("panel", style)

	var label: Label = _make_label(message, 13, COLOR_TEXT)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast.add_child(label)

	toast.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_toast_container.add_child(toast)

	var tween: Tween = toast.create_tween()
	tween.tween_property(toast, "modulate:a", 1.0, 0.25)
	tween.tween_interval(TOAST_DURATION_SEC)
	tween.tween_property(toast, "modulate:a", 0.0, 0.4)
	tween.tween_callback(toast.queue_free)


# ==============================================================================
# ÜST BAR GÜNCELLEME
# ==============================================================================
func _refresh_top_bar() -> void:
	if _player_name_label == null:
		return
	_player_name_label.text = "Pilot: %s" % GameState.player_name
	if _dev_button != null:
		_dev_button.visible = GameState.dev_mode_unlocked

	var league: Dictionary = GameState.get_current_league()
	var league_color: Color = league.get("color", COLOR_TEXT)
	_league_label.text = "%s LİG  •  %s KUPA" % [String(league.get("name", "")).to_upper(), _format_number(GameState.trophies)]
	_league_label.add_theme_color_override("font_color", league_color)
	_league_chip.add_theme_stylebox_override("panel", _make_style(COLOR_PANEL_LIGHT, 6, league_color, 1, 12, 6))

	var vip: Dictionary = GameState.get_vip_bonuses()
	var vip_color: Color = vip.get("color", COLOR_TEXT_DIM)
	_vip_label.text = "VIP %d" % GameState.vip_level if GameState.vip_level > 0 else "VIP YOK"
	_vip_label.add_theme_color_override("font_color", vip_color)
	_vip_chip.add_theme_stylebox_override("panel", _make_style(COLOR_PANEL_LIGHT, 6, vip_color, 1, 12, 6))

	_on_currencies_changed(GameState.coins, GameState.diamonds)


func _apply_nav_style(button: Button, active: bool) -> void:
	var normal: StyleBoxFlat
	if active:
		normal = _make_style(COLOR_PANEL_LIGHT, 6, COLOR_ACCENT, 0, 14, 6)
		normal.border_width_left = 4
	else:
		normal = _make_style(COLOR_TRANSPARENT, 6, COLOR_TRANSPARENT, 0, 18, 6)
	var hover: StyleBoxFlat = _make_style(COLOR_PANEL_LIGHT, 6, COLOR_ACCENT if active else COLOR_BORDER, 0, 14 if active else 18, 6)
	if active:
		hover.border_width_left = 4
	var pressed: StyleBoxFlat = _make_style(COLOR_PANEL_LIGHT, 6, COLOR_ACCENT, 0, 14, 6)
	pressed.border_width_left = 4

	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("hover_pressed", pressed)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_font_size_override("font_size", 15)
	var text_color: Color = COLOR_TEXT if active else COLOR_TEXT_DIM
	button.add_theme_color_override("font_color", text_color)
	button.add_theme_color_override("font_hover_color", COLOR_TEXT)
	button.add_theme_color_override("font_pressed_color", COLOR_TEXT)
	button.add_theme_color_override("font_hover_pressed_color", COLOR_TEXT)
	button.add_theme_color_override("font_focus_color", text_color)


# ==============================================================================
# ARAYÜZ YARDIMCILARI
# ==============================================================================
func _make_style(bg_color: Color, radius: int, border_color: Color, border_width: int, pad_h: int, pad_v: int) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = bg_color
	style.set_corner_radius_all(radius)
	style.border_color = border_color
	style.set_border_width_all(border_width)
	style.content_margin_left = float(pad_h)
	style.content_margin_right = float(pad_h)
	style.content_margin_top = float(pad_v)
	style.content_margin_bottom = float(pad_v)
	style.anti_aliasing = true
	return style


func _make_label(text: String, font_size: int, color: Color, bold: bool = false) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	if bold:
		# Harici font dosyası gerektirmeden kalın görünüm için ince kontur.
		label.add_theme_constant_override("outline_size", 1)
		label.add_theme_color_override("font_outline_color", color)
	return label


func _make_chip(label: Label, border_color: Color) -> PanelContainer:
	var chip: PanelContainer = PanelContainer.new()
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.add_theme_stylebox_override("panel", _make_style(COLOR_PANEL_LIGHT, 6, border_color, 1, 12, 6))
	chip.add_child(label)
	return chip


func _make_currency_chip(caption: String, value_label: Label, accent: Color) -> PanelContainer:
	var chip: PanelContainer = PanelContainer.new()
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var style: StyleBoxFlat = _make_style(COLOR_PANEL_LIGHT, 6, accent, 0, 12, 6)
	style.border_width_bottom = 2
	chip.add_theme_stylebox_override("panel", style)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var caption_label: Label = _make_label(caption, 11, COLOR_TEXT_DIM, true)
	caption_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(caption_label)
	value_label.custom_minimum_size = Vector2(56, 0)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value_label)
	chip.add_child(row)
	return chip


func _make_action_button(text: String, callback: Callable) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.custom_minimum_size = Vector2(0, 46)
	button.add_theme_stylebox_override("normal", _make_style(COLOR_ACCENT, 8, COLOR_TRANSPARENT, 0, 20, 8))
	button.add_theme_stylebox_override("hover", _make_style(COLOR_ACCENT.lightened(0.15), 8, Color.WHITE, 1, 20, 8))
	button.add_theme_stylebox_override("pressed", _make_style(COLOR_ACCENT.darkened(0.2), 8, Color.WHITE, 1, 20, 8))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_font_size_override("font_size", 15)
	button.add_theme_color_override("font_color", Color.WHITE)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)
	button.pressed.connect(callback)
	return button


func _make_screen_header(title: String, subtitle: String) -> Control:
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 2)
	var title_row: HBoxContainer = HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 10)
	var marker: ColorRect = ColorRect.new()
	marker.color = COLOR_ACCENT
	marker.custom_minimum_size = Vector2(5, 26)
	title_row.add_child(marker)
	var title_label: Label = _make_label(title, 24, COLOR_TEXT, true)
	title_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_row.add_child(title_label)
	vbox.add_child(title_row)
	if not subtitle.is_empty():
		var subtitle_label: Label = _make_label(subtitle, 13, COLOR_TEXT_DIM)
		subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vbox.add_child(subtitle_label)
	return vbox


func _make_section_title(text: String) -> Control:
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	vbox.add_child(_make_label(text, 13, COLOR_TEXT_DIM, true))
	var line: ColorRect = ColorRect.new()
	line.color = COLOR_BORDER
	line.custom_minimum_size = Vector2(0, 1)
	vbox.add_child(line)
	return vbox


## İçinde VBoxContainer (child 0) bulunan alt panel döndürür.
func _make_sub_panel() -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _make_style(COLOR_PANEL_LIGHT, 8, COLOR_BORDER, 1, 16, 14))
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	panel.add_child(vbox)
	return panel


func _make_key_value_row(key_text: String, value_text: String) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var key_label: Label = _make_label(key_text, 13, COLOR_TEXT_DIM)
	key_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(key_label)
	var value_label: Label = _make_label(value_text, 13, COLOR_TEXT, true)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value_label)
	return row


func _make_stat_tile(caption: String, value_text: String, value_color: Color) -> Control:
	var tile: PanelContainer = PanelContainer.new()
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.add_theme_stylebox_override("panel", _make_style(COLOR_PANEL_LIGHT, 8, COLOR_BORDER, 1, 12, 10))
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 2)
	var caption_label: Label = _make_label(caption.to_upper(), 10, COLOR_TEXT_DIM, true)
	caption_label.clip_text = true
	vbox.add_child(caption_label)
	vbox.add_child(_make_label(value_text, 18, value_color, true))
	tile.add_child(vbox)
	return tile


func _make_progress_bar(value: float, max_value: float, fill_color: Color, height: int) -> ProgressBar:
	var bar: ProgressBar = ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = maxf(max_value, 1.0)
	bar.value = clampf(value, 0.0, bar.max_value)
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, height)
	var background: StyleBoxFlat = _make_style(COLOR_BG, 3, COLOR_TRANSPARENT, 0, 0, 0)
	var fill: StyleBoxFlat = _make_style(fill_color, 3, COLOR_TRANSPARENT, 0, 0, 0)
	bar.add_theme_stylebox_override("background", background)
	bar.add_theme_stylebox_override("fill", fill)
	return bar


## Türkçe binlik ayraçlı sayı biçimi (1500 -> "1.500").
func _format_number(value: int) -> String:
	var digits: String = str(absi(value))
	var result: String = ""
	var count: int = 0
	for i: int in range(digits.length() - 1, -1, -1):
		result = digits[i] + result
		count += 1
		if count % 3 == 0 and i > 0:
			result = "." + result
	return ("-" if value < 0 else "") + result


## Aşama 15: kaydet ve oyundan çık.
func _quit_game() -> void:
	GameState.save_now()
	get_tree().quit()
