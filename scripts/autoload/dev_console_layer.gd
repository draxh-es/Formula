extends CanvasLayer
## F1 AutoRace PC — Geliştirici Hile Paneli (Autoload "DevConsole", Aşama 9).
##
## Her sahnede F12 (dev_console) veya EventBus.dev_console_toggle_requested ile açılır/kapanır.
##   • Geliştirici modu kapalıyken: küçük "Geliştirici Erişimi" penceresi (F1DEV kodu).
##   • Açıkken: Ekonomi & VIP / Garaj & Pilotlar / İlerleme & Komut Satırı bölümleri.
## Açıkken tam ekran engelleyici (MOUSE_FILTER_STOP) arkadaki arayüze tıklamayı önler; aktif yarışta
## açılırsa oyunu duraklatır ve kapanınca yalnızca kendi duraklattıysa devam ettirir.

const COLOR_DEV: Color = Color(1.0, 0.55, 0.15)
const COLOR_TERMINAL_BG: Color = Color(0.03, 0.035, 0.045, 0.98)
const COLOR_TERMINAL_TEXT: Color = Color(0.45, 1.0, 0.6)
const LOG_LINES: int = 5

var _root: Control
var _access_panel: PanelContainer
var _access_edit: LineEdit
var _cheat_panel: PanelContainer
var _sections_row: HBoxContainer
var _extra_sections: VBoxContainer
var _extra_flag_row: GridContainer
var _command_edit: LineEdit
var _log_label: Label
var _log: Array[String] = []
var _paused_by_console: bool = false
var _reset_armed_until: int = 0


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	_root.visible = false
	EventBus.dev_console_toggle_requested.connect(toggle)
	EventBus.dev_mode_changed.connect(func(_unlocked: bool) -> void:
		if _root.visible:
			_show_correct_panel())


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("dev_console"):
		get_viewport().set_input_as_handled()
		toggle()
	elif _root.visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


# ==============================================================================
# AÇ / KAPAT
# ==============================================================================
func toggle() -> void:
	if _root.visible:
		close()
	else:
		open()


func open() -> void:
	_root.visible = true
	_show_correct_panel()
	if not get_tree().paused and get_tree().current_scene is RaceManager:
		get_tree().paused = true
		_paused_by_console = true


func close() -> void:
	_root.visible = false
	if _paused_by_console:
		_paused_by_console = false
		get_tree().paused = false


func is_open() -> bool:
	return _root.visible


func _show_correct_panel() -> void:
	_access_panel.visible = not GameState.dev_mode_unlocked
	_cheat_panel.visible = GameState.dev_mode_unlocked
	if _access_panel.visible:
		_access_edit.text = ""
		_access_edit.grab_focus.call_deferred()


# ==============================================================================
# İNŞA
# ==============================================================================
func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	var dim: ColorRect = ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(dim)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)

	_access_panel = _build_access_panel()
	center.add_child(_access_panel)
	_cheat_panel = _build_cheat_panel()
	center.add_child(_cheat_panel)


func _build_access_panel() -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(420.0, 0.0)
	panel.add_theme_stylebox_override("panel", UiKit.make_style(COLOR_TERMINAL_BG, 10, COLOR_DEV, 2, 20, 16))
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)
	vbox.add_child(UiKit.make_label("GELİŞTİRİCİ ERİŞİMİ", 18, COLOR_DEV, true))
	vbox.add_child(UiKit.make_label("Hile panelini açmak için geliştirici kodunu gir.", 12, UiKit.COLOR_TEXT_DIM))
	_access_edit = LineEdit.new()
	_access_edit.placeholder_text = "Geliştirici kodu..."
	_access_edit.secret = true
	_access_edit.custom_minimum_size = Vector2(0.0, 36.0)
	_access_edit.text_submitted.connect(func(_text: String) -> void: _try_access())
	vbox.add_child(_access_edit)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var open_button: Button = UiKit.make_button("Aç", _try_access, true, 14, 36.0)
	open_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(open_button)
	var close_button: Button = UiKit.make_button("Kapat", close, false, 14, 36.0)
	close_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(close_button)
	vbox.add_child(row)
	return panel


