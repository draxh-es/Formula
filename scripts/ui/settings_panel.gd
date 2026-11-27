class_name SettingsPanel
extends Control
## F1 AutoRace PC — Ayarlar sekmesi.
##   • Profil: oyuncu adı, pilot takım renkleri
##   • Kontrol rehberi
##   • Geliştirici modu (F1DEV kodu → F12 Hile Paneli)
##   • Ses (Aşama 14): sessiz + 4 kaydırıcı + test
##   • Ekran & Grafik + Kayıt Yönetimi (Aşama 15)

const COLOR_DEV: Color = Color(1.0, 0.55, 0.15)
const COLOR_ACTIVE: Color = Color(0.25, 0.92, 0.5)

var _root: VBoxContainer
var _refresh_queued: bool = false
var _name_edit: LineEdit
var _livery_check: CheckButton
var _dev_box: VBoxContainer
var _dev_code_edit: LineEdit


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS
	_root = VBoxContainer.new()
	_root.add_theme_constant_override("separation", 14)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.minimum_size_changed.connect(update_minimum_size)
	add_child(_root)

	var top: HBoxContainer = HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	_root.add_child(top)
	top.add_child(_build_profile_card())
	top.add_child(_build_controls_card())
	_build_extra_sections()
	# Geliştirici kodu kutusu en altta (oyuncuya dönük ayarlar önce).
	_root.add_child(_build_dev_card())

	EventBus.dev_mode_changed.connect(func(_unlocked: bool) -> void: _queue_refresh())
	EventBus.drivers_updated.connect(_queue_refresh)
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
	if _livery_check.button_pressed != GameState.use_driver_livery:
		_livery_check.set_pressed_no_signal(GameState.use_driver_livery)
	_rebuild_dev_box()


## Ek kartlar: Aşama 14 ses; Aşama 15 ekran + kayıt yönetimi (_build_stage15_cards).
func _build_extra_sections() -> void:
	_root.add_child(_build_audio_card())
	_build_stage15_cards()


## Aşama 15: ekran / grafik + kayıt yönetimi kartları.
func _build_stage15_cards() -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.add_child(_build_display_card())
	row.add_child(_build_save_card())
	_root.add_child(row)


# ==============================================================================
# EKRAN & GRAFİK (Aşama 15)
# ==============================================================================
func _build_display_card() -> Control:
	var panel: PanelContainer = _make_card()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var vbox: VBoxContainer = panel.get_child(0) as VBoxContainer
	vbox.add_child(UiKit.make_label("EKRAN & GRAFİK", 15, UiKit.COLOR_TEXT, true))
	var settings: Dictionary = GameState.display_settings
	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 8)
	vbox.add_child(grid)

	var mode_items: Array[String] = []
	mode_items.assign(DisplayManager.WINDOW_MODE_NAMES)
	_add_option_row(grid, "Pencere Modu", mode_items, int(settings.get("window_mode", 0)), func(index: int) -> void: GameState.update_display_settings({"window_mode": index}))
	var resolutions: Array[String] = []
	resolutions.assign(DisplayManager.RESOLUTIONS)
	_add_option_row(grid, "Çözünürlük", resolutions, maxi(resolutions.find(String(settings.get("resolution", "1280x720"))), 0),
		func(index: int) -> void: GameState.update_display_settings({"resolution": DisplayManager.RESOLUTIONS[index]}))
	var fps_items: Array[String] = []
	for fps: int in DisplayManager.FPS_OPTIONS:
		fps_items.append(DisplayManager.get_fps_label(fps))
	_add_option_row(grid, "FPS Sınırı", fps_items, maxi(DisplayManager.FPS_OPTIONS.find(int(settings.get("max_fps", 120))), 0),
		func(index: int) -> void: GameState.update_display_settings({"max_fps": DisplayManager.FPS_OPTIONS[index]}))
	var quality_items: Array[String] = []
	quality_items.assign(DisplayManager.QUALITY_NAMES)
	_add_option_row(grid, "Grafik Kalitesi", quality_items, int(settings.get("quality", 1)), func(index: int) -> void: GameState.update_display_settings({"quality": index}))
	var fx_items: Array[String] = []
	fx_items.assign(SpeedFX.STYLE_NAMES)
	_add_option_row(grid, "Hız Efekti Görünümü", fx_items, int(settings.get("speed_fx_style", 0)), func(index: int) -> void: GameState.update_display_settings({"speed_fx_style": index}))
	var spin_items: Array[String] = []
	spin_items.assign(CarOversteer.MODE_NAMES)
	_add_option_row(grid, "Savrulma", spin_items, int(settings.get("spin_mode", 1)), func(index: int) -> void: GameState.update_display_settings({"spin_mode": index}))

	var toggles: HBoxContainer = HBoxContainer.new()
	toggles.add_theme_constant_override("separation", 16)
	toggles.add_child(_make_toggle("Dikey Senkron (VSync)", bool(settings.get("vsync", true)), func(pressed: bool) -> void: GameState.update_display_settings({"vsync": pressed})))
	toggles.add_child(_make_toggle("FPS Göster", bool(settings.get("show_fps", false)), func(pressed: bool) -> void: GameState.update_display_settings({"show_fps": pressed})))
	toggles.add_child(_make_toggle("Arka Ayna", bool(settings.get("rear_mirror", true)), func(pressed: bool) -> void: GameState.update_display_settings({"rear_mirror": pressed})))
	toggles.add_child(_make_toggle("Hız & Ses Efektleri", bool(settings.get("effects", true)), func(pressed: bool) -> void: GameState.update_display_settings({"effects": pressed})))
	vbox.add_child(toggles)
	vbox.add_child(UiKit.make_label("Düşük: MSAA kapalı, %75 3B çözünürlük • Orta: MSAA 2x • Yüksek: MSAA 4x + FXAA, keskin gölgeler", 11, UiKit.COLOR_TEXT_DIM))
	var fx_note: Label = UiKit.make_label("Hız & Ses Efektleri: FOV artışı, kenar çizgi/bulanıklık, kerb/çim kamera titreşimi, pist kenarı direk/tabelaları, rüzgar/yüzey/fren ve rakip motor sesleri. Düşük donanımda kapatın (sonraki yarıştan geçerli).", 11, UiKit.COLOR_TEXT_DIM)
	fx_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fx_note.custom_minimum_size.x = 360.0
	vbox.add_child(fx_note)
	var spin_note: Label = UiKit.make_label("Savrulma: limitte sert direksiyon, çim / kerb ve temas aracı savurabilir; otomatik karşı direksiyon toparlar, büyük hatada tam spin. Otomatik yarış çizgisi (yarışta L) daha temkinli gider ve neredeyse hiç savrulmaz. Sonraki yarıştan geçerli.", 11, UiKit.COLOR_TEXT_DIM)
	spin_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	spin_note.custom_minimum_size.x = 360.0
	vbox.add_child(spin_note)
	return panel


