extends Node
## F1 AutoRace PC — Prosedürel ses yöneticisi (Aşama 14, autoload: AudioManager).
## Harici ses dosyası YOK: motor sesi AudioStreamGenerator ile gerçek zamanlı sentezlenir (V6 turbo hibrit),
## efektler açılışta kodla üretilen AudioStreamWAV'lardır (6 oynatıcılı havuz).
## Ses kanalları (bus): Master → Engine / SFX / UI. Ayarlar GameState.audio_settings'ten gelir.
##
## ses-efekt dalı:
##   • Motor sentezi EngineSynth'e taşındı (bant sınırlı dalga + yumuşak tavan → son hızda tırmalama yok).
##   • Yarışta motor sesini EngineAudio düğümü üretir (set_external_engine(true)); AudioManager yalnızca
##     motorun açık / duraklatılmış durumunu tutar. Ayarlar menüsündeki motor testi buradaki sentezi kullanır.
##   • Çarpışma sesleri SfxSynth ile katmanlı üretilir; 3 stil (Gerçekçi / Tok / Hafif) × 3 güç × 3 çeşit.

const MIX_RATE: float = 22050.0
const SFX_POOL_SIZE: int = 6
const BUS_ENGINE: String = "Engine"
const BUS_SFX: String = "SFX"
const BUS_UI: String = "UI"
## Geriye dönük uyumluluk (eski sabitler; değerler EngineSynth'ten gelir).
const ENGINE_IDLE_HZ: float = EngineSynth.IDLE_HZ
const ENGINE_MAX_HZ: float = EngineSynth.CEILING_HZ
const PIT_LIMITER_HZ: float = EngineSynth.PIT_LIMITER_HZ
## Ağır kaza sesi (3D, olay yerinde) duyulma mesafesi.
const CRASH_3D_UNIT_SIZE: float = 30.0
const CRASH_3D_MAX_DISTANCE: float = 650.0

var _engine_player: AudioStreamPlayer
var _engine_playback: AudioStreamGeneratorPlayback
var _engine_active: bool = false
var _engine_paused: bool = false
var _external_engine: bool = false
var _synth: EngineSynth = EngineSynth.new()
var _last_gear: int = 1
var _noise_rng: RandomNumberGenerator = RandomNumberGenerator.new()

var _sfx_players: Array[AudioStreamPlayer] = []
var _ui_player: AudioStreamPlayer
## Oyun arayüzü: üzerine gelme sesi ayrı çalarda (tıklamayı kesmesin).
var _ui_hover_player: AudioStreamPlayer
var _last_hover_ms: int = 0
var _sfx_index: int = 0
var _sounds: Dictionary = {}
var _crash_sounds: Array = []          # [güç][çeşit] → AudioStreamWAV
var _crash_style_built: int = -1
var _test_crash_index: int = 0
var _settings: Dictionary = {"master": 0.80, "engine": 0.55, "sfx": 0.80, "ui": 0.75, "muted": false, "crash_style": 0}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_noise_rng.randomize()
	_ensure_buses()
	_build_engine_player()
	for i: int in range(SFX_POOL_SIZE):
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		player.bus = BUS_SFX
		add_child(player)
		_sfx_players.append(player)
	_ui_player = AudioStreamPlayer.new()
	_ui_player.bus = BUS_UI
	add_child(_ui_player)
	_ui_hover_player = AudioStreamPlayer.new()
	_ui_hover_player.bus = BUS_UI
	add_child(_ui_hover_player)
	_generate_sounds()
	if _crash_style_built == -1:
		_build_crash_sounds(int(_settings["crash_style"]))
	# Oyun olayları merkezi olarak burada seslendirilir (garaj, sandık, görev, bayrak).
	EventBus.part_merged.connect(func(_part: Dictionary) -> void: play_merge_success())
	EventBus.crate_opened.connect(_on_crate_opened)
	EventBus.mission_completed.connect(func(_m: Dictionary) -> void: play_mission_complete())
	EventBus.flag_state_changed.connect(func(flag: int, _msg: String) -> void: play_flag_alert(flag))


func _ensure_buses() -> void:
	for bus_name: String in [BUS_ENGINE, BUS_SFX, BUS_UI]:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var index: int = AudioServer.bus_count - 1
			AudioServer.set_bus_name(index, bus_name)
			AudioServer.set_bus_send(index, "Master")


func _build_engine_player() -> void:
	var generator: AudioStreamGenerator = AudioStreamGenerator.new()
	generator.mix_rate = MIX_RATE
	generator.buffer_length = 0.12
	_engine_player = AudioStreamPlayer.new()
	_engine_player.stream = generator
	_engine_player.bus = BUS_ENGINE
	add_child(_engine_player)