func _try_access() -> void:
	if GameState.unlock_dev_mode(_access_edit.text):
		_show_correct_panel()
	else:
		_access_edit.text = ""


func _build_cheat_panel() -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(1080.0, 0.0)
	var style: StyleBoxFlat = UiKit.make_style(COLOR_TERMINAL_BG, 10, COLOR_DEV, 2, 18, 14)
	style.shadow_color = Color(1.0, 0.55, 0.15, 0.25)
	style.shadow_size = 14
	panel.add_theme_stylebox_override("panel", style)
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	var header: HBoxContainer = HBoxContainer.new()
	var title: Label = UiKit.make_label("> GELİŞTİRİCİ HİLE PANELİ", 20, COLOR_TERMINAL_TEXT, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var close_button: Button = UiKit.make_button("Kapat [F12]", close, true, 13, 32.0)
	close_button.custom_minimum_size.x = 140.0
	header.add_child(close_button)
	vbox.add_child(header)

	_sections_row = HBoxContainer.new()
	_sections_row.add_theme_constant_override("separation", 10)
	vbox.add_child(_sections_row)

	# 1) Ekonomi & VIP
	var economy: VBoxContainer = _add_section("1. EKONOMİ & VIP")
	var money: GridContainer = _add_grid(economy, 2)
	_add_button(money, "+5.000 Para", func() -> void: _run("PARA 5000"))
	_add_button(money, "+50.000 Para", func() -> void: _run("PARA 50000"))
	_add_button(money, "+100 Elmas", func() -> void: _run("ELMAS 100"))
	_add_button(money, "+1.000 Elmas", func() -> void: _run("ELMAS 1000"))
	var vip: GridContainer = _add_grid(economy, 4)
	for level: int in range(GameConstants.MAX_VIP_LEVEL + 1):
		_add_button(vip, "VIP %d" % level, _run.bind("VIP %d" % level))
	var misc: GridContainer = _add_grid(economy, 1)
	_add_button(misc, "Günlük VIP Ödülünü Sıfırla", func() -> void:
		GameState.vip_last_claim_date = ""
		EventBus.state_changed.emit()
		_log_line("Günlük VIP ödülü sıfırlandı."))
	_add_button(misc, "Tüm Kutulardan +5 Ekle", func() -> void: _run("KUTU 5"))

	# 2) Garaj & Pilotlar
	var garage: VBoxContainer = _add_section("2. GARAJ & PİLOTLAR")
	var garage_grid: GridContainer = _add_grid(garage, 1)
	_add_button(garage_grid, "Tüm 6 Parçayı Sv.13 Efsanevi Yap (Tak)", func() -> void: _run("MAX_PARCA"))
	_add_button(garage_grid, "+6 Rastgele Parça Ekle", func() -> void:
		GameState.debug_add_random_parts(6)
		_log_line("Envantere 6 rastgele parça eklendi."))
	_add_button(garage_grid, "Max Verstappen Aç & Seç", func() -> void: _run("VERSTAPPEN"))
	_add_button(garage_grid, "Tüm Pilotları Aç", func() -> void: _run("TUM_PILOTLAR"))

	# 3) İlerleme & Komut Satırı
	var progress: VBoxContainer = _add_section("3. İLERLEME")
	var progress_grid: GridContainer = _add_grid(progress, 1)
	_add_button(progress_grid, "+250 Kupa", func() -> void: _run("KUPA 250"))
	_add_button(progress_grid, "Kariyer +5 Aşama", func() -> void:
		GameState.dev_set_career_stage(GameState.highest_career_stage_cleared + 6)
		_log_line("Kariyer aşaması: %d" % GameState.career_stage))
	_add_button(progress_grid, "Profili Varsayılana Sıfırla (Onaylı)", _confirm_reset)
	_add_button(progress_grid, "Tüm Görevleri Tamamla", func() -> void: _run("GOREV_BITIR"))
	_add_button(progress_grid, "Görevleri Yenile", func() -> void: _run("GOREV_YENILE"))
	_add_button(progress_grid, "Tüm 30 Aşamayı Aç", func() -> void: _run("ASAMA 30"))

	# Sonraki aşamaların ek bölümleri (GP / bayrak testleri) buraya eklenir.
	_extra_sections = VBoxContainer.new()
	_extra_sections.add_theme_constant_override("separation", 8)
	vbox.add_child(_extra_sections)
	_build_extra_sections()

	# Komut satırı + log
	var command_row: HBoxContainer = HBoxContainer.new()
	command_row.add_theme_constant_override("separation", 8)
	var prompt: Label = UiKit.make_label(">", 16, COLOR_TERMINAL_TEXT, true)
	command_row.add_child(prompt)
	_command_edit = LineEdit.new()
	_command_edit.placeholder_text = "Hile kodu yaz (HELP / YARDIM) ve Enter'a bas..."
	_command_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_command_edit.custom_minimum_size = Vector2(0.0, 34.0)
	_command_edit.add_theme_color_override("font_color", COLOR_TERMINAL_TEXT)
	_command_edit.text_submitted.connect(func(_text: String) -> void: _submit_command())
	command_row.add_child(_command_edit)
	var run_button: Button = UiKit.make_button("Çalıştır", _submit_command, true, 13, 34.0)
	run_button.custom_minimum_size.x = 120.0
	command_row.add_child(run_button)
	vbox.add_child(command_row)

	var log_panel: PanelContainer = PanelContainer.new()
	log_panel.add_theme_stylebox_override("panel", UiKit.make_style(Color(0.0, 0.0, 0.0, 0.6), 6, Color(0.2, 0.5, 0.3), 1, 10, 6))
	_log_label = UiKit.make_label("", 12, COLOR_TERMINAL_TEXT)
	_log_label.custom_minimum_size = Vector2(0.0, 92.0)
	log_panel.add_child(_log_label)
	vbox.add_child(log_panel)
	_log_line("Hazır. Komut listesi için HELP yaz.")
	return panel




func _add_section(title: String) -> VBoxContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", UiKit.make_style(Color(0.06, 0.07, 0.09), 8, Color(0.2, 0.24, 0.3), 1, 10, 8))
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	panel.add_child(vbox)
	vbox.add_child(UiKit.make_label(title, 13, COLOR_DEV, true))
	_sections_row.add_child(panel)
	return vbox


func _add_grid(parent: Control, columns: int) -> GridContainer:
	var grid: GridContainer = GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	parent.add_child(grid)
	return grid


func _add_button(parent: Control, text: String, callback: Callable) -> Button:
	var button: Button = UiKit.make_button(text, callback, false, 12, 30.0)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(button)
	return button


# ==============================================================================
# KOMUTLAR
# ==============================================================================
func _submit_command() -> void:
	var text: String = _command_edit.text
	_command_edit.text = ""
	_log_line("> " + text.strip_edges())
	_run(text)
	_command_edit.grab_focus()


## Komut satırı ve butonların ortak yürütücüsü. Dönen: başarılı mı.
func _run(raw: String) -> bool:
	var text: String = raw.strip_edges()
	if text.is_empty():
		return false
	var parts: PackedStringArray = text.split(" ", false)
	var command: String = _normalize(parts[0])
	var arg: String = parts[1] if parts.size() > 1 else ""
	var handled: bool = _execute(command, arg)
	if not handled:
		_log_line("Bilinmeyen komut: %s  (HELP yaz)" % text)
	return handled


## Türkçe karakterleri sadeleştirip büyük harfe çevirir (sıfırla → SIFIRLA, görev → GOREV).
func _normalize(word: String) -> String:
	var result: String = word.to_upper()
	var map: Dictionary = {"İ": "I", "ı": "I", "Ş": "S", "ş": "S", "Ğ": "G", "ğ": "G", "Ü": "U", "ü": "U", "Ö": "O", "ö": "O", "Ç": "C", "ç": "C"}
	for key: String in map.keys():
		result = result.replace(key, String(map[key]))
	return result


func _execute(command: String, arg: String) -> bool:
	match command:
		"HELP", "YARDIM":
			_log_line(_get_help_text())
			return true
		"PARA":
			var amount: int = _parse_amount(arg, 5000)
			GameState.add_coins(amount)
			_log_line("+%s Para (bakiye %s)" % [UiKit.format_number(amount), UiKit.format_number(GameState.coins)])
			return true
		"ELMAS":
			var amount: int = _parse_amount(arg, 100)
			GameState.add_diamonds(amount)
			_log_line("+%s Elmas (bakiye %s)" % [UiKit.format_number(amount), UiKit.format_number(GameState.diamonds)])
			return true
		"VIP":
			var level: int = clampi(_parse_amount(arg, 0), 0, GameConstants.MAX_VIP_LEVEL)
			GameState.set_vip_level(level)
			_log_line("VIP seviyesi: %d (%s)" % [level, String(GameState.get_vip_bonuses().get("name", ""))])
			return true
		"VERSTAPPEN":
			GameState.unlock_or_upgrade_driver(DriverDatabase.BEST_DRIVER_ID, true)
			GameState.select_driver(DriverDatabase.BEST_DRIVER_ID)
			_log_line("Max Verstappen açıldı ve aktif edildi.")
			return true
		"TUM_PILOTLAR":
			GameState.dev_unlock_all_drivers()
			_log_line("Tüm pilotlar açıldı.")
			return true
		"MAX_PARCA":
			GameState.dev_grant_max_level_parts()
			_log_line("6 parça Sv.13 Efsanevi takıldı.")
			return true
		"KUTU":
			var amount: int = _parse_amount(arg, 5)
			GameState.dev_add_all_crates(amount)
			_log_line("Her kutudan +%d eklendi." % amount)
			return true
		"KUPA":
			var amount: int = _parse_amount(arg, 250)
			GameState.add_trophies(amount)
			_log_line("+%d Kupa (toplam %d)" % [amount, GameState.trophies])
			return true
		"ASAMA":
			var stage: int = clampi(_parse_amount(arg, 30), 1, CareerDatabase.TOTAL_STAGES)
			if stage >= CareerDatabase.TOTAL_STAGES:
				GameState.dev_unlock_all_career_stages()
			else:
				GameState.dev_set_career_stage(stage)
			_log_line("Kariyer Aşama %d açıldı." % stage)
			return true
		"GOREV_BITIR":
			GameState.dev_complete_all_missions()
			_log_line("Tüm görevler tamamlandı (ödüller Görevler sekmesinde).")
			return true
		"GOREV_YENILE":
			GameState.dev_reset_all_missions()
			_log_line("Görevler yenilendi.")
			return true
		"SIFIRLA":
			GameState.reset_profile_defaults()
			_log_line("Profil sıfırlandı (geliştirici modu korundu).")
			return true
	return _execute_extra(command, arg)


## Aşama 12–13: aktif GP / yarış test bölümü (yalnızca bir yarış açıkken etkili).
func _build_extra_sections() -> void:
	var panel: PanelContainer = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.make_style(Color(0.06, 0.07, 0.09), 8, Color(0.2, 0.24, 0.3), 1, 10, 8))
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	box.add_child(UiKit.make_label("4. AKTİF GP / YARIŞ TESTİ (yarış ekranında çalışır)", 13, COLOR_DEV, true))
	var row: GridContainer = _add_grid(box, 3)
	_add_button(row, "Lastiği %18 Yap", func() -> void: _run("LASTIK 18"))
	_add_button(row, "Hemen Pit Girişine Git", func() -> void: _run("PIT_TEST"))
	_add_button(row, "+5 Tur İlerle", func() -> void: _run("TUR_ATLA 5"))
	_extra_flag_row = _add_grid(box, 5)
	_build_flag_buttons(_extra_flag_row)
	_extra_sections.add_child(panel)