func _add_option_row(grid: GridContainer, caption: String, items: Array[String], selected: int, on_selected: Callable) -> void:
	var label: Label = UiKit.make_label(caption, 13, UiKit.COLOR_TEXT)
	label.custom_minimum_size.x = 130.0
	grid.add_child(label)
	var option: OptionButton = OptionButton.new()
	option.focus_mode = Control.FOCUS_NONE
	option.custom_minimum_size = Vector2(220.0, 30.0)
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for item: String in items:
		option.add_item(item)
	option.select(clampi(selected, 0, items.size() - 1))
	option.item_selected.connect(func(index: int) -> void:
		AudioManager.play_ui_click()
		on_selected.call(index))
	grid.add_child(option)


func _make_toggle(caption: String, pressed: bool, on_toggled: Callable) -> CheckButton:
	var toggle: CheckButton = CheckButton.new()
	toggle.text = caption
	toggle.focus_mode = Control.FOCUS_NONE
	toggle.button_pressed = pressed
	toggle.toggled.connect(func(value: bool) -> void:
		AudioManager.play_ui_click()
		on_toggled.call(value))
	return toggle


# ==============================================================================
# KAYIT YÖNETİMİ (Aşama 15)
# ==============================================================================
var _save_status_label: Label
var _wipe_button: Button
var _wipe_armed_until: int = 0


func _build_save_card() -> Control:
	var panel: PanelContainer = _make_card()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var vbox: VBoxContainer = panel.get_child(0) as VBoxContainer
	vbox.add_child(UiKit.make_label("KAYIT YÖNETİMİ", 15, UiKit.COLOR_TEXT, true))
	var path_label: Label = UiKit.make_label("Oto-kayıt aktif • %s" % SaveManager.get_global_save_path(), 11, UiKit.COLOR_TEXT_DIM)
	path_label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	path_label.custom_minimum_size.x = 200.0
	vbox.add_child(path_label)
	_save_status_label = UiKit.make_label(_save_status_text(), 12, COLOR_ACTIVE, true)
	vbox.add_child(_save_status_label)
	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	vbox.add_child(grid)
	for entry: Array in [
		["Şimdi Kaydet", _on_save_now],
		["Kayıt Klasörünü Aç", func() -> void: OS.shell_open(SaveManager.get_global_save_folder())],
		["Yedeği Panoya Kopyala", _on_copy_backup],
		["Panodan Yedek Yükle", _on_paste_backup],
	]:
		var button: Button = UiKit.make_button(String(entry[0]), entry[1], false, 12, 32.0)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(button)
	_wipe_button = UiKit.make_button("Tüm Kaydı Sıfırla", _on_wipe_pressed, false, 12, 34.0)
	_wipe_button.add_theme_color_override("font_color", Color(1.0, 0.55, 0.5))
	vbox.add_child(_wipe_button)
	return panel


