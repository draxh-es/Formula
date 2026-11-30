extends Node
## F1 AutoRace PC — Online oturum (autoload NetSession).
##
## Model: LOBİ SAHİBİ SUNUCU (listen server). Lobiyi açan oyuncu (peer 1):
##   • lobi listesini, yarış ayarlarını, grid'i ve yarış tohumunu belirler,
##   • AI araçlarını simüle eder, startı (ışıklar) yönetir,
##   • istemcilerin araç durumlarını diğerlerine aktarır (SceneMultiplayer server_relay).
## Her oyuncu KENDİ aracını kendi bilgisayarında sürer (gecikmesiz his); diğer araçlar ağdan gelen
## durumlarla interpolasyonla çizilir (F1Car.net_proxy). Kart teklifleri tohumdan deterministik.
##
## TAŞIMA KATMANI: yalnızca _create_server_peer / _create_client_peer. Şimdilik ENet (IP + port, LAN /
## port yönlendirme). Steam: GodotSteam SteamMultiplayerPeer bu iki fonksiyonun yerine geçer; lobi
## bulma / davet Steam lobileriyle yapılır (bkz. CLAUDE.md "ONLINE").
##
## Tüm RPC'ler bu düğümde (/root/NetSession — her makinede aynı yol). Yarış içi olaylar race_handler'a
## (online yarıştaki RaceManager) iletilir.

signal lobby_changed()
signal status_changed(text: String)
signal session_ended(reason: String)

const PROTOCOL_VERSION: int = 1
const DEFAULT_PORT: int = 24680
const MAX_PLAYERS: int = 8
const RACE_SCENE_PATH: String = "res://scenes/race_scene.tscn"
const LAP_OPTIONS: Array[int] = [3, 5, 8]
## Tüm oyuncular yarış sahnesini yükleyemezse ışıklar bu süre sonra yine başlar.
const READY_TIMEOUT: float = 15.0

var is_online: bool = false
## peer_id -> {name, short_name, primary_color, secondary_color, helmet_color, accent_color, design, status}
## status: "lobby" | "race"
var players: Dictionary = {}
## Host belirler: {track_id ("random" olabilir), total_laps}
var lobby_settings: Dictionary = {"track_id": "random", "total_laps": 5}
## Online yarıştaki RaceManager (yoksa null).
var race_handler: Node = null
var last_error: String = ""

var _ready_peers: Dictionary = {}
var _ready_wait: float = -1.0
var _lights_sent: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func _process(delta: float) -> void:
	# Host: herkes yarış sahnesine hazır olunca (veya zaman aşımında) ışıkları başlat.
	if _ready_wait >= 0.0 and is_host():
		_ready_wait += delta
		if _all_ready() or _ready_wait >= READY_TIMEOUT:
			_ready_wait = -1.0
			_rpc_begin_lights.rpc(randf_range(0.2, 2.2))


# ==============================================================================
# TAŞIMA (Steam geçişinde yalnızca burası değişir)
# ==============================================================================
func _create_server_peer(port: int) -> MultiplayerPeer:
	var peer: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
	var err: Error = peer.create_server(port, MAX_PLAYERS - 1)
	if err != OK:
		last_error = "Lobi açılamadı (port %d kullanımda olabilir)." % port
		return null
	return peer


func _create_client_peer(address: String, port: int) -> MultiplayerPeer:
	var peer: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
	var err: Error = peer.create_client(address, port)
	if err != OK:
		last_error = "Bağlanılamadı: %s:%d" % [address, port]
		return null
	return peer


# ==============================================================================
# OTURUM
# ==============================================================================
func host(port: int = DEFAULT_PORT) -> bool:
	leave()
	var peer: MultiplayerPeer = _create_server_peer(port)
	if peer == null:
		return false
	multiplayer.multiplayer_peer = peer
	is_online = true
	players = {1: _local_info()}
	status_changed.emit("Lobi açıldı • port %d" % port)
	lobby_changed.emit()
	return true


func join(address: String, port: int = DEFAULT_PORT) -> bool:
	leave()
	var peer: MultiplayerPeer = _create_client_peer(address.strip_edges(), port)
	if peer == null:
		return false
	multiplayer.multiplayer_peer = peer
	is_online = true
	players = {}
	status_changed.emit("Bağlanılıyor: %s:%d…" % [address, port])
	return true


