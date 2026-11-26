class_name EngineAudio
extends Node
## F1 AutoRace PC — Yarış sesi katmanları (ses-efekt dalı). Fizikten AYRI; yalnızca okur.
##
## Okunan değerler (F1Car): current_speed, get_reference_top_speed_kmh(), surface (CarPhysics.Surface),
## controls.manual_slow ("Yavaşla" tuşu), is_braking (otomatik fren), is_overtake_mode, is_in_pit(),
## is_retired, global_position. Fizik durumuna hiçbir şey YAZMAZ → oyun mantığı / determinizm etkilenmez.
##
## Katmanlar:
##   • Oyuncu motoru: engine_loop atanmışsa döngü + pitch_scale; yoksa EngineSynth üreteci (bant sınırlı).
##     Sanal 8 vites: her viteste pitch yükselir, geçişte kısa pitch düşüşü + ateşleme kesiği.
##     Azami hızda pitch yumuşak tavanda durur; son %10'luk hız aralığında motor biraz kısılır.
##   • Rüzgar: hızla yükselir, son %10'da öne çıkar.
##   • Yüzey: kerb'de "trrr" titreşimi, çimde boğuk hışırtı (fade ile girer/çıkar).
##   • Fren: "Yavaşla" basılıyken kısa lastik / fren katmanı.
##   • Rakipler: AudioStreamPlayer3D (konumsal), mesafeyle söner; en yakın N araç çalar.
## layers_enabled = false (ayarlardaki efekt bayrağı kapalı): yalnızca oyuncu motoru çalar.

# ------------------------------------------------------------------------------
# GENEL
# ------------------------------------------------------------------------------
## Efekt bayrağı: false iken rüzgar / yüzey / fren / rakip sesleri tamamen kapalı (yalnızca motor).
@export var layers_enabled: bool = true
## Gerçek motor ses dosyası (döngülü). Boşsa EngineSynth ile prosedürel motor sesi üretilir.
@export var engine_loop: AudioStream = null
## engine_loop dosyasının kaydedildiği motor frekansı (Hz). pitch_scale = hedef_frekans / bu değer.
@export var engine_loop_base_hz: float = 300.0

# ------------------------------------------------------------------------------
# MOTOR (PITCH)
# ------------------------------------------------------------------------------
## Rölanti frekansı (Hz).
@export var idle_hz: float = EngineSynth.IDLE_HZ
## Pitch tavanı (Hz): azami hızda burada durur, asla aşmaz (tırmalama yok).
@export var ceiling_hz: float = EngineSynth.CEILING_HZ
## Motor genliği: tam gaz / otomatik fren (gaz kesik) / duruş.
@export var engine_amp_throttle: float = 0.36
@export var engine_amp_braking: float = 0.24
@export var engine_amp_idle: float = 0.12
## Son hız aralığı başlangıcı (azami hız oranı). 0.90 = son %10.
@export_range(0.5, 1.0) var top_band_start: float = 0.90
## Son hız aralığında motorun kısılma miktarı (dB, negatif).
@export var top_band_engine_db: float = -4.5

# ------------------------------------------------------------------------------
# RÜZGAR
# ------------------------------------------------------------------------------
## Rüzgarın duyulmaya başladığı hız oranı.
@export var wind_start_ratio: float = 0.35
## Rüzgar seviyesi: normal en yüksek ve son %10'daki ek artış (dB).
@export var wind_max_db: float = -12.0
@export var wind_top_band_boost_db: float = 5.0
## Rüzgar pitch'i düşük → yüksek hız.
@export var wind_pitch_low: float = 0.80
@export var wind_pitch_high: float = 1.25

# ------------------------------------------------------------------------------
# YÜZEY + FREN
# ------------------------------------------------------------------------------
@export var kerb_db: float = -6.0
@export var grass_db: float = -7.0
## Yüzey sesinin girme / çıkma hızı (saniyede doğrusal seviye).
@export var surface_fade_in: float = 10.0
@export var surface_fade_out: float = 4.0
## Fren katmanı: seviye, en düşük hız (km/s), basışta ilk patlamanın süresi ve sonrası kalan oran.
@export var brake_db: float = -9.0
@export var brake_min_speed_kmh: float = 70.0
@export var brake_burst_time: float = 0.45
@export_range(0.0, 1.0) var brake_hold_level: float = 0.30

# ------------------------------------------------------------------------------
# RAKİPLER (konumsal)
# ------------------------------------------------------------------------------
## Aynı anda çalan en fazla rakip motoru (en yakınlar).
@export var rival_max_active: int = 6
## 3D ses: bu mesafede tam seviye (m), bunun ötesinde söner; max_distance'ta tamamen kesilir.
@export var rival_unit_size: float = 9.0
@export var rival_max_distance: float = 140.0
@export var rival_volume_db: float = -3.0
## Rakip motor döngüsünün parlaklığı (0..1).
@export var rival_brightness: float = 0.30

