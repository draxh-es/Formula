class_name OnlineLobbyPanel
extends Control
## F1 AutoRace PC — Online lobi (Yarış sekmesi → Online Yarış).
##
## Bağlı değilken: Lobi Kur (port) / Katıl (IP + port). Bağlıyken: oyuncu listesi, host için pist + tur
## seçimi ve YARIŞI BAŞLAT (en az 2 oyuncu, herkes lobide), istemci için ayarların özeti.
## Boş grid yerleri lig AI'si ile 8'e tamamlanır. Kapat: buton / ESC / kolda B (bağlantı açık kalır).
## Steam sürümünde IP alanlarının yerini Steam lobi listesi / arkadaş daveti alacak.

const MIN_PLAYERS_TO_START: int = 2

var _body: VBoxContainer
var _status_label: Label
var _name_edit: LineEdit
var _ip_edit: LineEdit
var _port_edit: LineEdit
var _track_option: OptionButton
var _laps_option: OptionButton
var _track_ids: Array[String] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var background: ColorRect = ColorRect.new()
	background.color = Color(0.01, 0.015, 0.03, 0.82)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel: PanelContainer = UiKit.make_panel(UiKit.COLOR_PANEL, 10, 22, 18)
	panel.custom_minimum_size = Vector2(760.0, 0.0)
	center.add_child(panel)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)

	var header: HBoxContainer = HBoxContainer.new()
	box.add_child(header)
	var titles: VBoxContainer = VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_child(UiKit.make_label("ONLINE YARIŞ", 26, UiKit.COLOR_TEXT, true))
	var detail: Label = UiKit.make_label("2–8 oyuncu; boş yerleri rakip pilotlar doldurur. Herkes kendi aracını ve parçalarını kullanır, kartlar sürerken seçilir. Online yarış para ödülü verir, kupa / kariyer ilerlemesi vermez.", 13, UiKit.COLOR_TEXT_DIM)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	titles.add_child(detail)
	header.add_child(titles)
	var close: Button = UiKit.make_button("Kapat", _close, false, 14, 38.0)
	close.custom_minimum_size.x = 120.0
	close.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	header.add_child(close)

	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 10)
	box.add_child(_body)
	_status_label = UiKit.make_label("", 13, UiKit.COLOR_PLAYER, true)
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_status_label)

	NetSession.lobby_changed.connect(_rebuild)
	NetSession.status_changed.connect(_on_status)
	NetSession.session_ended.connect(_on_session_ended)
	_rebuild()
	UiFx.enter(panel)


func _exit_tree() -> void:
	if NetSession.lobby_changed.is_connected(_rebuild):
		NetSession.lobby_changed.disconnect(_rebuild)
		NetSession.status_changed.disconnect(_on_status)
		NetSession.session_ended.disconnect(_on_session_ended)


func _on_status(text: String) -> void:
	_status_label.add_theme_color_override("font_color", UiKit.COLOR_PLAYER)
	_status_label.text = text


func _on_session_ended(reason: String) -> void:
	_status_label.add_theme_color_override("font_color", UiKit.COLOR_BRAKE)
	_status_label.text = reason if not reason.is_empty() else "Lobiden ayrıldın."


func _clear_body() -> void:
	for child: Node in _body.get_children():
		_body.remove_child(child)
		child.queue_free()


func _rebuild() -> void:
	_clear_body()
	if NetSession.is_online and (NetSession.is_host() or not NetSession.players.is_empty()):
		_build_lobby()
	elif NetSession.is_online:
		_body.add_child(UiKit.make_label("Bağlanılıyor…", 16, UiKit.COLOR_TEXT, true))
		_body.add_child(UiKit.make_button("Vazgeç", func() -> void: NetSession.leave(), false, 14, 40.0))
	else:
		_build_connect()