func leave(reason: String = "") -> void:
	var was_online: bool = is_online
	if multiplayer.multiplayer_peer != null and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	is_online = false
	players = {}
	_ready_peers = {}
	_ready_wait = -1.0
	race_handler = null
	if was_online:
		session_ended.emit(reason)
		lobby_changed.emit()


func is_host() -> bool:
	return is_online and multiplayer.is_server()


func local_id() -> int:
	return multiplayer.get_unique_id() if is_online else 0


## Bu peer'in online yarıştaki araç kimliği.
static func car_id_for_peer(peer_id: int) -> String:
	return "net_%d" % peer_id


func get_player_ids() -> Array[int]:
	var ids: Array[int] = []
	for key: Variant in players.keys():
		ids.append(int(key))
	ids.sort()
	return ids


func all_in_lobby() -> bool:
	for info: Dictionary in players.values():
		if String(info.get("status", "lobby")) != "lobby":
			return false
	return true


## Yerel oyuncunun lobide görünen kimliği + aracı (Tasarım Stüdyosu).
func _local_info() -> Dictionary:
	var name_text: String = GameState.player_name.strip_edges()
	if name_text.is_empty():
		name_text = "Oyuncu"
	return {
		"name": name_text,
		"short_name": name_text.substr(0, 3).to_upper(),
		"primary_color": CarDesignDatabase.get_color(GameState.car_design, "primary"),
		"secondary_color": CarDesignDatabase.get_color(GameState.car_design, "secondary"),
		"helmet_color": CarDesignDatabase.get_color(GameState.car_design, "helmet"),
		"accent_color": CarDesignDatabase.get_color(GameState.car_design, "accent"),
		"design": CarDesignDatabase.sanitize(GameState.car_design.get("design", {})),
		"status": "lobby",
	}


## Ağdan gelen oyuncu bilgisini güvenli hale getirir (tür / uzunluk kontrolü).
static func _sanitize_info(value: Variant) -> Dictionary:
	var src: Dictionary = value if value is Dictionary else {}
	var name_text: String = String(src.get("name", "Oyuncu")).strip_edges().substr(0, 20)
	if name_text.is_empty():
		name_text = "Oyuncu"
	var info: Dictionary = {
		"name": name_text,
		"short_name": String(src.get("short_name", name_text.substr(0, 3))).substr(0, 3).to_upper(),
		"design": CarDesignDatabase.sanitize(src.get("design", {})),
		"status": "race" if String(src.get("status", "lobby")) == "race" else "lobby",
	}
	for key: String in ["primary_color", "secondary_color", "helmet_color", "accent_color"]:
		var color: Variant = src.get(key, Color.WHITE)
		info[key] = color if color is Color else Color.WHITE
	return info


# ==============================================================================
# BAĞLANTI OLAYLARI
# ==============================================================================
func _on_connected_to_server() -> void:
	status_changed.emit("Bağlandı, lobiye katılınıyor…")
	_rpc_hello.rpc_id(1, PROTOCOL_VERSION, _local_info())


func _on_connection_failed() -> void:
	last_error = "Bağlantı kurulamadı."
	leave(last_error)


func _on_server_disconnected() -> void:
	var handler: Node = race_handler
	if handler != null and is_instance_valid(handler):
		handler.call("net_host_lost")
	leave("Lobi sahibiyle bağlantı koptu.")


func _on_peer_connected(_peer_id: int) -> void:
	pass


func _on_peer_disconnected(peer_id: int) -> void:
	if race_handler != null and is_instance_valid(race_handler):
		race_handler.call("net_peer_left", peer_id)
	if is_host():
		players.erase(peer_id)
		_ready_peers.erase(peer_id)
		_broadcast_lobby()


