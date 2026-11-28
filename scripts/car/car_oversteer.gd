class_name CarOversteer
extends RefCounted
## F1 AutoRace PC — Savrulma (oversteer) fiziği, Adım 2.
##
## Pist modeli raya bağlı olduğu için savrulma ayrı bir "gövde açısı" durumu olarak tutulur:
##   slip      : gövdenin hareket yönüne göre açısı (rad, + = burun sola). Görselde gövdeyi döndürür.
##   slip_rate : açının değişim hızı (rad/sn).
## Arka lastikler tutuşu kaybedince slip_rate'e itki gelir; otomatik karşı direksiyon (sönümlü yay)
## gövdeyi geri toplar. Açı spin eşiğini aşarsa tam spin: araç 360° döner, sert yavaşlar, dışa kayar,
## sonra yarışa devam eder (yarış dışı kalmaz).
##
## Tetikleyiciler (yalnızca pist üstünde, hız > MIN_SPEED):
##   1) Limitte sert direksiyon: tutuş kullanımı > SNAP_USAGE iken yol eğriliğinin ani değişimi (yanal sarsıntı).
##   2) Çim / kerb: virajda çimde sürekli, limitte kerb'de küçük itki ("arka tekerle çime / kerb'e girme").
##   3) Temas: yan yana temasın başladığı an.
##   4) AI hatası: limitte, beceriye bağlı küçük olasılık (Çaylak sık, Elit nadir). Deterministik RNG.
##   GP'de aşınmış lastik (sağlık < WORN_HEALTH) itkileri büyütür, spin eşiğini düşürür.
## risk_scale (F1Car her tick verir): manuel oyuncu 1.0, otomatik yarış çizgisi AUTO_LINE_RISK, AI 1.0.
## Mod (Ayarlar → "Savrulma"): 0 Kapalı, 1 Hafif, 2 Gerçekçi — tüm araçlar için aynı.

enum Mode { OFF, LIGHT, REALISTIC }
const MODE_NAMES: Array[String] = ["Kapalı", "Hafif", "Gerçekçi"]

## Yarış başında RaceManager ayardan kurar (test sahneleri varsayılanı kullanır).
static var mode: int = Mode.LIGHT

# Mod başına değerler: [Kapalı, Hafif, Gerçekçi]
const IMPULSE_SCALE: Array[float] = [0.0, 0.65, 0.85]
## Otomatik karşı direksiyon: geri çağırma sertliği (1/sn²) ve sönüm oranı.
const RECOVERY_K: Array[float] = [0.0, 30.0, 18.0]
const RECOVERY_ZETA: Array[float] = [1.0, 0.95, 0.70]
## Bu açıyı aşan kayma tam spine döner (rad). Hafif ~32°, Gerçekçi ~26°.
const SPIN_THRESHOLD: Array[float] = [INF, 0.56, 0.45]
## Spin sırasındaki yavaşlama (m/sn²).
const SPIN_DECEL: Array[float] = [0.0, 15.0, 19.0]

const MIN_SPEED: float = 25.0                 # m/sn (~90 km/s) altında savrulma tetiklenmez
const SNAP_USAGE: float = 0.90                # tutuş kullanımı (yanal ivme / sınır) bu oranın üstünde
const SNAP_JERK: float = 55.0                 # m/sn³ — bu yanal sarsıntının üstü itki üretir
## İtki oranı (rad/sn²) / (m/sn³): eski tick başı 0.012 itkinin 0.05 sn adımdaki karşılığı (0.012 / 0.05).
static var snap_gain_rate: float = 0.18
## Sarsıntı süzgeç süresi (sn).
const JERK_FILTER_TIME: float = 0.05
const SNAP_MAX_IMPULSE: float = 1.4           # rad/sn, tek tick'te en fazla
const GRASS_RATE: float = 1.6                 # rad/sn² (virajda çimde, yanal ivme 15 m/sn² iken)
const GRASS_ENTRY_IMPULSE: float = 0.35       # rad/sn, çime giriş anı
const KERB_RATE: float = 0.55                 # rad/sn² (limitte kerb'de)
## Atak: limitte erken gaz arkayı kaydırır (güç savrulması). Kullanım bu oranın üstünde ve gaz > %30 iken,
## oran × (kullanım fazlası) × gaz (rad/sn²).
static var attack_power_usage: float = 0.80
static var attack_power_rate: float = 3.0
const CONTACT_IMPULSE: float = 0.55           # rad/sn (temas başlangıcı, 60 m/sn'de)
const AI_MISTAKE_ROOKIE: float = 0.03         # 1/sn, limite yakınken (Çaylak)
const AI_MISTAKE_ELITE: float = 0.004         # 1/sn, limite yakınken (Elit)
const AI_MISTAKE_IMPULSE: float = 2.2         # rad/sn (0.5–1.0 kat rastgele)
const AI_BIG_MISTAKE_CHANCE: float = 0.15     # hatanın büyük (×2) olma olasılığı — Gerçekçi modda spine dönebilir
const AI_MISTAKE_USAGE: float = 0.72         # AI hatası bu tutuş kullanımının üstünde (Çaylak ~0.81, Elit ~0.94)
const AUTO_LINE_RISK: float = 0.2             # otomatik yarış çizgisinde itki çarpanı
const WORN_HEALTH: float = 40.0               # % lastik sağlığı
static var slide_decel: float = 32.0           # m/sn² · |sin(slip)| — kayarken hız kaybı (16 → 32, 2026-11-28: kayma başı ~10 → ~19 km/s)
const SPIN_RATE: float = 5.0                  # rad/sn spin başlangıç dönüş hızı
const SPIN_MIN_RATE: float = 2.6              # rad/sn spin sonuna doğru
const SPIN_EXIT_SPEED: float = 13.0           # m/sn — spin bu hızın altına inmez
const SPIN_DRIFT: float = 0.10                # dışa kayma = hız × bu (m/sn), en fazla SPIN_DRIFT_MAX
const SPIN_DRIFT_MAX: float = 6.0
const SLIDE_EVENT_ANGLE: float = 0.12         # rad (~7°) — sayılan "savrulma" olayı

