class_name SfxSynth
extends RefCounted
## F1 AutoRace PC — Kodla üretilen yarış efektleri (ses-efekt dalı). Harici ses dosyası yok.
##
## ÇARPIŞMA SESLERİ (eski tek "boğuk sinüs gümbürtüsü"nün yerine) katmanlıdır:
##   • çıtırtı   : 5–15 ms yüksek geçiren gürültü patlaması (karbon fiber kırılma anı)
##   • gövde     : 130 → 40 Hz düşen, hızla sönen tok darbe
##   • kırıntı   : giderek seyrelen kısa gürültü taneleri (parçaların dağılması)
##   • sürtünme  : metalik/karbon sürtünme (hafif temasta baskın)
## Stiller: 0 Gerçekçi, 1 Tok (Arcade), 2 Hafif. Güç: 0 hafif temas, 1 sert temas, 2 ağır kaza / bariyer.
##
## DÖNGÜLER: rüzgar, kerb titreşimi, çim hışırtısı, lastik/fren sesi. Uçları çapraz geçişle birleştirilir
## (döngü noktasında tık sesi olmaz).

const MIX_RATE: float = 22050.0
const CRASH_STYLE_NAMES: Array[String] = ["Gerçekçi", "Tok (Arcade)", "Hafif"]
const CRASH_STRENGTH_COUNT: int = 3
const CRASH_VARIANTS: int = 3


# ==============================================================================
# ÇARPIŞMA
# ==============================================================================
## style 0..2, strength 0..2, variant tohum çeşitliliği için.
static func crash(style: int, strength: int, variant: int) -> AudioStreamWAV:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 9001 + style * 131 + strength * 17 + variant * 7
	var s: float = float(clampi(strength, 0, 2))
	# Stil katsayıları: [çıtırtı, gövde, kırıntı, sürtünme, gövde süresi, ses, doyum]
	var mix: Array[float]
	match style:
		1:
			mix = [0.55, 1.25, 0.55, 0.30, 1.25, 0.95, 2.4]
		2:
			mix = [0.25, 0.55, 0.25, 0.55, 0.75, 0.55, 1.0]
		_:
			mix = [0.85, 0.80, 1.00, 0.70, 1.0, 0.85, 1.4]
	var duration: float = [0.32, 0.55, 1.05][int(s)] * (0.9 + 0.2 * rng.randf())
	var count: int = int(duration * MIX_RATE)
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(count)

	# 1) Çıtırtı: yüksek geçiren gürültü patlaması.
	var crack_len: int = int((0.006 + 0.004 * s) * MIX_RATE)
	var prev: float = 0.0
	for i: int in range(mini(crack_len, count)):
		var n: float = rng.randf_range(-1.0, 1.0)
		var hp: float = n - prev
		prev = n
		var env: float = 1.0 - float(i) / float(crack_len)
		out[i] += hp * env * env * mix[0] * (0.55 + 0.25 * s)

	# 2) Gövde: düşen tok darbe (yumuşak başlangıç, üstel sönüm).
	var body_decay: float = (0.06 + 0.07 * s) * mix[4]
	var f0: float = rng.randf_range(115.0, 145.0) - 15.0 * s
	var f1: float = 38.0
	var phase: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / MIX_RATE
		var f: float = f1 + (f0 - f1) * exp(-t / 0.045)
		phase = fmod(phase + f / MIX_RATE, 1.0)
		var env: float = minf(t / 0.0015, 1.0) * exp(-t / body_decay)
		if env < 0.0005 and t > 0.02:
			break
		out[i] += sin(phase * TAU) * env * mix[1] * (0.55 + 0.2 * s)

	# 3) Kırıntı: seyrelen kısa taneler (bant geçiren gürültü).
	var grains: int = int((6.0 + 14.0 * s) * mix[2])
	var spread: float = duration * 0.85
	for g: int in range(grains):
		var start_t: float = pow(rng.randf(), 1.8) * spread + 0.004
		var start: int = int(start_t * MIX_RATE)
		var length: int = int(rng.randf_range(0.002, 0.009) * MIX_RATE)
		var gain: float = rng.randf_range(0.25, 0.6) * (1.0 - start_t / (spread + 0.05)) * mix[2]
		var lp: float = 0.0
		var hp_prev: float = 0.0
		var tone: float = rng.randf_range(0.25, 0.6)
		for j: int in range(length):
			var idx: int = start + j
			if idx >= count:
				break
			var n2: float = rng.randf_range(-1.0, 1.0)
			lp += (n2 - lp) * tone
			var band: float = lp - hp_prev * 0.85
			hp_prev = lp
			var env2: float = sin(float(j) / float(length) * PI)
			out[idx] += band * env2 * gain

	# 4) Sürtünme: metalik/karbon sürtünme halkaları (uyumsuz kısmi tonlar) + bant gürültü.
	var scrape_len: int = int(minf(duration, 0.18 + 0.22 * s) * MIX_RATE)
	var partials: Array[float] = [rng.randf_range(1150.0, 1350.0), rng.randf_range(1900.0, 2250.0), rng.randf_range(3000.0, 3500.0)]
	var phases: Array[float] = [0.0, 0.0, 0.0]
	var n_lp: float = 0.0
	for i: int in range(mini(scrape_len, count)):
		var t3: float = float(i) / float(scrape_len)
		var env3: float = minf(float(i) / (0.004 * MIX_RATE), 1.0) * pow(1.0 - t3, 1.6)
		var ring: float = 0.0
		for k: int in range(3):
			phases[k] = fmod(phases[k] + partials[k] / MIX_RATE, 1.0)
			ring += sin(phases[k] * TAU) / float(k + 2)
		n_lp += (rng.randf_range(-1.0, 1.0) - n_lp) * 0.35
		out[i] += (ring * 0.35 + n_lp * 0.6) * env3 * mix[3] * (0.35 + 0.15 * s)

	# Son işlem: yumuşak doyum + ses düzeyi + kısa çıkış.
	var drive: float = mix[6]
	var volume: float = mix[5] * [0.55, 0.75, 0.95][int(s)]
	for i: int in range(count):
		var fade: float = minf(float(count - i) / (0.02 * MIX_RATE), 1.0)
		var x: float = out[i] * drive
		out[i] = x / (1.0 + absf(x)) * volume * fade
	return _to_wav(out, false)


