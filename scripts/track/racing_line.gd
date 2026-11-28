class_name RacingLine
extends RefCounted
## F1 AutoRace PC — Pist başına bir kez hesaplanan yarış çizgisi (AI için, turn-physics).
##
## Yeni dönüş fiziğinde viraj limit hızı v = sqrt(mu·g·R): yay yarıçapı büyüdükçe hız artar, ama
## her yatay hareketin de hız bedeli vardır (k · v_yatay²). En iyi çizgi bu ikisinin dengesidir:
##     E = Σ w(i) · |P(i-1) - 2·P(i) + P(i+1)|²   +   λ · Σ (n(i+1) - n(i))²
##         └─ ağırlıklı eğrilik² (yalnızca hız sınırlayan virajlarda önemli)   └─ yatay hareket cezası
##   P(i) = merkez(i) + sağ(i) · n(i),   w(i): virajın hızı ne kadar sınırladığı (tam gaz kıvrımda ~0)
##   λ = MU · h²  (h: örnek aralığı; böylece sonuç kademeden bağımsız aynı sürekli enerjiyi çözer)
## Diğer noktalar sabitken n(i) için kapalı çözüm (Gauss-Seidel + aşırı gevşetme):
##   A = P(i-2) - 2·P(i-1),  B = P(i-1) + P(i+1),  C = P(i+2) - 2·P(i+1)
##   P* = (2·w(i)·B - w(i-1)·A - w(i+1)·C) / W,   W = w(i-1) + 4·w(i) + w(i+1)
##   n* = (P* - merkez) · sağ ;   n = (W · n* + λ · (n(i-1) + n(i+1))) / (W + 2λ),  |n| <= max_lat
## Yakınsamayı hızlandırmak için kabadan inceye 4 kademe (≈56 / 28 / 14 / 7 m) çözülür.
## Sonuç deterministiktir ve pist kimliğine göre önbelleğe alınır (yarış başına ~0.1–0.3 sn, bir kez).

## Çizginin kullanabileceği azami normalize yatay konum (asfalt sınırı 1.0; kayma payı bırakılır).
static var max_lat: float = 0.85
## Kademe: [örnek aralığı (m), iterasyon sayısı]
const LEVELS: Array[Vector2] = [Vector2(56.0, 400.0), Vector2(28.0, 300.0), Vector2(14.0, 200.0), Vector2(7.0, 120.0)]
## Aşırı gevşetme katsayısı (1 = düz Gauss-Seidel).
const RELAXATION: float = 1.4
## Yatay hareket cezası (sürekli enerji katsayısı, 1/m²). Büyük = daha düz, daha az savrulan çizgi.
static var mu: float = 0.0005
## Tam gaz alınan kıvrımlarda eğrilik ağırlığının tabanı (çizgi yine de pürüzsüz kalsın).
static var weight_floor: float = 1.0
## Çizgi ara değerlemesi: true Catmull-Rom (pürüzsüz), false doğrusal (eski; karşılaştırma için).
static var smooth_interpolation: bool = true

static var _cache: Dictionary = {}

var lats: PackedFloat32Array = PackedFloat32Array()   # normalize, örnek başına
var spacing: float = 7.0
var count: int = 0
var total_length: float = 0.0
## Son kademenin geometrisi (yerel ideal yol çözücüsü — LocalIdealPath — aynı ızgarayı kullanır).
var geo_cx: PackedFloat32Array = PackedFloat32Array()
var geo_cz: PackedFloat32Array = PackedFloat32Array()
var geo_rx: PackedFloat32Array = PackedFloat32Array()
var geo_rz: PackedFloat32Array = PackedFloat32Array()
var geo_w: PackedFloat32Array = PackedFloat32Array()


static func get_for(spline: TrackSpline) -> RacingLine:
	var key: String = "%s_%d_%.2f_%.5f_%.3f_%.3f_%.2f" % [spline.track_id, spline.get_sample_count(), spline.track_width, mu, weight_floor, TrackSpline.corner_tension, max_lat]
	if _cache.has(key):
		return _cache[key]
	var line: RacingLine = RacingLine.new()
	line._build(spline)
	_cache[key] = line
	return line


## Mesafedeki çizgi konumu (normalize lat).
func get_lat_at(dist: float) -> float:
	if count == 0:
		return 0.0
	var f: float = fposmod(dist, total_length) / spacing
	var i0: int = int(floor(f)) % count
	var t: float = f - floor(f)
	if not smooth_interpolation:
		return lerpf(lats[i0], lats[(i0 + 1) % count], t)
	# Catmull-Rom: eğim örnek noktalarında sürekli (doğrusal ara değerleme her 7 m'de köşe yapar →
	# otomatik pilotun yol eğriliğinde sahte sıçramalar ve erken fren).
	var p0: float = lats[(i0 - 1 + count) % count]
	var p1: float = lats[i0]
	var p2: float = lats[(i0 + 1) % count]
	var p3: float = lats[(i0 + 2) % count]
	var t2: float = t * t
	var t3: float = t2 * t
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)