# ==============================================================================
# AYARLAR
# ==============================================================================
## settings: {master, engine, sfx, ui (0..1), muted, crash_style (0..2)}
func apply_audio_settings(settings: Dictionary) -> void:
	for key: String in ["master", "engine", "sfx", "ui"]:
		_settings[key] = clampf(float(settings.get(key, _settings[key])), 0.0, 1.0)
	_settings["muted"] = bool(settings.get("muted", false))
	_settings["crash_style"] = clampi(int(settings.get("crash_style", _settings["crash_style"])), 0, SfxSynth.CRASH_STYLE_NAMES.size() - 1)
	var master_value: float = 0.0 if bool(_settings["muted"]) else float(_settings["master"])
	_set_bus_volume("Master", master_value)
	_set_bus_volume(BUS_ENGINE, float(_settings["engine"]))
	_set_bus_volume(BUS_SFX, float(_settings["sfx"]))
	_set_bus_volume(BUS_UI, float(_settings["ui"]))
	if int(_settings["crash_style"]) != _crash_style_built:
		_build_crash_sounds(int(_settings["crash_style"]))


func get_crash_style() -> int:
	return int(_settings["crash_style"])


func _set_bus_volume(bus_name: String, linear: float) -> void:
	var index: int = AudioServer.get_bus_index(bus_name)
	if index == -1:
		return
	AudioServer.set_bus_volume_db(index, -80.0 if linear <= 0.001 else linear_to_db(linear))
	AudioServer.set_bus_mute(index, linear <= 0.001)


# ==============================================================================
# MOTOR SESİ
# ==============================================================================
func start_engine_audio() -> void:
	if _engine_active:
		return
	_engine_active = true
	_engine_paused = false
	_synth.reset()
	_last_gear = 1
	if _external_engine:
		return
	_engine_player.play()
	_engine_playback = _engine_player.get_stream_playback() as AudioStreamGeneratorPlayback


func stop_engine_audio() -> void:
	_engine_active = false
	_engine_playback = null
	if _engine_player != null:
		_engine_player.stop()


func set_engine_paused(paused: bool) -> void:
	_engine_paused = paused
	if _engine_player != null and _engine_active:
		_engine_player.stream_paused = paused


func is_engine_active() -> bool:
	return _engine_active


func is_engine_paused() -> bool:
	return _engine_paused


## Yarışta EngineAudio motor sesini kendisi üretir: true iken buradaki üreteç susar,
## start/stop/pause durumları yine burada tutulur (race_manager çağrıları değişmez).
func set_external_engine(external: bool) -> void:
	_external_engine = external
	if external:
		_engine_playback = null
		if _engine_player != null:
			_engine_player.stop()
	elif _engine_active and _engine_player != null and not _engine_player.playing:
		_engine_player.play()
		_engine_playback = _engine_player.get_stream_playback() as AudioStreamGeneratorPlayback


## Her karede yarıştan çağrılır. rpm_ratio 0..1 (vites içi devir), gear 1..8.
## Yarışta EngineAudio etkinse yalnızca hedefler saklanır (ses üretilmez).
func update_engine_audio(speed_kmh: float, is_braking: bool, is_overtake: bool, is_on_kerb: bool, in_pit_limiter: bool, gear: int, rpm_ratio: float) -> void:
	if not _engine_active:
		return
	_synth.limiter = in_pit_limiter
	if in_pit_limiter:
		_synth.target_freq = EngineSynth.PIT_LIMITER_HZ
	else:
		_synth.target_freq = EngineSynth.gear_rpm_to_hz(gear, rpm_ratio)
		if gear != _last_gear:
			_synth.trigger_shift(gear > _last_gear)
	_last_gear = gear
	_synth.target_amp = 0.12 if speed_kmh < 2.0 else (0.24 if is_braking else 0.36)
	_synth.target_brightness = 0.50 if is_overtake else (0.22 if is_braking else 0.36)
	_synth.rumble = 0.45 if is_on_kerb and speed_kmh > 20.0 else 0.0


func _process(_delta: float) -> void:
	if _external_engine or not _engine_active or _engine_paused or _engine_playback == null:
		return
	_synth.fill(_engine_playback)


# ==============================================================================
# EFEKTLER
# ==============================================================================
func play_ui_click() -> void:
	_play_ui("ui_click")


func play_start_light_beep(is_lights_out: bool) -> void:
	_play("lights_out" if is_lights_out else "light_beep")


func play_overtake_drs() -> void:
	_play("overtake_drs")