# ==============================================================================
# DÖNGÜLER
# ==============================================================================
## Rüzgar: süzülmüş gürültü + yavaş "esinti" dalgalanması (4 sn döngü).
static func wind_loop() -> AudioStreamWAV:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 404
	var seconds: float = 4.0
	var count: int = int(seconds * MIX_RATE)
	var fade: int = int(0.4 * MIX_RATE)
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(count + fade)
	var lp1: float = 0.0
	var lp2: float = 0.0
	var lp_slow: float = 0.0
	for i: int in range(count + fade):
		var t: float = float(i) / MIX_RATE
		var n: float = rng.randf_range(-1.0, 1.0)
		lp1 += (n - lp1) * 0.22
		lp2 += (lp1 - lp2) * 0.22
		lp_slow += (n - lp_slow) * 0.03
		# 0.5 Hz ve 0.75 Hz esinti (4 sn'de tam tur → kesintisiz).
		var gust: float = 0.75 + 0.15 * sin(t * TAU * 0.5) + 0.10 * sin(t * TAU * 0.75 + 1.1)
		out[i] = (lp2 * 1.6 + lp_slow * 2.2) * gust * 0.55
	return _to_wav(_crossfade_loop(out, count, fade), true)


## Kerb titreşimi: hızlı, tok "trrrr" darbeleri (20 Hz). pitch_scale ile hız arttıkça sıklaşır.
static func kerb_loop() -> AudioStreamWAV:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 77
	var seconds: float = 1.0
	var count: int = int(seconds * MIX_RATE)
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(count)
	var pulses: int = 20
	var period: int = int(float(count) / float(pulses))
	for p: int in range(pulses):
		var base: int = p * period
		var f: float = rng.randf_range(70.0, 95.0)
		var phase: float = 0.0
		var nlp: float = 0.0
		for j: int in range(period):
			var t: float = float(j) / MIX_RATE
			phase = fmod(phase + f / MIX_RATE, 1.0)
			var env: float = minf(t / 0.001, 1.0) * exp(-t / 0.012)
			nlp += (rng.randf_range(-1.0, 1.0) - nlp) * 0.3
			out[base + j] = (sin(phase * TAU) * 0.85 + nlp * 0.5 * exp(-t / 0.004)) * env * 0.8
	return _to_wav(out, true)