# ==============================================================================
# LOBİ RPC'LERİ
# ==============================================================================
@rpc("any_peer", "reliable")
func _rpc_hello(version: int, info: Variant) -> void:
	if not is_host():
		return
	var sender: int = multiplayer.get_remote_sender_id()
	var reason: String = ""
	if version != PROTOCOL_VERSION:
		reason = "Oyun sürümü farklı (lobi v%d, sen v%d)." % [PROTOCOL_VERSION, version]
	elif players.size() >= MAX_PLAYERS:
		reason = "Lobi dolu."
	elif not all_in_lobby():
		reason = "Lobide yarış sürüyor, biraz sonra tekrar dene."
	if not reason.is_empty():
		_rpc_rejected.rpc_id(sender, reason)
		return
	var clean: Dictionary = _sanitize_info(info)
	clean["status"] = "lobby"
	players[sender] = clean
	_broadcast_lobby()


@rpc("authority", "reliable")
func _rpc_rejected(reason: String) -> void:
	last_error = reason
	leave(reason)


@rpc("authority", "reliable")
func _rpc_lobby(p_players: Dictionary, settings: Dictionary) -> void:
	var clean: Dictionary = {}
	for key: Variant in p_players.keys():
		clean[int(key)] = _sanitize_info(p_players[key])
	players = clean
	lobby_settings = settings.duplicate()
	status_changed.emit("Lobide • %d oyuncu" % players.size())
	lobby_changed.emit()


func _broadcast_lobby() -> void:
	if not is_host():
		return
	_rpc_lobby.rpc(players, lobby_settings)
	lobby_changed.emit()


## Host: pist / tur ayarı.
func set_lobby_settings(track_id: String, total_laps: int) -> void:
	if not is_host():
		return
	lobby_settings = {"track_id": track_id, "total_laps": clampi(total_laps, 1, 30)}
	_broadcast_lobby()


## Oyuncu lobiye döndü (sonuç ekranından menüye).
func report_in_lobby() -> void:
	if not is_online:
		return
	if is_host():
		_set_status(1, "lobby")
	else:
		_rpc_status.rpc_id(1, "lobby")


@rpc("any_peer", "reliable")
func _rpc_status(status: String) -> void:
	if is_host():
		_set_status(multiplayer.get_remote_sender_id(), status)


func _set_status(peer_id: int, status: String) -> void:
	if players.has(peer_id):
		(players[peer_id] as Dictionary)["status"] = "race" if status == "race" else "lobby"
		_broadcast_lobby()


# ==============================================================================
# YARIŞ BAŞLATMA (host)
# ==============================================================================
## Host: grid'i kurar (insanlar + AI ile 8'e tamamlanır) ve herkesi yarış sahnesine geçirir.
func start_race() -> bool:
	if not is_host() or not all_in_lobby():
		return false
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.randomize()
	var track_id: String = String(lobby_settings.get("track_id", "random"))
	if track_id == "random" or not TrackDatabase.has_track(track_id):
		track_id = String(TrackDatabase.get_random_track(GameState.last_track_id).get("id", "silverstone"))
	var grid: Array = build_online_grid(players, rng.randi())
	var config: Dictionary = {
		"mode": "normal",
		"race_type": "online",
		"track_id": track_id,
		"total_laps": int(lobby_settings.get("total_laps", 5)),
		"car_count": grid.size(),
		"race_seed": rng.randi(),
		"online_grid": grid,
		"skip_intro": true,
	}
	for peer_id: int in get_player_ids():
		(players[peer_id] as Dictionary)["status"] = "race"
	_broadcast_lobby()
	_rpc_start_race.rpc(config)
	_rpc_start_race(config)
	return true