const ROLLING_BASE_HZ: float = 300.0

var player: F1Car = null
var cars: Array[F1Car] = []

var _synth: EngineSynth = EngineSynth.new()
var _engine_gen_player: AudioStreamPlayer = null
var _engine_gen_playback: AudioStreamGeneratorPlayback = null
var _engine_loop_player: AudioStreamPlayer = null
var _wind: AudioStreamPlayer = null
var _kerb: AudioStreamPlayer = null
var _grass: AudioStreamPlayer = null
var _brake: AudioStreamPlayer = null
var _rival_stream: AudioStream = null
var _rival_players: Dictionary = {}    # F1Car → AudioStreamPlayer3D
var _rival_gears: Dictionary = {}      # F1Car → int (son vites; geçiş kesiği için)
var _rival_cut: Dictionary = {}        # F1Car → float (kalan kesik süresi)

var _last_gear: int = 1
var _kerb_level: float = 0.0
var _grass_level: float = 0.0
var _brake_level: float = 0.0
var _brake_time: float = 0.0
var _wind_level: float = 0.0
var _engine_trim: float = 1.0
var _was_running: bool = false
var _was_paused: bool = false

## Test / hata ayıklama için son hesaplanan değerler.
var debug_state: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	name = "EngineAudio"
	AudioManager.set_external_engine(true)
	if engine_loop != null:
		_engine_loop_player = _make_player(engine_loop, AudioManager.BUS_ENGINE)
	else:
		var generator: AudioStreamGenerator = AudioStreamGenerator.new()
		generator.mix_rate = EngineSynth.MIX_RATE
		generator.buffer_length = 0.12
		_engine_gen_player = _make_player(generator, AudioManager.BUS_ENGINE)
	if layers_enabled:
		_wind = _make_player(SfxSynth.wind_loop(), AudioManager.BUS_SFX)
		_kerb = _make_player(SfxSynth.kerb_loop(), AudioManager.BUS_SFX)
		_grass = _make_player(SfxSynth.grass_loop(), AudioManager.BUS_SFX)
		_brake = _make_player(SfxSynth.brake_loop(), AudioManager.BUS_SFX)
		_rival_stream = engine_loop if engine_loop != null else EngineSynth.render_loop(ROLLING_BASE_HZ, 1.0, rival_brightness)


func _exit_tree() -> void:
	AudioManager.set_external_engine(false)


## Oyuncu aracı ve tüm araçlar (rakip sesleri için). Yarış kurulduktan sonra çağrılır.
func setup(player_car: F1Car, all_cars: Array[F1Car]) -> void:
	player = player_car
	cars = all_cars
	_synth.reset()
	_last_gear = 1


func _make_player(stream: AudioStream, bus: String) -> AudioStreamPlayer:
	var p: AudioStreamPlayer = AudioStreamPlayer.new()
	p.stream = stream
	p.bus = bus
	p.volume_db = -80.0
	add_child(p)
	return p


# ==============================================================================
# GÜNCELLEME (_process; fizikten bağımsız)
# ==============================================================================
func _process(delta: float) -> void:
	var running: bool = AudioManager.is_engine_active() and player != null and is_instance_valid(player)
	var paused: bool = AudioManager.is_engine_paused() or get_tree().paused
	if running != _was_running:
		_was_running = running
		_set_running(running)
	if not running:
		return
	if paused != _was_paused:
		_was_paused = paused
		_set_paused(paused)
	if paused:
		return
	var dt: float = minf(delta, 0.05)
	_update_player_engine(dt)
	if layers_enabled:
		_update_layers(dt)
		_update_rivals(dt)
	if _engine_gen_playback != null:
		_synth.fill(_engine_gen_playback)


func _set_running(running: bool) -> void:
	var players: Array[AudioStreamPlayer] = _all_2d_players()
	if running:
		_synth.reset()
		_last_gear = 1
		if _engine_gen_player != null:
			_engine_gen_player.volume_db = 0.0
			_engine_gen_player.play()
			_engine_gen_playback = _engine_gen_player.get_stream_playback() as AudioStreamGeneratorPlayback
		if _engine_loop_player != null:
			_engine_loop_player.play()
	else:
		_engine_gen_playback = null
		for p: AudioStreamPlayer in players:
			p.stop()
		for car: Variant in _rival_players.keys():
			(_rival_players[car] as AudioStreamPlayer3D).stop()


