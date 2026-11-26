class_name EngineSynth
extends RefCounted
## F1 AutoRace PC — Ortak motor sesi sentezi + sanal vites / pitch modeli (ses-efekt dalı).
##
## Hem AudioManager (ayarlar menüsündeki motor testi) hem EngineAudio (yarış) bunu kullanır.
## Eski sentezdeki "son hızda tırmalama"nın iki nedeni vardı ve burada giderildi:
##   1) Ham testere/kare dalga 22 kHz'te yüksek frekansta ağır "aliasing" (katlanma) üretiyordu
##      → PolyBLEP ile bant sınırlı dalga + iki kademeli alçak geçiren süzgeç.
##   2) Frekans 750 Hz'e kadar çıkıp sert kırpılıyordu → yumuşak dizli bir TAVAN (CEILING_HZ);
##      tavana yaklaştıkça süzgeç de hafifçe kapanır, ses sertleşmez. Sert kırpma yerine yumuşak doyum.
## Fizikten bağımsızdır: yalnızca verilen hız / vites / devir değerlerini sese çevirir.

const MIX_RATE: float = 22050.0
## Sanal vites sayısı ve vites tepe hızlarının azami hıza oranı (son vites = azami hız → devir 1.0).
const GEAR_COUNT: int = 8
const GEAR_TOP_RATIOS: Array[float] = [0.29, 0.41, 0.52, 0.62, 0.72, 0.81, 0.90, 1.0]
## Rölanti ve tavan frekansı (Hz). V6 ateşleme frekansı ≈ devir/60 × 3 → 12.000 dev/dk ≈ 600 Hz.
const IDLE_HZ: float = 180.0
const CEILING_HZ: float = 585.0
## Pit limitörü frekansı.
const PIT_LIMITER_HZ: float = 250.0
## Vites başına devir aralığının tepe noktası (alt viteslerde tavanın biraz altında kalır).
const LOW_GEAR_PEAK: float = 0.86
## Vites değiştirdikten sonra devrin düştüğü oran (gerçek F1: ~%85 → kısa ama duyulur pitch düşüşü).
const SHIFT_DROP_RPM: float = 0.58

# --- Ses durumu (ses parçası başına) ---
var freq: float = IDLE_HZ
var target_freq: float = IDLE_HZ
var amp: float = 0.0
var target_amp: float = 0.0
var brightness: float = 0.35
var target_brightness: float = 0.35
var rumble: float = 0.0
var limiter: bool = false

var _phase: float = 0.0
var _phase_sub: float = 0.0
var _phase_mod: float = 0.0
var _limiter_phase: float = 0.0
var _lp1: float = 0.0
var _lp2: float = 0.0
var _noise_lp: float = 0.0
var _cut_time: float = 0.0
var _cut_length: float = 0.0
var _cut_depth: float = 0.0
var _fast_glide_time: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(seed_value: int = 0) -> void:
	if seed_value == 0:
		_rng.randomize()
	else:
		_rng.seed = seed_value


# ==============================================================================
# SANAL VİTES / PITCH MODELİ (statik)
# ==============================================================================
## 0..top_kmh hız aralığını 8 vitese böler. Dönen Vector2(vites 1..8, vites içi devir 0..1).
## top_kmh aracın referans azami hızıdır; bunun üstünde (DRS / koridor) devir 1.0'da kalır.
static func compute_gear_rpm(speed_kmh: float, top_kmh: float) -> Vector2:
	var top: float = maxf(top_kmh, 120.0)
	var speed: float = maxf(speed_kmh, 0.0)
	var previous_top: float = 0.0
	for i: int in range(GEAR_COUNT):
		var gear_top: float = GEAR_TOP_RATIOS[i] * top
		if speed <= gear_top or i == GEAR_COUNT - 1:
			var frac: float = clampf((speed - previous_top) / maxf(gear_top - previous_top, 1.0), 0.0, 1.0)
			var rpm: float = lerpf(0.18, 1.0, frac) if i == 0 else lerpf(SHIFT_DROP_RPM, 1.0, frac)
			return Vector2(float(i + 1), rpm)
		previous_top = gear_top
	return Vector2(float(GEAR_COUNT), 1.0)


## Vites + devir → motor frekansı (Hz). Üst viteslerde tepe tavana yaklaşır; 8. viteste devir 1.0 = tavan.
## Tavan yumuşak dizlidir: son %12'lik bölümde frekans tavana asimptotik yaklaşır, asla aşmaz.
static func gear_rpm_to_hz(gear: int, rpm: float, idle_hz: float = IDLE_HZ, ceiling_hz: float = CEILING_HZ) -> float:
	var g: float = clampf(float(gear - 1) / float(GEAR_COUNT - 1), 0.0, 1.0)
	var peak: float = lerpf(LOW_GEAR_PEAK, 1.0, g * g)
	var x: float = clampf(rpm, 0.0, 1.0) * peak
	# Yumuşak diz: x 0.88'i geçince eğim azalır (tavana "çarpma" hissi yok).
	var knee: float = 0.88
	if x > knee:
		var over: float = (x - knee) / (1.0 - knee)
		x = knee + (1.0 - knee) * (1.0 - pow(1.0 - over, 2.0))
	return lerpf(idle_hz, ceiling_hz, x)


# ==============================================================================
# KONTROL
# ==============================================================================
## Vites geçişi: kısa ateşleme kesiği (genlik düşüşü) + hızlı pitch kayması.
## upshift = false ise geri vites (kısa gaz pompası, daha hafif kesik).
func trigger_shift(upshift: bool) -> void:
	_cut_time = 0.0
	_cut_length = 0.075 if upshift else 0.05
	_cut_depth = 0.62 if upshift else 0.35
	_fast_glide_time = 0.06