# ==============================================================================
# BAĞLANMA
# ==============================================================================
func _build_connect() -> void:
	var name_row: HBoxContainer = HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 10)
	_body.add_child(name_row)
	name_row.add_child(_caption("Adın"))
	_name_edit = LineEdit.new()
	_name_edit.text = GameState.player_name
	_name_edit.max_length = 20
	_name_edit.custom_minimum_size = Vector2(260.0, 38.0)
	name_row.add_child(_name_edit)

	var host_card: PanelContainer = UiKit.make_panel(UiKit.COLOR_PANEL_LIGHT, 8, 16, 12)
	_body.add_child(host_card)
	var host_row: HBoxContainer = HBoxContainer.new()
	host_row.add_theme_constant_override("separation", 10)
	host_card.add_child(host_row)
	var host_text: VBoxContainer = VBoxContainer.new()
	host_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host_text.add_child(UiKit.make_label("LOBİ KUR", 16, UiKit.COLOR_TEXT, true))
	var host_hint: Label = UiKit.make_label("Yarışı sen yönetirsin (start, rakip pilotlar). Arkadaşların IP adresinle bağlanır; internet üzerinden oynamak için yönlendiricinde bu portu (UDP) açman gerekir.", 12, UiKit.COLOR_TEXT_DIM)
	host_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	host_text.add_child(host_hint)
	host_row.add_child(host_text)
	_port_edit = LineEdit.new()
	_port_edit.text = str(NetSession.DEFAULT_PORT)
	_port_edit.custom_minimum_size = Vector2(90.0, 38.0)
	_port_edit.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	host_row.add_child(_port_edit)
	var host_button: Button = UiKit.make_button("LOBİ KUR", _on_host_pressed, true, 15, 42.0)
	host_button.custom_minimum_size.x = 150.0
	host_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	host_button.set_meta("pad_default", true)
	host_row.add_child(host_button)

	var join_card: PanelContainer = UiKit.make_panel(UiKit.COLOR_PANEL_LIGHT, 8, 16, 12)
	_body.add_child(join_card)
	var join_row: HBoxContainer = HBoxContainer.new()
	join_row.add_theme_constant_override("separation", 10)
	join_card.add_child(join_row)
	var join_text: VBoxContainer = VBoxContainer.new()
	join_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	join_text.add_child(UiKit.make_label("LOBİYE KATIL", 16, UiKit.COLOR_TEXT, true))
	join_text.add_child(UiKit.make_label("Lobi sahibinin IP adresi", 12, UiKit.COLOR_TEXT_DIM))
	join_row.add_child(join_text)
	_ip_edit = LineEdit.new()
	_ip_edit.text = "127.0.0.1"
	_ip_edit.placeholder_text = "ör. 192.168.1.20"
	_ip_edit.custom_minimum_size = Vector2(190.0, 38.0)
	_ip_edit.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	join_row.add_child(_ip_edit)
	var join_button: Button = UiKit.make_button("KATIL", _on_join_pressed, false, 15, 42.0)
	join_button.custom_minimum_size.x = 150.0
	join_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	join_row.add_child(join_button)


func _caption(text: String) -> Label:
	var label: Label = UiKit.make_label(text, 14, UiKit.COLOR_TEXT_DIM, true)
	label.custom_minimum_size.x = 60.0
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return label


func _apply_name() -> void:
	var name_text: String = _name_edit.text.strip_edges()
	if not name_text.is_empty() and name_text != GameState.player_name:
		GameState.player_name = name_text.substr(0, 20)
		GameState.save_now()


func _port_value() -> int:
	var port: int = int(_port_edit.text) if _port_edit != null and _port_edit.text.is_valid_int() else NetSession.DEFAULT_PORT
	return clampi(port, 1024, 65535)


func _on_host_pressed() -> void:
	_apply_name()
	if not NetSession.host(_port_value()):
		_on_session_ended(NetSession.last_error)


func _on_join_pressed() -> void:
	_apply_name()
	var address: String = _ip_edit.text.strip_edges()
	if address.is_empty():
		_on_session_ended("IP adresi gir.")
		return
	if not NetSession.join(address, _port_value()):
		_on_session_ended(NetSession.last_error)