func _save_status_text() -> String:
	if GameState.last_saved_time_text.is_empty():
		return "Henüz kaydedilmedi"
	return "Son kayıt: %s" % GameState.last_saved_time_text


func _on_save_now() -> void:
	var ok: bool = GameState.save_now()
	_save_status_label.text = _save_status_text() if ok else "Kayıt yazılamadı!"
	EventBus.notification_pushed.emit("Oyun kaydedildi." if ok else "Kayıt yazılamadı!", COLOR_ACTIVE if ok else UiKit.COLOR_BRAKE)


func _on_copy_backup() -> void:
	DisplayServer.clipboard_set(GameState.export_save_json_string())
	EventBus.notification_pushed.emit("Kayıt yedeği panoya kopyalandı (JSON).", COLOR_ACTIVE)


func _on_paste_backup() -> void:
	var ok: bool = GameState.import_save_json_string(DisplayServer.clipboard_get())
	if not ok:
		EventBus.notification_pushed.emit("Panodaki metin geçerli bir F1 AutoRace yedeği değil.", UiKit.COLOR_BRAKE)
	_save_status_label.text = _save_status_text()


## İki adımlı onay: ilk tıklama 5 sn için kilidi açar, ikinci tıklama siler.
func _on_wipe_pressed() -> void:
	var now: int = Time.get_ticks_msec()
	if now < _wipe_armed_until:
		_wipe_armed_until = 0
		_wipe_button.text = "Tüm Kaydı Sıfırla"
		GameState.wipe_save_and_reset()
		_save_status_label.text = _save_status_text()
		return
	_wipe_armed_until = now + 5000
	_wipe_button.text = "EMİN MİSİN? 5 sn içinde tekrar bas — GERİ ALINAMAZ"
	get_tree().create_timer(5.0).timeout.connect(func() -> void:
		if is_instance_valid(_wipe_button) and Time.get_ticks_msec() >= _wipe_armed_until:
			_wipe_button.text = "Tüm Kaydı Sıfırla")


# ==============================================================================
# SES (Aşama 14)
# ==============================================================================
func _build_audio_card() -> Control:
	var panel: PanelContainer = _make_card()
	var vbox: VBoxContainer = panel.get_child(0) as VBoxContainer
	var header: HBoxContainer = HBoxContainer.new()
	var title: Label = UiKit.make_label("SES", 15, UiKit.COLOR_TEXT, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var mute: CheckButton = CheckButton.new()
	mute.text = "Tüm Sesi Kapat"
	mute.focus_mode = Control.FOCUS_NONE
	mute.button_pressed = bool(GameState.audio_settings.get("muted", false))
	mute.toggled.connect(func(pressed: bool) -> void: GameState.update_audio_settings({"muted": pressed}))
	header.add_child(mute)
	vbox.add_child(header)
	vbox.add_child(UiKit.make_label("Tüm sesler kodla üretilir (V6 turbo hibrit motor sentezi + efektler); harici ses dosyası yoktur.", 11, UiKit.COLOR_TEXT_DIM))
	var grid: GridContainer = GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 6)
	for entry: Array in [["master", "Ana Ses"], ["engine", "Motor Sesi"], ["sfx", "Efektler"], ["ui", "Arayüz"]]:
		var key: String = String(entry[0])
		var label: Label = UiKit.make_label(String(entry[1]), 13, UiKit.COLOR_TEXT)
		label.custom_minimum_size.x = 120.0
		grid.add_child(label)
		var slider: HSlider = HSlider.new()
		slider.min_value = 0.0
		slider.max_value = 100.0
		slider.step = 1.0
		slider.focus_mode = Control.FOCUS_NONE
		slider.custom_minimum_size = Vector2(320.0, 24.0)
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.value = float(GameState.audio_settings.get(key, 0.8)) * 100.0
		var value_label: Label = UiKit.make_label("%%%d" % roundi(slider.value), 13, UiKit.COLOR_PLAYER, true)
		value_label.custom_minimum_size.x = 50.0
		slider.value_changed.connect(func(value: float) -> void:
			value_label.text = "%%%d" % roundi(value)
			GameState.update_audio_settings({key: value / 100.0}))
		slider.drag_ended.connect(func(_changed: bool) -> void:
			if key == "ui":
				AudioManager.play_ui_click()
			elif key != "engine":
				AudioManager.play_lap_complete(false))
		grid.add_child(slider)
		grid.add_child(value_label)
	vbox.add_child(grid)
	var test_row: HBoxContainer = HBoxContainer.new()
	test_row.add_theme_constant_override("separation", 8)
	test_row.add_child(UiKit.make_button("Ses Testi (Efekt)", func() -> void: AudioManager.play_race_finish(true), false, 12, 30.0))
	test_row.add_child(UiKit.make_button("Motor Sesi Testi (5 sn)", _test_engine, false, 12, 30.0))
	vbox.add_child(test_row)
	# ses-efekt: çarpışma sesi stili (Gerçekçi / Tok / Hafif) + test düğmesi (hafif → sert → ağır).
	var crash_grid: GridContainer = GridContainer.new()
	crash_grid.columns = 3
	crash_grid.add_theme_constant_override("h_separation", 12)
	var crash_items: Array[String] = []
	crash_items.assign(SfxSynth.CRASH_STYLE_NAMES)
	_add_option_row(crash_grid, "Çarpışma Sesi", crash_items, int(GameState.audio_settings.get("crash_style", 0)), func(index: int) -> void:
		GameState.update_audio_settings({"crash_style": index})
		AudioManager.play_contact(1))
	crash_grid.add_child(UiKit.make_button("Çarpışma Testi", AudioManager.play_crash_test, false, 12, 30.0))
	vbox.add_child(crash_grid)
	return panel