func reset() -> void:
	freq = IDLE_HZ
	target_freq = IDLE_HZ
	amp = 0.0
	_lp1 = 0.0
	_lp2 = 0.0
	_cut_length = 0.0


# ==============================================================================
# SENTEZ
# ==============================================================================
## Üretecin boş tamponunu doldurur (her karede çağrılır).
func fill(playback: AudioStreamGeneratorPlayback) -> void:
	if playback == null:
		return
	var frames: int = playback.get_frames_available()
	if frames <= 0:
		return
	var buffer: PackedVector2Array = PackedVector2Array()
	buffer.resize(frames)
	for i: int in range(frames):
		var value: float = next_sample()
		buffer[i] = Vector2(value, value)
	playback.push_buffer(buffer)


## Tek örnek üretir (MIX_RATE). Bant sınırlı testere + kare + alt oktav, iki kademeli alçak geçiren.
func next_sample() -> float:
	var dt: float = 1.0 / MIX_RATE
	# Pitch kayması: normalde ~55 ms zaman sabiti; vites anında ~18 ms (kısa ve net pitch düşüşü).
	var glide: float = 0.0025
	if _fast_glide_time > 0.0:
		_fast_glide_time -= dt
		glide = 0.0075
	freq += (target_freq - freq) * glide
	amp += (target_amp - amp) * 0.0018
	brightness += (target_brightness - brightness) * 0.001

	var f: float = freq
	if limiter:
		_limiter_phase = fmod(_limiter_phase + 17.0 * dt, 1.0)
	# Tavanda bile tamamen "steril" olmasın diye çok hafif doğal titreşim (±%0.25, ~6 Hz).
	_phase_mod = fmod(_phase_mod + 6.0 * dt, 1.0)
	f *= 1.0 + 0.0025 * sin(_phase_mod * TAU)

	var inc: float = f * dt
	_phase += inc
	if _phase >= 1.0:
		_phase -= 1.0
	_phase_sub = fmod(_phase_sub + inc * 0.5, 1.0)

	var saw: float = 2.0 * _phase - 1.0 - _poly_blep(_phase, inc)
	var square: float = (1.0 if _phase < 0.5 else -1.0) + _poly_blep(_phase, inc) - _poly_blep(fmod(_phase + 0.5, 1.0), inc)
	var sub: float = sin(_phase_sub * TAU)
	var sample: float = saw * (0.42 + brightness * 0.30) + square * 0.16 * brightness + sub * 0.42

	# Mekanik gürültü: süzülmüş (hışırtı değil, gövde) + kerb titreşimi.
	_noise_lp += (_rng.randf_range(-1.0, 1.0) - _noise_lp) * 0.18
	sample += _noise_lp * (0.10 + rumble * 0.45)
	if rumble > 0.0:
		sample *= 1.0 + 0.28 * sin(_phase_sub * TAU * 0.25)

	# Alçak geçiren süzgeç: parlaklıkla açılır, tavana yaklaştıkça hafifçe kapanır (tırmalama yok).
	var ceiling_closeness: float = clampf((f - 420.0) / (CEILING_HZ - 420.0), 0.0, 1.0)
	var cutoff: float = lerpf(1500.0, 3400.0, brightness) * lerpf(1.0, 0.78, ceiling_closeness)
	var coef: float = 1.0 - exp(-TAU * cutoff * dt)
	_lp1 += (sample - _lp1) * coef
	_lp2 += (_lp1 - _lp2) * coef
	sample = _lp2

	# Vites kesiği: genlik hızla düşer ve geri gelir.
	var gain: float = 1.0
	if _cut_length > 0.0 and _cut_time < _cut_length:
		var p: float = _cut_time / _cut_length
		gain = 1.0 - _cut_depth * sin(p * PI)
		_cut_time += dt
	if limiter:
		gain *= 0.55 + 0.45 * float(_limiter_phase < 0.5)

	# Yumuşak doyum (sert kırpma yerine): tok ama cızırtısız.
	var x: float = sample * amp * gain * 1.6
	return x / (1.0 + absf(x))


func _poly_blep(t: float, dt: float) -> float:
	if dt <= 0.0:
		return 0.0
	if t < dt:
		var a: float = t / dt
		return a + a - a * a - 1.0
	if t > 1.0 - dt:
		var b: float = (t - 1.0) / dt
		return b * b + b + b + 1.0
	return 0.0


## Rakip araçlar için döngülü motor sesi (sabit base_hz). pitch_scale ile hız → frekans verilir.
## base_hz × seconds ve base_hz/2 × seconds tam sayı olmalı (kesintisiz döngü): 300 Hz × 1 sn.
static func render_loop(base_hz: float = 300.0, seconds: float = 1.0, bright: float = 0.32) -> AudioStreamWAV:
	var synth: EngineSynth = EngineSynth.new(1234)
	synth.freq = base_hz
	synth.target_freq = base_hz
	synth.amp = 0.55
	synth.target_amp = 0.55
	synth.brightness = bright
	synth.target_brightness = bright
	# Süzgeç durumunun oturması için ısınma.
	for _i: int in range(int(MIX_RATE * 0.25)):
		synth.next_sample()
	# Fazı başa al (döngü noktasında süreklilik).
	synth._phase = 0.0
	synth._phase_sub = 0.0
	synth._phase_mod = 0.0
	var count: int = int(MIX_RATE * seconds)
	var data: PackedByteArray = PackedByteArray()
	data.resize(count * 2)
	for i: int in range(count):
		data.encode_s16(i * 2, int(clampf(synth.next_sample(), -1.0, 1.0) * 32767.0))
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = int(MIX_RATE)
	wav.stereo = false
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = count
	return wav