# ==============================================================================
# LOBİ
# ==============================================================================
func _build_lobby() -> void:
	var is_host: bool = NetSession.is_host()
	if is_host:
		var ips: PackedStringArray = []
		for ip: String in IP.get_local_addresses():
			if ip.count(".") == 3 and not ip.begins_with("127.") and not ip.begins_with("169.254"):
				ips.append(ip)
		var ip_label: Label = UiKit.make_label("Arkadaşların şu adresle bağlanır:  %s" % ("  /  ".join(ips) if not ips.is_empty() else "127.0.0.1"), 13, UiKit.COLOR_TEXT_DIM)
		ip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_body.add_child(ip_label)

	var ids: Array[int] = NetSession.get_player_ids()
	_body.add_child(UiKit.make_label("OYUNCULAR  %d / %d" % [ids.size(), NetSession.MAX_PLAYERS], 15, UiKit.COLOR_TEXT, true))
	var list: VBoxContainer = VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	_body.add_child(list)
	for peer_id: int in ids:
		list.add_child(_make_player_row(peer_id, NetSession.players[peer_id]))
	var ai_count: int = maxi(NetSession.MAX_PLAYERS - ids.size(), 0)
	if ai_count > 0:
		list.add_child(UiKit.make_label("+ %d rakip pilot (AI) boş yerleri dolduracak" % ai_count, 12, UiKit.COLOR_TEXT_DIM))

	var settings: Dictionary = NetSession.lobby_settings
	if is_host:
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		_body.add_child(row)
		row.add_child(_caption("Pist"))
		_track_option = OptionButton.new()
		_track_option.custom_minimum_size = Vector2(300.0, 38.0)
		_track_ids = ["random"]
		_track_option.add_item("Rastgele pist")
		for track: Dictionary in TrackDatabase.get_all_tracks():
			_track_ids.append(String(track.get("id", "")))
			_track_option.add_item(String(track.get("name", "")))
		_track_option.select(maxi(_track_ids.find(String(settings.get("track_id", "random"))), 0))
		_track_option.item_selected.connect(func(_i: int) -> void: _push_settings())
		row.add_child(_track_option)
		row.add_child(_caption("Tur"))
		_laps_option = OptionButton.new()
		_laps_option.custom_minimum_size = Vector2(90.0, 38.0)
		for laps: int in NetSession.LAP_OPTIONS:
			_laps_option.add_item(str(laps))
		_laps_option.select(maxi(NetSession.LAP_OPTIONS.find(int(settings.get("total_laps", 5))), 0))
		_laps_option.item_selected.connect(func(_i: int) -> void: _push_settings())
		row.add_child(_laps_option)
	else:
		var track_id: String = String(settings.get("track_id", "random"))
		var track_name: String = "Rastgele pist" if track_id == "random" or not TrackDatabase.has_track(track_id) \
				else String(TrackDatabase.get_track_by_id(track_id).get("name", track_id))
		_body.add_child(UiKit.make_label("Pist: %s  •  %d tur  —  yarışı lobi sahibi başlatır" % [track_name, int(settings.get("total_laps", 5))], 14, UiKit.COLOR_TEXT, true))

	var actions: HBoxContainer = HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 10)
	_body.add_child(actions)
	actions.add_child(UiKit.make_button("Lobiden Ayrıl", func() -> void: NetSession.leave(), false, 14, 42.0))
	if is_host:
		var can_start: bool = ids.size() >= MIN_PLAYERS_TO_START and NetSession.all_in_lobby()
		var start: Button = UiKit.make_button("YARIŞI BAŞLAT  ▶", _on_start_pressed, true, 17, 50.0)
		start.custom_minimum_size.x = 240.0
		start.disabled = not can_start
		start.set_meta("pad_default", true)
		actions.add_child(start)
		if ids.size() < MIN_PLAYERS_TO_START:
			_on_status("En az %d oyuncu gerekli — arkadaşının katılmasını bekle." % MIN_PLAYERS_TO_START)
		elif not NetSession.all_in_lobby():
			_on_status("Bazı oyuncular hâlâ önceki yarışta.")
		else:
			_on_status("Herkes hazır.")


func _make_player_row(peer_id: int, info: Dictionary) -> Control:
	var panel: PanelContainer = UiKit.make_panel(UiKit.COLOR_PANEL_LIGHT, 6, 12, 6)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	panel.add_child(row)
	var strip: ColorRect = ColorRect.new()
	strip.color = info.get("primary_color", Color.WHITE)
	strip.custom_minimum_size = Vector2(6.0, 26.0)
	row.add_child(strip)
	var name_text: String = String(info.get("name", "Oyuncu"))
	if peer_id == NetSession.local_id():
		name_text += "  (sen)"
	var name_label: Label = UiKit.make_label(name_text, 15, UiKit.COLOR_TEXT, true)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_label)
	if peer_id == 1:
		row.add_child(UiKit.make_label("LOBİ SAHİBİ", 12, UiKit.COLOR_PLAYER, true))
	var in_race: bool = String(info.get("status", "lobby")) == "race"
	row.add_child(UiKit.make_label("YARIŞTA" if in_race else "HAZIR", 12, UiKit.COLOR_BLOCKED if in_race else UiKit.COLOR_SUCCESS, true))
	return panel


func _push_settings() -> void:
	if _track_option == null or _laps_option == null:
		return
	var track_id: String = _track_ids[clampi(_track_option.selected, 0, _track_ids.size() - 1)]
	var laps: int = NetSession.LAP_OPTIONS[clampi(_laps_option.selected, 0, NetSession.LAP_OPTIONS.size() - 1)]
	NetSession.set_lobby_settings(track_id, laps)


func _on_start_pressed() -> void:
	if not NetSession.start_race():
		_on_session_ended("Yarış başlatılamadı (herkes lobide olmalı).")


func _close() -> void:
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()