## Aşama 13: 5 bayrak test düğmesi.
func _build_flag_buttons(parent: GridContainer) -> void:
	_add_button(parent, "Sarı Bayrak", func() -> void: _run("SARI"))
	_add_button(parent, "VSC", func() -> void: _run("VSC"))
	_add_button(parent, "Güvenlik Aracı", func() -> void: _run("SC"))
	_add_button(parent, "Kırmızı Bayrak", func() -> void: _run("KIRMIZI"))
	_add_button(parent, "Yeşil (Temizle)", func() -> void: _run("YESIL"))


func _is_race_active() -> bool:
	var scene: Node = get_tree().current_scene
	return scene != null and scene is RaceManager


func _send_race_command(command: String, payload: Dictionary, log_text: String) -> bool:
	if not _is_race_active():
		_log_line("Bu komut yalnızca aktif bir yarışta çalışır.")
		return true
	EventBus.dev_race_command_issued.emit(command, payload)
	_log_line(log_text)
	return true


## Sonraki aşamaların komutları için kanca.
func _execute_extra(command: String, arg: String) -> bool:
	match command:
		"LASTIK":
			var value: int = clampi(_parse_amount(arg, 18), 1, 100)
			return _send_race_command("set_tire_health", {"value": float(value)}, "Oyuncu lastiği %%%d yapıldı (yalnızca GP)." % value)
		"PIT_TEST":
			return _send_race_command("force_pit_now", {}, "Araç pit girişinin ~65 m önüne taşındı, pit istendi (yalnızca GP).")
		"TUR_ATLA":
			var laps: int = clampi(_parse_amount(arg, 5), 1, 60)
			return _send_race_command("advance_lap", {"laps": laps}, "Tüm araçlar +%d tur ilerletildi." % laps)
	return _execute_extra_flags(command, arg)