func play_overtake_success() -> void:
	_play("overtake_success")


## Eski API (hafif temas). Yeni kod play_contact(güç) kullanır.
func play_contact_thud() -> void:
	play_contact(0)


## Çarpışma / temas sesi. strength: 0 hafif temas, 1 sert temas, 2 ağır kaza / bariyer.
## Her çalışta rastgele çeşit + hafif pitch farkı (aynı ses tekrar tekrar duyulmaz).
func play_contact(strength: int) -> void:
	var stream: AudioStreamWAV = _pick_crash(strength)
	if stream == null or _sfx_players.is_empty():
		return
	var player: AudioStreamPlayer = _next_sfx_player()
	player.stream = stream
	player.pitch_scale = _noise_rng.randf_range(0.92, 1.08)
	player.volume_db = 0.0
	player.play()


## Ağır kaza sesi olay yerinde (3D): yakındaysa yüksek, uzaktaysa kısık duyulur.
func play_crash_at(world_position: Vector3, strength: int = 2) -> void:
	var stream: AudioStreamWAV = _pick_crash(strength)
	if stream == null:
		return
	var player: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
	player.bus = BUS_SFX
	player.stream = stream
	player.unit_size = CRASH_3D_UNIT_SIZE
	player.max_distance = CRASH_3D_MAX_DISTANCE
	player.pitch_scale = _noise_rng.randf_range(0.9, 1.05)
	add_child(player)
	player.global_position = world_position
	player.finished.connect(player.queue_free)
	player.play()


## Ayarlardaki "Çarpışma Testi" düğmesi: sırayla hafif → sert → ağır.
func play_crash_test() -> void:
	play_contact(_test_crash_index)
	_test_crash_index = (_test_crash_index + 1) % SfxSynth.CRASH_STRENGTH_COUNT


func _pick_crash(strength: int) -> AudioStreamWAV:
	if _crash_sounds.is_empty():
		return null
	var row: Array = _crash_sounds[clampi(strength, 0, _crash_sounds.size() - 1)]
	return row[_noise_rng.randi_range(0, row.size() - 1)] as AudioStreamWAV


func _build_crash_sounds(style: int) -> void:
	_crash_sounds.clear()
	for strength: int in range(SfxSynth.CRASH_STRENGTH_COUNT):
		var row: Array = []
		for variant: int in range(SfxSynth.CRASH_VARIANTS):
			row.append(SfxSynth.crash(style, strength, variant))
		_crash_sounds.append(row)
	_crash_style_built = style


func play_card_open() -> void:
	_play("card_open")


func play_card_select() -> void:
	_play("card_select")


func play_pit_wheelgun() -> void:
	_play("pit_wheelgun")


func play_flag_alert(flag: int) -> void:
	match flag:
		GameConstants.FlagState.YELLOW:
			_play("flag_yellow")
		GameConstants.FlagState.VSC:
			_play("flag_vsc")
		GameConstants.FlagState.SAFETY_CAR:
			_play("flag_sc")
		GameConstants.FlagState.RED:
			_play("flag_red")
		_:
			_play("flag_green")


func play_lap_complete(is_best: bool) -> void:
	_play("lap_best" if is_best else "lap")


func play_race_finish(is_podium: bool) -> void:
	_play("finish_podium" if is_podium else "finish")


func play_merge_success() -> void:
	_play("merge")


## highest_rarity: 0 Sıradan … 4 Efsanevi.
func play_crate_open(highest_rarity: int) -> void:
	_play("crate_%d" % clampi(highest_rarity, 0, 4))


func play_mission_complete() -> void:
	_play("mission")


func _on_crate_opened(_crate_id: Variant, results: Variant) -> void:
	var best: int = 0
	if results is Array:
		for item: Variant in results:
			if item is Dictionary:
				best = maxi(best, int((item as Dictionary).get("rarity", 0)))
	play_crate_open(best)


func _next_sfx_player() -> AudioStreamPlayer:
	var player: AudioStreamPlayer = _sfx_players[_sfx_index]
	_sfx_index = (_sfx_index + 1) % _sfx_players.size()
	return player


func _play(sound_name: String) -> void:
	if not _sounds.has(sound_name) or _sfx_players.is_empty():
		return
	var player: AudioStreamPlayer = _next_sfx_player()
	player.stream = _sounds[sound_name]
	player.pitch_scale = 1.0
	player.volume_db = 0.0
	player.play()


func _play_ui(sound_name: String) -> void:
	if not _sounds.has(sound_name) or _ui_player == null:
		return
	_ui_player.stream = _sounds[sound_name]
	_ui_player.play()