## Çim: boğuk hışırtı (alçak geçiren gürültü, düzensiz genlik) + ara sıra tümsek darbesi. 2 sn döngü.
static func grass_loop() -> AudioStreamWAV:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 515
	var seconds: float = 2.0
	var count: int = int(seconds * MIX_RATE)
	var fade: int = int(0.25 * MIX_RATE)
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(count + fade)
	var lp1: float = 0.0
	var lp2: float = 0.0
	var amp: float = 0.6
	var amp_target: float = 0.6
	for i: int in range(count + fade):
		if i % 700 == 0:
			amp_target = rng.randf_range(0.35, 1.0)
		amp += (amp_target - amp) * 0.004
		var n: float = rng.randf_range(-1.0, 1.0)
		lp1 += (n - lp1) * 0.10
		lp2 += (lp1 - lp2) * 0.10
		out[i] = lp2 * 2.6 * amp
	# Tümsekler: düşük frekanslı kısa darbeler.
	for b: int in range(5):
		var start: int = rng.randi_range(0, count - 4000)
		var f: float = rng.randf_range(45.0, 70.0)
		for j: int in range(3500):
			var t: float = float(j) / MIX_RATE
			out[start + j] += sin(t * f * TAU) * exp(-t / 0.035) * 0.55
	return _to_wav(_crossfade_loop(out, count, fade), true)


## Lastik / fren: bant gürültü + titreşen cıyaklama tonu. 1 sn döngü.
static func brake_loop() -> AudioStreamWAV:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 2024
	var seconds: float = 1.0
	var count: int = int(seconds * MIX_RATE)
	var fade: int = int(0.15 * MIX_RATE)
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(count + fade)
	var phase: float = 0.0
	var lp: float = 0.0
	var prev: float = 0.0
	for i: int in range(count + fade):
		var t: float = float(i) / MIX_RATE
		var f: float = 1180.0 * (1.0 + 0.035 * sin(t * TAU * 9.0) + 0.02 * sin(t * TAU * 23.0))
		phase = fmod(phase + f / MIX_RATE, 1.0)
		var n: float = rng.randf_range(-1.0, 1.0)
		lp += (n - lp) * 0.45
		var band: float = lp - prev * 0.7
		prev = lp
		var squeal: float = sin(phase * TAU) * 0.30 + sin(phase * TAU * 2.0) * 0.08
		out[i] = (squeal + band * 0.45) * 0.6
	return _to_wav(_crossfade_loop(out, count, fade), true)


# ==============================================================================
# YARDIMCILAR
# ==============================================================================
## count + fade uzunluğundaki tamponun kuyruğunu başına çapraz geçişle karıştırır → count uzunlukta döngü.
static func _crossfade_loop(buffer: PackedFloat32Array, count: int, fade: int) -> PackedFloat32Array:
	var out: PackedFloat32Array = buffer.slice(0, count)
	for i: int in range(fade):
		var w: float = float(i) / float(fade)
		out[i] = buffer[i] * sqrt(w) + buffer[count + i] * sqrt(1.0 - w)
	return out


static func _to_wav(samples: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var data: PackedByteArray = PackedByteArray()
	data.resize(samples.size() * 2)
	for i: int in range(samples.size()):
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = int(MIX_RATE)
	wav.stereo = false
	wav.data = data
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = samples.size()
	return wav