## Aşama 13 bayrak komutları.
func _execute_extra_flags(command: String, _arg: String) -> bool:
	match command:
		"SARI":
			return _send_race_command("trigger_yellow", {}, "Sarı bayrak tetiklendi (yalnızca GP).")
		"VSC":
			return _send_race_command("trigger_vsc", {}, "Sanal Güvenlik Aracı tetiklendi (yalnızca GP).")
		"SC":
			return _send_race_command("trigger_safety_car", {}, "Güvenlik Aracı tetiklendi (yalnızca GP).")
		"KIRMIZI":
			return _send_race_command("trigger_red_flag", {}, "Kırmızı bayrak tetiklendi — konsolu kapat (yalnızca GP).")
		"YESIL":
			return _send_race_command("clear_flag", {}, "Bayrak temizlendi (Yeşil).")
	return false


func _get_help_text() -> String:
	return "Komutlar: PARA <n> • ELMAS <n> • VIP <0-3> • VERSTAPPEN • TUM_PILOTLAR • MAX_PARCA • KUTU <n> • KUPA <n> • GOREV_BITIR • GOREV_YENILE • ASAMA <1-30> • SIFIRLA • LASTIK <1-100> • PIT_TEST • TUR_ATLA <n> • SARI • VSC • SC • KIRMIZI • YESIL"


func _parse_amount(arg: String, fallback: int) -> int:
	var cleaned: String = arg.replace(".", "").replace(",", "")
	return cleaned.to_int() if cleaned.is_valid_int() else fallback




## İki adımlı onay: ilk tıklama kilidi açar (5 sn), ikinci tıklama sıfırlar.
func _confirm_reset() -> void:
	var now: int = Time.get_ticks_msec()
	if now < _reset_armed_until:
		_reset_armed_until = 0
		_run("SIFIRLA")
	else:
		_reset_armed_until = now + 5000
		_log_line("Emin misin? Sıfırlamak için 5 sn içinde tekrar tıkla.")


func _log_line(text: String) -> void:
	_log.append(text)
	while _log.size() > LOG_LINES:
		_log.remove_at(0)
	if _log_label != null:
		_log_label.text = "\n".join(_log)