# ==============================================================================
# SES ÜRETİMİ (AudioStreamWAV, 16 bit mono)
# ==============================================================================
func _generate_sounds() -> void:
	_sounds["ui_click"] = _tone([1400.0], 0.045, 0.002, 0.04, "square", 0.0, 0.0, 0.35)
	# Oyun arayüzü sesleri (üzerine gelme, onay, ekran geçişi, ödül sayacı).
	_sounds["ui_hover"] = _tone([2300.0], 0.022, 0.002, 0.018, "sine", 0.0, 0.0, 0.10)
	_sounds["ui_confirm"] = _tone([330.0, 495.0], 0.20, 0.004, 0.14, "saw", 0.12, 990.0, 0.32)
	_sounds["ui_swipe"] = _tone([180.0], 0.16, 0.03, 0.12, "sine", 0.55, 520.0, 0.14)
	_sounds["ui_tick"] = _tone([1760.0], 0.028, 0.001, 0.02, "sine", 0.0, 0.0, 0.22)
	_sounds["ui_reward"] = _seq([[783.99, 0.08], [1046.5, 0.08], [1567.98, 0.22]], "sine", 0.42)
	_sounds["light_beep"] = _tone([440.0], 0.20, 0.005, 0.06, "sine", 0.0, 0.0, 0.6)
	_sounds["lights_out"] = _tone([880.0, 1320.0], 0.40, 0.005, 0.25, "sine", 0.0, 0.0, 0.6)
	_sounds["overtake_drs"] = _tone([320.0], 0.40, 0.02, 0.2, "saw", 0.35, 950.0, 0.45)
	_sounds["overtake_success"] = _seq([[660.0, 0.10], [990.0, 0.16]], "sine", 0.5)
	_sounds["card_open"] = _tone([420.0, 630.0], 0.45, 0.02, 0.25, "sine", 0.05, 1260.0, 0.45)
	_sounds["card_select"] = _tone([523.25, 659.25, 783.99], 0.32, 0.005, 0.28, "sine", 0.0, 0.0, 0.45)
	_sounds["pit_wheelgun"] = _bursts(4, 0.055, 0.03, 0.6)
	_sounds["flag_yellow"] = _seq([[720.0, 0.12], [0.0, 0.06], [720.0, 0.12]], "square", 0.35)
	_sounds["flag_vsc"] = _seq([[600.0, 0.10], [0.0, 0.05], [600.0, 0.10], [0.0, 0.05], [600.0, 0.10]], "square", 0.35)
	_sounds["flag_sc"] = _seq([[520.0, 0.18], [0.0, 0.05], [390.0, 0.30]], "square", 0.38)
	_sounds["flag_red"] = _seq([[440.0, 0.15], [330.0, 0.15], [440.0, 0.15], [330.0, 0.15], [440.0, 0.15], [330.0, 0.25]], "square", 0.4)
	_sounds["flag_green"] = _tone([500.0], 0.30, 0.01, 0.15, "sine", 0.0, 820.0, 0.45)
	_sounds["lap"] = _tone([880.0], 0.14, 0.004, 0.10, "sine", 0.0, 0.0, 0.4)
	_sounds["lap_best"] = _seq([[880.0, 0.10], [1320.0, 0.18]], "sine", 0.45)
	_sounds["finish"] = _seq([[523.25, 0.16], [659.25, 0.28]], "sine", 0.5)
	_sounds["finish_podium"] = _seq([[523.25, 0.13], [659.25, 0.13], [783.99, 0.13], [1046.5, 0.40]], "sine", 0.55)
	_sounds["merge"] = _tone([520.0, 780.0], 0.42, 0.01, 0.3, "sine", 0.03, 1560.0, 0.45)
	_sounds["mission"] = _seq([[783.99, 0.10], [987.77, 0.10], [1174.66, 0.26]], "sine", 0.5)
	for rarity: int in range(5):
		var top: float = 700.0 + 260.0 * float(rarity)
		_sounds["crate_%d" % rarity] = _tone([300.0 + 40.0 * float(rarity)], 0.35 + 0.1 * float(rarity), 0.01, 0.25, "saw", 0.2, top, 0.4)