## Motor testi: duruştan azami hıza 8 vites (3.5 sn) + 1.5 sn azami hızda (tavan + vites geçişleri duyulur).
func _test_engine() -> void:
	AudioManager.start_engine_audio()
	var tween: Tween = create_tween()
	tween.tween_method(func(speed: float) -> void:
		var gear_rpm: Vector2 = EngineSynth.compute_gear_rpm(speed, 330.0)
		AudioManager.update_engine_audio(speed, false, false, false, false, int(gear_rpm.x), gear_rpm.y), 5.0, 330.0, 3.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.tween_method(func(speed: float) -> void:
		AudioManager.update_engine_audio(speed, false, false, false, false, 8, 1.0), 330.0, 331.0, 1.5)
	tween.tween_callback(AudioManager.stop_engine_audio)




# ==============================================================================
# PROFİL
# ==============================================================================
func _build_profile_card() -> Control:
	var panel: PanelContainer = _make_card()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var vbox: VBoxContainer = panel.get_child(0) as VBoxContainer
	vbox.add_child(UiKit.make_label("PROFİL AYARLARI", 14, UiKit.COLOR_TEXT, true))
	vbox.add_child(UiKit.make_label("Oyuncu Adı", 12, UiKit.COLOR_TEXT_DIM, true))
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_name_edit = LineEdit.new()
	_name_edit.text = GameState.player_name
	_name_edit.max_length = 24
	_name_edit.placeholder_text = "Oyuncu adı"
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_edit.custom_minimum_size = Vector2(0.0, 36.0)
	_name_edit.text_submitted.connect(func(_text: String) -> void: _save_name())
	row.add_child(_name_edit)
	var save: Button = UiKit.make_button("Kaydet", _save_name, true, 13, 36.0)
	save.custom_minimum_size.x = 100.0
	row.add_child(save)
	vbox.add_child(row)

	_livery_check = CheckButton.new()
	_livery_check.text = "Pilotun Takım Renklerini Aracımda Kullan"
	_livery_check.focus_mode = Control.FOCUS_NONE
	_livery_check.add_theme_color_override("font_color", UiKit.COLOR_TEXT)
	_livery_check.add_theme_color_override("font_pressed_color", UiKit.COLOR_TEXT)
	_livery_check.add_theme_color_override("font_hover_color", Color.WHITE)
	_livery_check.button_pressed = GameState.use_driver_livery
	_livery_check.toggled.connect(func(pressed: bool) -> void: GameState.set_use_driver_livery(pressed))
	vbox.add_child(_livery_check)
	return panel


func _save_name() -> void:
	var cleaned: String = _name_edit.text.strip_edges()
	GameState.set_player_name(cleaned)
	_name_edit.text = GameState.player_name
	EventBus.notification_pushed.emit("Oyuncu adı kaydedildi: %s" % GameState.player_name, UiKit.COLOR_SUCCESS)


# ==============================================================================
# KONTROL REHBERİ
# ==============================================================================
func _build_controls_card() -> Control:
	var panel: PanelContainer = _make_card()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var vbox: VBoxContainer = panel.get_child(0) as VBoxContainer
	vbox.add_child(UiKit.make_label("KONTROL REHBERİ", 14, UiKit.COLOR_TEXT, true))
	var rows: Array = [
		["A / D  veya  ← / →", "Sola / sağa sür (gaz ve fren otomatik)"],
		["S  veya  ↓", "Yavaşla (yalnızca düzlükte)"],
		["L", "Otomatik yarış çizgisi aç / kapa"],
		["TAB", "Tam sıralama"],
		["1 / 2 / 3", "Hızlı yetenek kartı seçimi"],
		["R", "Kartları yenile (VIP)"],
		["P", "Gerçek GP: pit iste / iptal"],
		["ESC", "Duraklat / Menü"],
	]
	for entry: Variant in rows:
		var pair: Array = entry
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var key_chip: PanelContainer = PanelContainer.new()
		key_chip.custom_minimum_size = Vector2(150.0, 0.0)
		key_chip.add_theme_stylebox_override("panel", UiKit.make_style(Color(0.03, 0.035, 0.05), 5, UiKit.COLOR_BORDER, 1, 8, 2))
		key_chip.add_child(UiKit.make_label(String(pair[0]), 12, UiKit.COLOR_PLAYER, true))
		row.add_child(key_chip)
		var description: Label = UiKit.make_label(String(pair[1]), 12, UiKit.COLOR_TEXT)
		description.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(description)
		vbox.add_child(row)
	return panel


# ==============================================================================
# GELİŞTİRİCİ MODU
# ==============================================================================
func _build_dev_card() -> Control:
	var panel: PanelContainer = _make_card(COLOR_DEV.darkened(0.4))
	_dev_box = panel.get_child(0) as VBoxContainer
	return panel


func _rebuild_dev_box() -> void:
	for child: Node in _dev_box.get_children():
		_dev_box.remove_child(child)
		child.queue_free()
	_dev_box.add_child(UiKit.make_label("GELİŞTİRİCİ KODU", 14, COLOR_DEV, true))
	if not GameState.dev_mode_unlocked:
		_dev_box.add_child(UiKit.make_label("Geliştirici kodunu girerek test/hile panelini açabilirsin.", 12, UiKit.COLOR_TEXT_DIM))
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_dev_code_edit = LineEdit.new()
		_dev_code_edit.placeholder_text = "Geliştirici kodunu girin..."
		_dev_code_edit.secret = true
		_dev_code_edit.custom_minimum_size = Vector2(260.0, 36.0)
		_dev_code_edit.text_submitted.connect(func(_text: String) -> void: _verify_code())
		row.add_child(_dev_code_edit)
		var verify: Button = UiKit.make_button("Kodu Doğrula", _verify_code, true, 13, 36.0)
		verify.custom_minimum_size.x = 140.0
		row.add_child(verify)
		_dev_box.add_child(row)
	else:
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var badge: PanelContainer = PanelContainer.new()
		badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		badge.add_theme_stylebox_override("panel", UiKit.make_style(COLOR_ACTIVE, 5, UiKit.COLOR_TRANSPARENT, 0, 10, 4))
		badge.add_child(UiKit.make_label("GELİŞTİRİCİ MODU AKTİF", 12, Color(0.03, 0.08, 0.04), true))
		row.add_child(badge)
		var open: Button = UiKit.make_button("Geliştirici Hile Panelini Aç (F12)", func() -> void: EventBus.dev_console_toggle_requested.emit(), false, 13, 36.0)
		open.custom_minimum_size.x = 280.0
		row.add_child(open)
		_dev_box.add_child(row)
		var hint: Label = UiKit.make_label("Hızlı metin kodları (panel komut satırı): HELP • PARA <miktar> • ELMAS <miktar> • VIP <0-3> • VERSTAPPEN • TUM_PILOTLAR • MAX_PARCA • KUTU <adet> • KUPA <miktar> • SIFIRLA", 11, UiKit.COLOR_TEXT_DIM)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_dev_box.add_child(hint)


func _verify_code() -> void:
	if _dev_code_edit == null:
		return
	var ok: bool = GameState.unlock_dev_mode(_dev_code_edit.text)
	_dev_code_edit.text = ""
	if ok:
		_queue_refresh()


# ==============================================================================
# YARDIMCILAR
# ==============================================================================
func _make_card(border: Color = UiKit.COLOR_BORDER) -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.make_style(Color(0.08, 0.09, 0.12), 10, border, 1, 16, 14))
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	panel.add_child(vbox)
	return panel