## Grid: insan oyuncular rastgele sıralanır, kalan yerleri lig AI'si doldurur (toplam MAX_PLAYERS).
static func build_online_grid(p_players: Dictionary, seed_value: int) -> Array:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value
	var options: Dictionary = LeagueManager.get_league_ai_pace_range(GameState.get_current_league_index())
	options["ai_skill"] = F1AIDriver.skill_for_league(GameState.get_current_league_index())
	var base: Array[Dictionary] = RaceGridData.build_grid(MAX_PLAYERS, "x", {}, options)
	var ai_entries: Array[Dictionary] = []
	for entry: Dictionary in base:
		if not bool(entry.get("is_player", false)):
			ai_entries.append(entry)
	var humans: Array[Dictionary] = []
	var ids: Array = p_players.keys()
	ids.sort()
	for key: Variant in ids:
		var info: Dictionary = p_players[key]
		humans.append({
			"id": car_id_for_peer(int(key)),
			"peer_id": int(key),
			"name": String(info["name"]),
			"short_name": String(info["short_name"]),
			"team_name": "Online",
			"primary_color": info["primary_color"],
			"secondary_color": info["secondary_color"],
			"helmet_color": info["helmet_color"],
			"accent_color": info["accent_color"],
			"design": info["design"],
			"driver_id": "",
			"is_player": false,
			"skill_pace": 1.0, "cornering_skill": 1.0, "aggression": 0.5, "defend_tendency": 0.5, "preferred_line": 0.0,
		})
	var grid: Array = []
	grid.append_array(humans)
	var needed: int = maxi(MAX_PLAYERS - humans.size(), 0)
	for i: int in range(mini(needed, ai_entries.size())):
		var ai: Dictionary = ai_entries[i].duplicate()
		ai["peer_id"] = 0
		grid.append(ai)
	# Grid sırası: tohumla karıştır (Fisher–Yates), sonra 1..N.
	for i: int in range(grid.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Variant = grid[i]
		grid[i] = grid[j]
		grid[j] = tmp
	for i: int in range(grid.size()):
		(grid[i] as Dictionary)["grid_position"] = i + 1
	return grid


@rpc("authority", "reliable")
func _rpc_start_race(config: Dictionary) -> void:
	_ready_peers = {}
	_lights_sent = false
	if is_host():
		_ready_wait = 0.0
	GameState.launch_race(config)


# ==============================================================================
# YARIŞ İÇİ RPC'LER
# ==============================================================================
## Yarış sahnesi kuruldu (her peer, host dahil).
func report_race_ready() -> void:
	if is_host():
		_ready_peers[1] = true
	else:
		_rpc_race_ready.rpc_id(1)


@rpc("any_peer", "reliable")
func _rpc_race_ready() -> void:
	if is_host():
		_ready_peers[multiplayer.get_remote_sender_id()] = true


func _all_ready() -> bool:
	for peer_id: int in get_player_ids():
		if not _ready_peers.has(peer_id):
			return false
	return true


@rpc("authority", "reliable", "call_local")
func _rpc_begin_lights(lights_out_delay: float) -> void:
	if race_handler != null and is_instance_valid(race_handler):
		race_handler.call("net_begin_lights", lights_out_delay)


## Host: ışıklar söndü.
func send_lights_out() -> void:
	if is_host():
		_rpc_lights_out.rpc()


@rpc("authority", "reliable")
func _rpc_lights_out() -> void:
	if race_handler != null and is_instance_valid(race_handler):
		race_handler.call("net_lights_out")


## Araç durumları (30 Hz, güvenilmez-sıralı). batch: [[car_id, ...durum], ...]
func send_states(batch: Array) -> void:
	if is_online and not batch.is_empty():
		_rpc_states.rpc(batch)


@rpc("any_peer", "unreliable_ordered")
func _rpc_states(batch: Array) -> void:
	if race_handler == null or not is_instance_valid(race_handler):
		return
	var sender: int = multiplayer.get_remote_sender_id()
	race_handler.call("net_apply_states", sender, batch)


## Bitiş (güvenilir): araç kimliği + bitiş süresi.
func send_finished(car_id: String, finish_time: float) -> void:
	if is_online:
		_rpc_finished.rpc(car_id, finish_time)


@rpc("any_peer", "reliable")
func _rpc_finished(car_id: String, finish_time: float) -> void:
	if race_handler != null and is_instance_valid(race_handler):
		race_handler.call("net_car_finished", multiplayer.get_remote_sender_id(), car_id, finish_time)


## Kart alındı (diğer oyunculara bildirim).
func send_card_taken(car_id: String, card_id: String, rarity: int) -> void:
	if is_online:
		_rpc_card_taken.rpc(car_id, card_id, rarity)


@rpc("any_peer", "reliable")
func _rpc_card_taken(car_id: String, card_id: String, rarity: int) -> void:
	if race_handler != null and is_instance_valid(race_handler):
		race_handler.call("net_card_taken", multiplayer.get_remote_sender_id(), car_id, card_id, rarity)