## Tek ton veya akor; sweep_to > 0 ise frekans doğrusal kayar. wave: sine / square / saw.
func _tone(freqs: Array, duration: float, attack: float, release: float, wave: String, noise: float, sweep_to: float, volume: float) -> AudioStreamWAV:
	var count: int = int(duration * MIX_RATE)
	var data: PackedByteArray = PackedByteArray()
	data.resize(count * 2)
	var phases: Array[float] = []
	for _f: Variant in freqs:
		phases.append(0.0)
	for i: int in range(count):
		var t: float = float(i) / MIX_RATE
		var progress: float = float(i) / float(maxi(count - 1, 1))
		var env: float = minf(t / maxf(attack, 0.0001), 1.0) * minf((duration - t) / maxf(release, 0.0001), 1.0)
		var sample: float = 0.0
		for k: int in range(freqs.size()):
			var f: float = float(freqs[k])
			if sweep_to > 0.0:
				f = lerpf(f, sweep_to * f / float(freqs[0]), progress)
			phases[k] = fmod(phases[k] + f / MIX_RATE, 1.0)
			sample += _wave(phases[k], wave)
		sample /= float(maxi(freqs.size(), 1))
		sample = sample * (1.0 - noise) + _noise_rng.randf_range(-1.0, 1.0) * noise
		data.encode_s16(i * 2, int(clampf(sample * env * volume, -1.0, 1.0) * 32767.0))
	return _wav(data)


## Ardışık notalar: [[frekans, süre], ...] (frekans 0 = sessizlik).
func _seq(notes: Array, wave: String, volume: float) -> AudioStreamWAV:
	var data: PackedByteArray = PackedByteArray()
	for note: Variant in notes:
		var freq: float = float((note as Array)[0])
		var duration: float = float((note as Array)[1])
		var count: int = int(duration * MIX_RATE)
		var phase: float = 0.0
		var start: int = data.size()
		data.resize(start + count * 2)
		for i: int in range(count):
			var t: float = float(i) / MIX_RATE
			var env: float = minf(t / 0.005, 1.0) * minf((duration - t) / 0.03, 1.0)
			var sample: float = 0.0
			if freq > 0.0:
				phase = fmod(phase + freq / MIX_RATE, 1.0)
				sample = _wave(phase, wave)
			data.encode_s16(start + i * 2, int(clampf(sample * env * volume, -1.0, 1.0) * 32767.0))
	return _wav(data)


## Pit tabancası: kısa metalik gürültü patlamaları.
func _bursts(count: int, burst: float, gap: float, volume: float) -> AudioStreamWAV:
	var data: PackedByteArray = PackedByteArray()
	for b: int in range(count):
		var n: int = int(burst * MIX_RATE)
		var start: int = data.size()
		data.resize(start + (n + int(gap * MIX_RATE)) * 2)
		var phase: float = 0.0
		for i: int in range(n):
			var t: float = float(i) / float(n)
			phase = fmod(phase + 2400.0 / MIX_RATE, 1.0)
			var sample: float = _noise_rng.randf_range(-1.0, 1.0) * 0.7 + sin(phase * TAU) * 0.3
			data.encode_s16(start + i * 2, int(clampf(sample * (1.0 - t) * volume, -1.0, 1.0) * 32767.0))
	return _wav(data)


func _wave(phase: float, wave: String) -> float:
	match wave:
		"square":
			return 1.0 if phase < 0.5 else -1.0
		"saw":
			return 2.0 * phase - 1.0
	return sin(phase * TAU)


func _wav(data: PackedByteArray) -> AudioStreamWAV:
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = int(MIX_RATE)
	wav.stereo = false
	wav.data = data
	return wav


# ==============================================================================
# OYUN ARAYÜZÜ SESLERİ (UiFx kullanır)
# ==============================================================================
## Buton üzerine gelme: çok kısa, yumuşak tık (40 ms içinde tekrar çalmaz).
func play_ui_hover() -> void:
	var now: int = Time.get_ticks_msec()
	if now - _last_hover_ms < 40 or _ui_hover_player == null or not _sounds.has("ui_hover"):
		return
	_last_hover_ms = now
	_ui_hover_player.stream = _sounds["ui_hover"]
	_ui_hover_player.play()


## Ana eylem butonu (Yarışa Başla, Devam Et...): yükselen onay sesi.
func play_ui_confirm() -> void:
	_play_ui("ui_confirm")


## Ekran geçişi: hafif "whoosh".
func play_ui_swipe() -> void:
	if _ui_hover_player == null or not _sounds.has("ui_swipe"):
		return
	_ui_hover_player.stream = _sounds["ui_swipe"]
	_ui_hover_player.play()


## Ödül sayacı tıkırtısı ve bitiş sesi.
func play_ui_tick() -> void:
	if _ui_hover_player == null or not _sounds.has("ui_tick"):
		return
	_ui_hover_player.stream = _sounds["ui_tick"]
	_ui_hover_player.play()


func play_ui_reward() -> void:
	_play_ui("ui_reward")