var slip: float = 0.0
var slip_rate: float = 0.0
var is_spinning: bool = false
## Bu tick'te dışarıdan okunacak ek hız kaybı (m/sn²) ve spin dışa kayma hızı (m/sn, sağ = +).
var extra_decel: float = 0.0
var spin_drift: float = 0.0
## İstatistik (test / HUD): savrulma (>7°) ve tam spin sayıları.
var slide_events: int = 0
var spin_count: int = 0
## Spin başladığında true olur; okuyan (RaceManager) sıfırlar.
var spin_started_flag: bool = false

var _spin_dir: float = 0.0
var _spin_turned: float = 0.0
var _prev_kappa: float = 0.0
var _jerk_f: float = 0.0
var _prev_surface: int = 0
var _was_in_contact: bool = false
var _in_slide_event: bool = false
var _has_prev: bool = false
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(seed_value: int = 1) -> void:
	_rng.seed = seed_value


static func get_mode_name(value: int) -> String:
	return MODE_NAMES[clampi(value, 0, MODE_NAMES.size() - 1)]


func reset() -> void:
	slip = 0.0
	slip_rate = 0.0
	is_spinning = false
	extra_decel = 0.0
	spin_drift = 0.0
	_spin_dir = 0.0
	_spin_turned = 0.0
	_has_prev = false
	_jerk_f = 0.0
	_in_slide_event = false