func _set_paused(paused: bool) -> void:
	for p: AudioStreamPlayer in _all_2d_players():
		p.stream_paused = paused
	for car: Variant in _rival_players.keys():
		(_rival_players[car] as AudioStreamPlayer3D).stream_paused = paused


func _all_2d_players() -> Array[AudioStreamPlayer]:
	var list: Array[AudioStreamPlayer] = []
	for p: AudioStreamPlayer in [_engine_gen_player, _engine_loop_player, _wind, _kerb, _grass, _brake]:
		if p != null:
			list.append(p)
	return list


## Azami hız oranı (0..~1.1). Referans azami hız: parça + pilot dahil, DRS / koridor hariç.
func get_speed_ratio(car: F1Car) -> float:
	var top_mps: float = maxf(car.get_reference_top_speed_kmh() / 3.6, 30.0)
	return car.current_speed / top_mps


## Hız → motor frekansı (sanal 8 vites, yumuşak tavan). Dönen Vector3(frekans, vites, devir).
func compute_engine_hz(car: F1Car) -> Vector3:
	var speed_kmh: float = car.current_speed * 3.6
	var gear_rpm: Vector2 = EngineSynth.compute_gear_rpm(speed_kmh, car.get_reference_top_speed_kmh())
	var hz: float = EngineSynth.gear_rpm_to_hz(int(gear_rpm.x), gear_rpm.y, idle_hz, ceiling_hz)
	if speed_kmh < 1.0:
		hz = idle_hz
	return Vector3(minf(hz, ceiling_hz), gear_rpm.x, gear_rpm.y)


func _update_player_engine(dt: float) -> void:
	var in_limiter: bool = player.is_in_pit()
	var engine: Vector3 = compute_engine_hz(player)
	var gear: int = int(engine.y)
	var ratio: float = get_speed_ratio(player)
	_synth.limiter = in_limiter
	if in_limiter:
		_synth.target_freq = EngineSynth.PIT_LIMITER_HZ
	else:
		_synth.target_freq = engine.x
		if gear != _last_gear and player.current_speed > 1.0:
			_synth.trigger_shift(gear > _last_gear)
	_last_gear = gear

	var stopped: bool = player.current_speed < 0.6
	var amp: float = engine_amp_idle if stopped else (engine_amp_braking if player.is_braking else engine_amp_throttle)
	# Son %10'luk hız aralığı: motor biraz kısılır (rüzgar öne çıkar).
	var top_band: float = smoothstep(top_band_start, 1.0, ratio)
	var trim_target: float = db_to_linear(top_band_engine_db * top_band)
	_engine_trim = move_toward(_engine_trim, trim_target, dt * 1.5)
	_synth.target_amp = amp * _engine_trim
	# Tavana yaklaşırken parlaklık artmaz (Overtake'te bile sınırlı) → cızırtı yok.
	var bright: float = 0.48 if player.is_overtake_mode else (0.22 if player.is_braking else 0.36)
	_synth.target_brightness = lerpf(bright, minf(bright, 0.30), top_band)
	_synth.rumble = 0.35 if player.is_on_kerb and player.current_speed > 6.0 else 0.0
	if _engine_loop_player != null:
		_engine_loop_player.pitch_scale = clampf(_synth.target_freq / maxf(engine_loop_base_hz, 1.0), 0.3, 3.5)
		_engine_loop_player.volume_db = linear_to_db(maxf(_synth.target_amp / engine_amp_throttle, 0.001))
	debug_state["engine_hz"] = _synth.target_freq
	debug_state["gear"] = gear
	debug_state["rpm"] = engine.z
	debug_state["speed_ratio"] = ratio
	debug_state["engine_trim_db"] = linear_to_db(_engine_trim)