## Çizginin eğimi: d(lat)/ds (normalize / metre). AI ileri besleme (feed-forward) için.
func get_slope_at(dist: float) -> float:
	return (get_lat_at(dist + spacing) - get_lat_at(dist - spacing)) / (2.0 * spacing)


## Eğrilik ağırlığı: virajın hızı ne kadar sınırladığı. Pistin referans viraj hız faktörü
## (1 = tam gaz, 0.4 = en yavaş firkete) → w = (1/faktör)² - 1, [taban, 1] aralığında.
static func _corner_weight(spline: TrackSpline, dist: float) -> float:
	var factor: float = maxf(spline.get_corner_speed_factor_at(dist), 0.05)
	return clampf(1.0 / (factor * factor) - 1.0, weight_floor, 1.0)


func _build(spline: TrackSpline) -> void:
	total_length = spline.get_total_length()
	var usable: float = spline.get_usable_half_width()
	var bound: float = max_lat * usable
	var previous: PackedFloat32Array = PackedFloat32Array()
	var previous_spacing: float = 0.0
	for level: Vector2 in LEVELS:
		var n_count: int = maxi(16, int(round(total_length / level.x)))
		var step: float = total_length / float(n_count)
		var lambda_: float = mu * step * step
		# Bu kademenin merkez / sağ vektörleri (x, z) ve ağırlıkları — düz diziler (hızlı).
		var cx: PackedFloat32Array = PackedFloat32Array()
		var cz: PackedFloat32Array = PackedFloat32Array()
		var rx: PackedFloat32Array = PackedFloat32Array()
		var rz: PackedFloat32Array = PackedFloat32Array()
		var w: PackedFloat32Array = PackedFloat32Array()
		var n: PackedFloat32Array = PackedFloat32Array()
		cx.resize(n_count)
		cz.resize(n_count)
		rx.resize(n_count)
		rz.resize(n_count)
		w.resize(n_count)
		n.resize(n_count)
		for i: int in range(n_count):
			var d: float = float(i) * step
			var c: Vector3 = spline.get_lateral_point(d, 0.0)
			var r: Vector3 = spline.get_lateral_point(d, 1.0) - c
			cx[i] = c.x
			cz[i] = c.z
			rx[i] = r.x
			rz[i] = r.z
			w[i] = _corner_weight(spline, d)
			# Önceki (kaba) kademeden başlangıç değeri.
			if previous.size() > 0:
				var pf: float = d / previous_spacing
				var p0: int = int(floor(pf)) % previous.size()
				n[i] = lerpf(previous[p0], previous[(p0 + 1) % previous.size()], pf - floor(pf))
		for _iteration: int in range(int(level.y)):
			for i: int in range(n_count):
				var im2: int = (i - 2 + n_count) % n_count
				var im1: int = (i - 1 + n_count) % n_count
				var ip1: int = (i + 1) % n_count
				var ip2: int = (i + 2) % n_count
				var x_m2: float = cx[im2] + rx[im2] * n[im2]
				var z_m2: float = cz[im2] + rz[im2] * n[im2]
				var x_m1: float = cx[im1] + rx[im1] * n[im1]
				var z_m1: float = cz[im1] + rz[im1] * n[im1]
				var x_p1: float = cx[ip1] + rx[ip1] * n[ip1]
				var z_p1: float = cz[ip1] + rz[ip1] * n[ip1]
				var x_p2: float = cx[ip2] + rx[ip2] * n[ip2]
				var z_p2: float = cz[ip2] + rz[ip2] * n[ip2]
				var w_m: float = w[im1]
				var w_i: float = w[i]
				var w_p: float = w[ip1]
				var big_w: float = w_m + 4.0 * w_i + w_p
				var px: float = (2.0 * w_i * (x_m1 + x_p1) - w_m * (x_m2 - 2.0 * x_m1) - w_p * (x_p2 - 2.0 * x_p1)) / big_w
				var pz: float = (2.0 * w_i * (z_m1 + z_p1) - w_m * (z_m2 - 2.0 * z_m1) - w_p * (z_p2 - 2.0 * z_p1)) / big_w
				var n_curv: float = (px - cx[i]) * rx[i] + (pz - cz[i]) * rz[i]
				var best: float = (big_w * n_curv + lambda_ * (n[im1] + n[ip1])) / (big_w + 2.0 * lambda_)
				n[i] = clampf(n[i] + RELAXATION * (best - n[i]), -bound, bound)
		previous = n
		geo_cx = cx
		geo_cz = cz
		geo_rx = rx
		geo_rz = rz
		geo_w = w
		previous_spacing = step

	# Son kademe (≈7 m) → normalize lat.
	count = previous.size()
	spacing = previous_spacing
	lats.resize(count)
	for i: int in range(count):
		lats[i] = previous[i] / usable