## Bir fizik tick'i. usage: yanal ivme / lastik sınırı (0..1+), risk_scale: sürücü türü çarpanı,
## mistake_rate: AI hata olasılığı (1/sn, oyuncu 0), tire_health: GP lastik sağlığı (%; GP dışı 100).
## allow_snap: limitte sert direksiyon tetikleyicisi (yalnızca oyuncu; AI direksiyonu yumuşak, hatası mistake_rate ile).
func step(car: F1Car, dt: float, usage: float, risk_scale: float, mistake_rate: float, tire_health: float, allow_snap: bool = false) -> void:
	extra_decel = 0.0
	spin_drift = 0.0
	var m: int = clampi(mode, 0, 2)
	var speed: float = car.current_speed
	# Lastiğin yargıladığı (yön modelinde GERÇEK) yol eğriliği.
	var kappa: float = car.physics.grip_curvature(car)
	var on_track: bool = car.race_started and not car.is_out_of_play() and not car.has_finished

	if m == Mode.OFF or not on_track:
		# Kapalı / pit / bitiş: açı yumuşakça sıfırlanır.
		is_spinning = false
		slip = move_toward(slip, 0.0, 1.5 * dt)
		slip_rate = 0.0
		_prev_kappa = kappa
		_prev_surface = car.surface
		_was_in_contact = car.is_in_contact
		_has_prev = true
		return

	if is_spinning:
		_step_spin(car, dt, m)
	else:
		var scale: float = IMPULSE_SCALE[m] * risk_scale
		var threshold: float = SPIN_THRESHOLD[m]
		if tire_health < WORN_HEALTH:
			var worn: float = clampf((WORN_HEALTH - tire_health) / WORN_HEALTH, 0.0, 1.0)
			scale *= 1.0 + worn * 0.8
			threshold *= 1.0 - worn * 0.15
		var corner_sign: float = signf(kappa)
		var lat_accel: float = speed * speed * absf(kappa)
		if speed > MIN_SPEED and scale > 0.0 and _has_prev:
			# 1) Limitte sert direksiyon: yol eğriliğinin ani değişimi → arka kopar, burun yeni yöne döner.
			if allow_snap and usage > SNAP_USAGE:
				# Sarsıntı kısa süzgeçten geçer ve itki bir ORAN olarak dt ile uygulanır → fizik adımından bağımsız
				# (eskiden her tick sabit itki eklenirdi: 60 Hz'de 20 Hz'e göre 3 kat savrulma).
				var jerk_raw: float = (kappa - _prev_kappa) / maxf(dt, 0.0001) * speed * speed
				_jerk_f = lerpf(_jerk_f, jerk_raw, 1.0 - exp(-dt / JERK_FILTER_TIME))
				var over: float = absf(_jerk_f) - SNAP_JERK
				if over > 0.0:
					var usage_factor: float = clampf((usage - SNAP_USAGE) / (1.0 - SNAP_USAGE), 0.0, 1.5)
					slip_rate += signf(_jerk_f) * minf(over * snap_gain_rate * usage_factor, SNAP_MAX_IMPULSE / 0.05) * scale * dt
			# 2) Çim / kerb.
			if car.surface == CarPhysics.Surface.GRASS:
				if _prev_surface != CarPhysics.Surface.GRASS and corner_sign != 0.0:
					slip_rate += corner_sign * GRASS_ENTRY_IMPULSE * scale
				if lat_accel > 6.0 and corner_sign != 0.0:
					slip_rate += corner_sign * GRASS_RATE * clampf(lat_accel / 15.0, 0.0, 1.5) * scale * dt
			elif car.surface == CarPhysics.Surface.KERB and usage > SNAP_USAGE and corner_sign != 0.0:
				slip_rate += corner_sign * KERB_RATE * scale * dt
			# 3) Temas başlangıcı.
			if car.is_in_contact and not _was_in_contact:
				var side: float = -1.0 if _rng.randf() < 0.5 else 1.0
				slip_rate += side * CONTACT_IMPULSE * clampf(speed / 60.0, 0.3, 1.3) * _rng.randf_range(0.5, 1.0) * IMPULSE_SCALE[m]
			# 5) Atak: limitte erken gaz → arka kayar (burun içe döner), kerb itkisiyle aynı yönde.
			if car.attack_active and car.controls.throttle > 0.3 and usage > attack_power_usage and corner_sign != 0.0:
				var over_use: float = clampf((usage - attack_power_usage) / (1.0 - attack_power_usage), 0.0, 1.5)
				slip_rate += corner_sign * attack_power_rate * over_use * car.controls.throttle * scale * dt
			# 4) AI hatası (limitte).
			if mistake_rate > 0.0 and usage > AI_MISTAKE_USAGE and corner_sign != 0.0:
				if _rng.randf() < mistake_rate * dt:
					var size: float = 2.0 if _rng.randf() < AI_BIG_MISTAKE_CHANCE else 1.0
					# AI hatası Hafif modda da görünür kalsın: mod çarpanı en az 0.85.
					slip_rate += corner_sign * AI_MISTAKE_IMPULSE * size * _rng.randf_range(0.5, 1.0) * maxf(scale, 0.85 * risk_scale)

		# Otomatik karşı direksiyon: sönümlü yay. Açı eşiğe yaklaştıkça arka tutuşu azalır (geri çağırma zayıflar).
		var k: float = RECOVERY_K[m]
		var weaken: float = 1.0 - smoothstep(threshold * 0.55, threshold, absf(slip))
		var accel: float = -k * weaken * slip - 2.0 * RECOVERY_ZETA[m] * sqrt(k) * slip_rate
		slip_rate += accel * dt
		slip += slip_rate * dt
		extra_decel = slide_decel * absf(sin(slip))
		if absf(slip) > SLIDE_EVENT_ANGLE:
			if not _in_slide_event:
				_in_slide_event = true
				slide_events += 1
		elif absf(slip) < SLIDE_EVENT_ANGLE * 0.5:
			_in_slide_event = false
		if absf(slip) >= threshold:
			_start_spin()

	_prev_kappa = kappa
	_prev_surface = car.surface
	_was_in_contact = car.is_in_contact
	_has_prev = true


func _start_spin() -> void:
	is_spinning = true
	spin_count += 1
	spin_started_flag = true
	_spin_dir = signf(slip) if slip != 0.0 else 1.0
	_spin_turned = 0.0
	slip_rate = _spin_dir * maxf(absf(slip_rate), SPIN_RATE)


func _step_spin(car: F1Car, dt: float, m: int) -> void:
	# Dönüş hızı spin boyunca azalır; tam tur (slip 2π'ye ulaşınca) biter, açı 0'a sarılır (görsel sıçrama yok).
	var rate: float = maxf(absf(slip_rate) - 1.4 * dt, SPIN_MIN_RATE)
	slip_rate = _spin_dir * rate
	slip += slip_rate * dt
	_spin_turned += rate * dt
	if car.current_speed > SPIN_EXIT_SPEED:
		extra_decel = SPIN_DECEL[m]
	# Dışa kayma: virajın dışına (sola dönüşte sağa); düzlükte dönüş yönünün tersine.
	var k_now: float = car.physics.grip_curvature(car)
	var outward: float = -signf(k_now) if k_now != 0.0 else -_spin_dir
	spin_drift = outward * minf(car.current_speed * SPIN_DRIFT, SPIN_DRIFT_MAX)
	if absf(slip) >= TAU:
		slip -= _spin_dir * TAU
		is_spinning = false
		slip_rate = slip_rate * 0.25
		_in_slide_event = false
