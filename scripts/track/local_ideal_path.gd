class_name LocalIdealPath
extends RefCounted
## F1 AutoRace PC — Aracın BULUNDUĞU noktadan ideal yol (kayan ufuk, manuel oyuncu).
##
## Global yarış çizgisi (RacingLine) tüm tur için bir kez hesaplanır; içte ya da dışta kalmış bir araç için
## "buradan en iyi yol" bilgisi vermez. Bu sınıf aynı en az eğrilik enerjisini (RacingLine._build ile aynı
## Gauss-Seidel güncellemesi, aynı ağırlıklar ve mu) önündeki POINTS noktalık açık uçlu bölümde çözer:
##   • ilk iki nokta SABİT: aracın konumu ve yönü (yanal hız / hız eğimiyle düz uzatma),
##   • son iki nokta SABİT: global yarış çizgisi (yol ufkun sonunda çizgiye katılır),
##   • aradakiler serbest, |n| <= max_lat · yarı genişlik; ilk SIDE_BLOCK_WINDOW metrede yan yana araç bandı.
## İçten gelen araç için "içte kal → apex → dışa aç", dıştan gelen için dış-iç-dış kendiliğinden çıkar.
## Hesap karelere bölünür: her tick sıcak başlangıçlı çözüme ITER_PER_TICK iterasyon eklenir (~0.3–0.6 ms).

const POINTS: int = 40                 # ~7 m ızgara → ~275 m ufuk (otomatik pilot 180 m ileri bakar)
const ITER_PER_TICK: int = 8
const ITER_RESET: int = 160            # ilk çözüm / büyük sapma
const RESET_ERROR_M: float = 2.5       # sabit başlangıç noktası eski çözümden bu kadar uzaksa daha çok iterasyon
const SIDE_BLOCK_WINDOW: float = 45.0

var _line: RacingLine = null
var _usable: float = 7.0
var _bound: float = 6.0
var _k0: int = -1                      # n[0]'ın global ızgara indeksi
var _n: PackedFloat32Array = PackedFloat32Array()   # metre, + sağ
var _d_car: float = 0.0
var _n_car: float = 0.0
var _slope: float = 0.0
var last_usec: int = 0                 # son güncellemenin süresi (ölçüm)


func setup(line: RacingLine, usable_half_width: float) -> void:
	_line = line
	_usable = usable_half_width
	_bound = RacingLine.max_lat * usable_half_width
	_n.resize(POINTS)
	_k0 = -1


func is_ready() -> bool:
	return _line != null and _k0 >= 0


## Aracın konumuna göre yolu kaydırır, uçları sabitler ve birkaç iterasyon çözer.
##   d_car: pist mesafesi, n_car: yanal konum (m), slope: dn/ds (yanal hız / hız), side_lo/hi: yan yana araç bandı (m).
func update(d_car: float, n_car: float, slope: float, side_lo: float, side_hi: float) -> void:
	if _line == null or _line.count < POINTS + 4:
		return
	var t0: int = Time.get_ticks_usec()
	var cnt: int = _line.count
	var sp: float = _line.spacing
	var k0: int = (int(floor(d_car / sp)) + 1) % cnt
	var iterations: int = ITER_PER_TICK
	if _k0 < 0:
		for i: int in range(POINTS):
			_n[i] = _line.lats[(k0 + i) % cnt] * _usable
		iterations = ITER_RESET
	elif k0 != _k0:
		# İleri kaydır (araç ilerledi); yeni uç noktaları global çizgiden.
		var shift: int = (k0 - _k0 + cnt) % cnt
		if shift >= POINTS:
			for i: int in range(POINTS):
				_n[i] = _line.lats[(k0 + i) % cnt] * _usable
			iterations = ITER_RESET
		else:
			for i: int in range(POINTS):
				var src: int = i + shift
				_n[i] = _n[src] if src < POINTS else _line.lats[(k0 + i) % cnt] * _usable
	_k0 = k0
	_d_car = d_car
	_n_car = n_car
	_slope = slope
	# Sabit uçlar: araç konumu + yönü (ızgara noktalarına düz uzatma), sonda global çizgi.
	var a: float = fposmod(float(k0) * sp - d_car, _line.total_length)
	var first: float = clampf(n_car + slope * a, -_bound, _bound)
	var second: float = clampf(n_car + slope * (a + sp), -_bound, _bound)
	if absf(_n[0] - first) > RESET_ERROR_M or absf(_n[1] - second) > RESET_ERROR_M:
		iterations = maxi(iterations, 40)
	_n[0] = first
	_n[1] = second
	_n[POINTS - 2] = _line.lats[(k0 + POINTS - 2) % cnt] * _usable
	_n[POINTS - 1] = _line.lats[(k0 + POINTS - 1) % cnt] * _usable
	_solve(iterations, side_lo, side_hi, a)
	last_usec = Time.get_ticks_usec() - t0