func _update_layers(dt: float) -> void:
	var speed_kmh: float = player.current_speed * 3.6
	var ratio: float = get_speed_ratio(player)
	# Rüzgar.
	var wind_target: float = smoothstep(wind_start_ratio, 1.0, ratio)
	_wind_level = move_toward(_wind_level, wind_target, dt * 0.8)
	var wind_db: float = wind_max_db + wind_top_band_boost_db * smoothstep(top_band_start, 1.0, ratio)
	_set_layer(_wind, _wind_level, wind_db, lerpf(wind_pitch_low, wind_pitch_high, clampf(ratio, 0.0, 1.1)))

	# Yüzey (fade ile).
	var on_kerb: bool = player.surface == CarPhysics.Surface.KERB and player.current_speed > 5.0
	var on_grass: bool = player.surface == CarPhysics.Surface.GRASS and player.current_speed > 3.0
	_kerb_level = move_toward(_kerb_level, 1.0 if on_kerb else 0.0, dt * (surface_fade_in if on_kerb else surface_fade_out))
	_grass_level = move_toward(_grass_level, 1.0 if on_grass else 0.0, dt * (surface_fade_in if on_grass else surface_fade_out))
	_set_layer(_kerb, _kerb_level, kerb_db, clampf(player.current_speed / 40.0, 0.55, 1.9))
	var grass_speed: float = clampf(player.current_speed / 30.0, 0.4, 1.0)
	_set_layer(_grass, _grass_level * grass_speed, grass_db, lerpf(0.75, 1.15, grass_speed))

	# Fren: basışta kısa patlama, basılı tutulursa düşük seviyede devam, bırakınca hızla söner.
	var braking: bool = player.controls != null and player.controls.manual_slow and speed_kmh > brake_min_speed_kmh
	if braking:
		_brake_time += dt
		var target: float = lerpf(1.0, brake_hold_level, clampf(_brake_time / maxf(brake_burst_time, 0.01), 0.0, 1.0))
		_brake_level = move_toward(_brake_level, target, dt * 12.0)
	else:
		_brake_time = 0.0
		_brake_level = move_toward(_brake_level, 0.0, dt * 6.0)
	_set_layer(_brake, _brake_level, brake_db, clampf(0.85 + speed_kmh / 1200.0, 0.85, 1.15))
	debug_state["wind_level"] = _wind_level
	debug_state["wind_db"] = wind_db
	debug_state["kerb_level"] = _kerb_level
	debug_state["grass_level"] = _grass_level
	debug_state["brake_level"] = _brake_level


func _set_layer(p: AudioStreamPlayer, level: float, max_db: float, pitch: float) -> void:
	if p == null:
		return
	if level <= 0.002:
		if p.playing:
			p.stop()
		return
	if not p.playing:
		p.play()
	p.volume_db = max_db + linear_to_db(level)
	p.pitch_scale = pitch


# ==============================================================================
# RAKİPLER (konumsal)
# ==============================================================================
func _update_rivals(dt: float) -> void:
	if _rival_stream == null:
		return
	var listener: Vector3 = player.global_position
	var camera: Camera3D = get_viewport().get_camera_3d() if get_viewport() != null else null
	if camera != null:
		listener = camera.global_position
	# En yakın N rakip.
	var candidates: Array = []
	for car: F1Car in cars:
		if car == player or not is_instance_valid(car) or car.is_retired or not car.visible:
			continue
		var dist: float = listener.distance_to(car.global_position)
		if dist <= rival_max_distance:
			candidates.append([dist, car])
	candidates.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var active: Dictionary = {}
	for i: int in range(mini(candidates.size(), rival_max_active)):
		active[candidates[i][1]] = true

	for car: Variant in _rival_players.keys():
		if not is_instance_valid(car) or not active.has(car):
			var old: AudioStreamPlayer3D = _rival_players[car]
			if is_instance_valid(old):
				old.stop()
	for key: Variant in active.keys():
		var car: F1Car = key as F1Car
		var p: AudioStreamPlayer3D = _rival_players.get(car, null)
		if p == null or not is_instance_valid(p):
			p = AudioStreamPlayer3D.new()
			p.stream = _rival_stream
			p.bus = AudioManager.BUS_ENGINE
			p.unit_size = rival_unit_size
			p.max_distance = rival_max_distance
			p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
			p.volume_db = rival_volume_db
			car.add_child(p)
			_rival_players[car] = p
			_rival_gears[car] = 1
		var engine: Vector3 = compute_engine_hz(car)
		var gear: int = int(engine.y)
		if gear != int(_rival_gears.get(car, 1)):
			_rival_cut[car] = 0.07 if gear > int(_rival_gears.get(car, 1)) else 0.04
			_rival_gears[car] = gear
		var cut: float = float(_rival_cut.get(car, 0.0))
		var cut_db: float = 0.0
		if cut > 0.0:
			cut_db = -7.0
			_rival_cut[car] = cut - dt
		var base_hz: float = engine_loop_base_hz if engine_loop != null else ROLLING_BASE_HZ
		p.pitch_scale = clampf(engine.x / base_hz, 0.3, 3.5)
		var off_throttle_db: float = -3.0 if car.is_braking else 0.0
		p.volume_db = rival_volume_db + cut_db + off_throttle_db
		if not p.playing:
			# Her rakip farklı noktadan başlasın (aynı fazda "koro" olmasın).
			p.play(randf() * 0.9)
	debug_state["rivals_active"] = active.size()


## Test: aktif rakip ses kaynaklarının sayısı.
func get_active_rival_count() -> int:
	var n: int = 0
	for car: Variant in _rival_players.keys():
		var p: AudioStreamPlayer3D = _rival_players[car]
		if is_instance_valid(p) and p.playing:
			n += 1
	return n