func _solve(iterations: int, side_lo: float, side_hi: float, a: float) -> void:
	var cnt: int = _line.count
	var sp: float = _line.spacing
	var lambda_: float = RacingLine.mu * sp * sp
	var cx: PackedFloat32Array = _line.geo_cx
	var cz: PackedFloat32Array = _line.geo_cz
	var rx: PackedFloat32Array = _line.geo_rx
	var rz: PackedFloat32Array = _line.geo_rz
	var gw: PackedFloat32Array = _line.geo_w
	var lo_band: float = maxf(side_lo, -_bound)
	var hi_band: float = minf(side_hi, _bound)
	var band_ok: bool = lo_band < hi_band
	var band_points: int = int(ceil(maxf(SIDE_BLOCK_WINDOW - a, 0.0) / sp))
	for _it: int in range(iterations):
		for i: int in range(2, POINTS - 2):
			var g: int = (_k0 + i) % cnt
			var gm2: int = (g - 2 + cnt) % cnt
			var gm1: int = (g - 1 + cnt) % cnt
			var gp1: int = (g + 1) % cnt
			var gp2: int = (g + 2) % cnt
			var x_m2: float = cx[gm2] + rx[gm2] * _n[i - 2]
			var z_m2: float = cz[gm2] + rz[gm2] * _n[i - 2]
			var x_m1: float = cx[gm1] + rx[gm1] * _n[i - 1]
			var z_m1: float = cz[gm1] + rz[gm1] * _n[i - 1]
			var x_p1: float = cx[gp1] + rx[gp1] * _n[i + 1]
			var z_p1: float = cz[gp1] + rz[gp1] * _n[i + 1]
			var x_p2: float = cx[gp2] + rx[gp2] * _n[i + 2]
			var z_p2: float = cz[gp2] + rz[gp2] * _n[i + 2]
			var w_m: float = gw[gm1]
			var w_i: float = gw[g]
			var w_p: float = gw[gp1]
			var big_w: float = w_m + 4.0 * w_i + w_p
			var px: float = (2.0 * w_i * (x_m1 + x_p1) - w_m * (x_m2 - 2.0 * x_m1) - w_p * (x_p2 - 2.0 * x_p1)) / big_w
			var pz: float = (2.0 * w_i * (z_m1 + z_p1) - w_m * (z_m2 - 2.0 * z_m1) - w_p * (z_p2 - 2.0 * z_p1)) / big_w
			var n_curv: float = (px - cx[g]) * rx[g] + (pz - cz[g]) * rz[g]
			var best: float = (big_w * n_curv + lambda_ * (_n[i - 1] + _n[i + 1])) / (big_w + 2.0 * lambda_)
			var v: float = clampf(_n[i] + RacingLine.RELAXATION * (best - _n[i]), -_bound, _bound)
			if band_ok and i <= band_points:
				v = clampf(v, lo_band, hi_band)
			_n[i] = v


## Mesafedeki yerel ideal yanal konum (metre). Aracın önü: araçtan ilk ızgara noktasına düz; ufuk ötesi: global çizgi.
func get_lat_m(dist: float) -> float:
	if not is_ready():
		return 0.0
	var sp: float = _line.spacing
	var rel: float = fposmod(dist - float(_k0) * sp + sp * 0.5, _line.total_length) - sp * 0.5
	if rel < 0.0:
		var to_first: float = fposmod(float(_k0) * sp - _d_car, _line.total_length)
		return _n_car + _slope * maxf(to_first + rel, 0.0)
	var f: float = rel / sp
	var i0: int = int(floor(f))
	if i0 >= POINTS - 1:
		return _line.get_lat_at(dist) * _usable
	var t: float = f - float(i0)
	# Catmull-Rom (uçlarda doğrusal komşu).
	var p0: float = _n[maxi(i0 - 1, 0)]
	var p1: float = _n[i0]
	var p2: float = _n[i0 + 1]
	var p3: float = _n[mini(i0 + 2, POINTS - 1)]
	var t2: float = t * t
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t2 * t)
