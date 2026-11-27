class_name TrackSpline
extends RefCounted
## F1 AutoRace PC — Pist yarış çizgisi ve viraj analiz motoru.
##
## 2D kontrol noktalarından (waypoints) kapalı Catmull-Rom eğrisi üretir, eğriyi tam olarak
## `length_meters` uzunluğuna ölçekler (1 Godot birimi = 1 metre) ve pist boyunca sabit aralıklı
## örnek tablosunu (konum, yön, eğrilik, viraj hız faktörü, fren bölgesi, sektör) önceden hesaplar.
##
## Koordinat kuralı: 2D waypoint (x, y) -> 3D (x, 0, y). Pist düz zemindedir (Y yukarı).
## "Sağ" vektörü = forward × UP. lateral_norm: -1.0 sol kenar, 0.0 merkez, +1.0 sağ kenar.

# ==============================================================================
# AYARLAR
# ==============================================================================
## Hedef örnekleme aralığı (metre). Gerçek aralık, uzunluğu tam bölecek şekilde ayarlanır.
const SAMPLE_SPACING: float = 7.0
## Curve3D bake aralığı (metre).
const BAKE_INTERVAL: float = 2.0
## Catmull-Rom tutamak gerginliği. Tutamaklar kirişe orantılıdır (döngü oluşmaz).
## 0.55: düzlükler daha düz, virajlar daha keskin (F1 karakteri; 25 pistte 8–21 fren bölgesi).
const CATMULL_ROM_TENSION: float = 0.55
## Eğrilik ölçümünde her iki yöne bakılan mesafe (metre).
const CURVATURE_WINDOW: float = 14.0
## Eğrilik normalizasyonu: bu yarıçaptan büyük = düzlük, bu yarıçaptan küçük = en keskin viraj.
const STRAIGHT_RADIUS: float = 900.0
const SHARP_RADIUS: float = 28.0

## Referans araç fiziği (yalnızca pist analizinde kullanılır; gerçek araç fiziği Aşama 3'te).
const REFERENCE_TOP_SPEED: float = 90.0          # m/sn (~324 km/sa)
const REFERENCE_LATERAL_ACCEL: float = 38.0      # m/sn² (arcade F1 yanal tutuş)
const REFERENCE_BRAKE_DECEL: float = 40.0        # m/sn² (arcade F1 frenleme)
const MIN_CORNER_SPEED_FACTOR: float = 0.40      # en keskin viraj hız faktörü (0.38–0.55 aralığı)
const BRAKING_LOOKAHEAD: float = 240.0           # fren bölgesi için ileri bakış (metre)
const BRAKING_TRIGGER_DELTA: float = 0.05        # bu kadar yavaşlama gerekiyorsa fren bölgesi

const DEFAULT_TRACK_WIDTH: float = 16.0
const DEFAULT_LATERAL_MARGIN: float = 1.2
## Araç merkezinin pist kenarına olan payı (araç yarı genişliği 1.0 m). lateral ±1.0'da
## dış tekerlek bordüre basar; böylece |lateral| > 0.92 bordür bölgesine karşılık gelir.
const CAR_TRACK_MARGIN: float = 0.6

## Pit yolu geometrisi (ana pistin sağında, paralel).
const PIT_LANE_GAP: float = 7.0       # pist kenarı ile pit yolu arasındaki boşluk (pit duvarı burada)
const PIT_LANE_WIDTH: float = 11.0
const PIT_RAMP_LENGTH: float = 150.0  # pit giriş/çıkış geçiş rampası uzunluğu

## Mekânsal arama ızgarası hücre boyutu (metre).
const GRID_CELL_SIZE: float = 50.0

# --- turn-physics: yüzey (asfalt / kerb / çim) ve pist sınırı ---
# Yatay konum normalize: 0 = pist ortası, ±1.0 = araç merkezi kullanılabilir yarı genişlikte
# (yarı genişlik - CAR_TRACK_MARGIN). Bu noktada aracın dış tekerleri beyaz çizginin hemen dışındadır.
const FINE_SPACING: float = 1.0                  # fizik için pürüzsüz (kübik) örnek aralığı (m)
const KERB_CURVATURE_THRESHOLD: float = 0.12     # bu normalize eğrilikten keskin örneklerde kerb var
const KERB_DILATE_SAMPLES: int = 3               # kerb viraj giriş/çıkışına bu kadar örnek uzar
const DEFAULT_KERB_WIDTH_NORM: float = 0.15      # kerb bandı: |lat| 1.0 .. 1.15
const CAR_HALF_WIDTH: float = 1.0                # araç yarı genişliği (m) — görsel kerb genişliği hesabı
const STREET_RUNOFF: float = 3.0                 # sokak pisti: kerb ile bariyer arası (m)
const CIRCUIT_RUNOFF: float = 9.0                # kalıcı pist: kerb ile bariyer arası çim (m)
const STREET_WIDTH_LIMIT: float = 15.5           # bu genişlik ve altı sokak pisti sayılır
const BARRIER_CLEARANCE: float = 0.3             # araç kenarı ile bariyer arasında kalan pay (m)

# ==============================================================================
# VERİ
# ==============================================================================
var track_id: String = ""
var track_width: float = DEFAULT_TRACK_WIDTH
var curve: Curve3D = null
## Önceden hesaplanmış örnek tablosu. Her eleman:
## distance, ratio, position, forward, right, up, curvature, corner_speed_factor,
## speed_limit_factor, is_braking_zone, sector, turn_direction (+1 sağ, -1 sol, 0 düz)
var samples: Array[Dictionary] = []

var _is_valid: bool = false
var _total_length: float = 0.0
var _spacing: float = SAMPLE_SPACING
var _sample_count: int = 0
var _pit_entry_ratio: float = 0.92
var _pit_exit_ratio: float = 0.06
var _card_gate_ratios: Array[float] = []
var _bounds: Rect2 = Rect2()

# Hızlı erişim için paketlenmiş diziler (her karede çok sayıda araç sorgulayacak).
var _positions: PackedVector3Array = PackedVector3Array()
var _forwards: PackedVector3Array = PackedVector3Array()
var _rights: PackedVector3Array = PackedVector3Array()
var _curvatures: PackedFloat32Array = PackedFloat32Array()
var _kappas: PackedFloat32Array = PackedFloat32Array()
var _speed_factors: PackedFloat32Array = PackedFloat32Array()
var _limit_factors: PackedFloat32Array = PackedFloat32Array()
var _braking: PackedByteArray = PackedByteArray()
var _turn_dirs: PackedInt32Array = PackedInt32Array()

# turn-physics: kerb haritası (örnek başına 1 = kerb var) ve fizik için 1 m'lik kübik örnekler.
# Görsel 7 m'lik doğrusal örnekleri kullanır; üç noktadan çember hesabı ise pürüzsüz eğri ister
# (doğrusal parçalı yolda üç nokta aynı doğruya düşüp yarıçap titrer).
var kerb_width_norm: float = DEFAULT_KERB_WIDTH_NORM
var kerbs_on_straights: bool = false
var _kerb_flags: PackedByteArray = PackedByteArray()
var _fine_positions: PackedVector3Array = PackedVector3Array()
var _fine_rights: PackedVector3Array = PackedVector3Array()
var _fine_count: int = 0
var _fine_spacing: float = FINE_SPACING
var _limit_lat_default: float = 2.0
var _limit_lat_pit: float = 1.3

## Vector2i hücre -> Array (örnek indeksleri)
var _spatial_grid: Dictionary = {}


func _init(track_data: Dictionary = {}) -> void:
	if not track_data.is_empty():
		build(track_data)


# ==============================================================================
# İNŞA
# ==============================================================================
func build(track_data: Dictionary) -> bool:
	_is_valid = false
	track_id = String(track_data.get("id", ""))
	track_width = clampf(float(track_data.get("track_width", DEFAULT_TRACK_WIDTH)), 8.0, 30.0)
	_pit_entry_ratio = fposmod(float(track_data.get("pit_entry_ratio", 0.92)), 1.0)
	_pit_exit_ratio = fposmod(float(track_data.get("pit_exit_ratio", 0.06)), 1.0)
	# turn-physics: pist verisinden isteğe bağlı kerb ayarları (yoksa varsayılan).
	kerb_width_norm = clampf(float(track_data.get("kerb_width", DEFAULT_KERB_WIDTH_NORM)), 0.05, 0.5)
	kerbs_on_straights = bool(track_data.get("kerbs_on_straights", false))

	_card_gate_ratios.clear()
	var gate_values: Array = track_data.get("card_gate_ratios", [])
	for gate_value: Variant in gate_values:
		_card_gate_ratios.append(fposmod(float(gate_value), 1.0))

	var raw_points: Array = track_data.get("waypoints", [])
	var points: Array[Vector2] = []
	for raw_point: Variant in raw_points:
		if raw_point is Vector2:
			points.append(raw_point)
	if points.size() < 4:
		push_error("TrackSpline: '%s' için en az 4 waypoint gerekli." % track_id)
		return false

	var target_length: float = maxf(float(track_data.get("length_meters", 5000.0)), 500.0)

	# Ağırlık merkezini orijine taşı.
	var centroid: Vector2 = Vector2.ZERO
	for point: Vector2 in points:
		centroid += point
	centroid /= float(points.size())
	var centered: Array[Vector2] = []
	for point: Vector2 in points:
		centered.append(point - centroid)

	# İlk ölçek tahmini: çokgen çevresi. Ardından eğri uzunluğuna göre iteratif düzeltme.
	var perimeter: float = 0.0
	for i: int in range(centered.size()):
		perimeter += centered[i].distance_to(centered[(i + 1) % centered.size()])
	var scale_factor: float = target_length / maxf(perimeter, 0.001)
	for _iteration: int in range(3):
		var trial: Curve3D = _build_catmull_rom_curve(centered, scale_factor)
		var measured: float = trial.get_baked_length()
		if measured <= 0.0:
			push_error("TrackSpline: '%s' eğrisi oluşturulamadı." % track_id)
			return false
		scale_factor *= target_length / measured

	curve = _build_catmull_rom_curve(centered, scale_factor)
	_total_length = curve.get_baked_length()
	if _total_length <= 0.0:
		return false

	_compute_samples()
	_compute_dynamics()
	_compute_kerb_flags()
	_compute_fine_samples()
	_compute_track_limits()
	_build_sample_dictionaries()
	_build_spatial_grid()
	_is_valid = true
	return true


## Kapalı Catmull-Rom eğrisini Curve3D Bézier tutamaklarına çevirir.
## Tutamak uzunlukları komşu kiriş uzunluğunun 1/3'ü ile sınırlıdır; bu sayede eşit olmayan
## aralıklı noktalarda bile eğri kendi üzerine katlanmaz (döngü/kesişme üretmez).
func _build_catmull_rom_curve(points: Array[Vector2], scale_factor: float) -> Curve3D:
	var result: Curve3D = Curve3D.new()
	result.bake_interval = BAKE_INTERVAL
	var count: int = points.size()
	for i: int in range(count + 1):
		var index: int = i % count
		var current: Vector2 = points[index] * scale_factor
		var previous: Vector2 = points[(index - 1 + count) % count] * scale_factor
		var following: Vector2 = points[(index + 1) % count] * scale_factor
		var direction: Vector2 = (following - previous).normalized()
		var in_length: float = current.distance_to(previous) * CATMULL_ROM_TENSION / 3.0
		var out_length: float = current.distance_to(following) * CATMULL_ROM_TENSION / 3.0
		var in_handle: Vector2 = -direction * in_length
		var out_handle: Vector2 = direction * out_length
		result.add_point(
			Vector3(current.x, 0.0, current.y),
			Vector3(in_handle.x, 0.0, in_handle.y),
			Vector3(out_handle.x, 0.0, out_handle.y)
		)
	return result


func _compute_samples() -> void:
	_sample_count = maxi(64, int(round(_total_length / SAMPLE_SPACING)))
	_spacing = _total_length / float(_sample_count)

	_positions.resize(_sample_count)
	_forwards.resize(_sample_count)
	_rights.resize(_sample_count)

	var min_corner: Vector2 = Vector2(INF, INF)
	var max_corner: Vector2 = Vector2(-INF, -INF)
	for i: int in range(_sample_count):
		var position: Vector3 = curve.sample_baked(float(i) * _spacing, true)
		position.y = 0.0
		_positions[i] = position
		min_corner = Vector2(minf(min_corner.x, position.x), minf(min_corner.y, position.z))
		max_corner = Vector2(maxf(max_corner.x, position.x), maxf(max_corner.y, position.z))
	_bounds = Rect2(min_corner, max_corner - min_corner)

	for i: int in range(_sample_count):
		var ahead: Vector3 = _positions[(i + 1) % _sample_count]
		var behind: Vector3 = _positions[(i - 1 + _sample_count) % _sample_count]
		var forward: Vector3 = ahead - behind
		forward.y = 0.0
		if forward.length_squared() < 0.000001:
			forward = Vector3.FORWARD
		forward = forward.normalized()
		_forwards[i] = forward
		_rights[i] = forward.cross(Vector3.UP).normalized()


func _compute_dynamics() -> void:
	var count: int = _sample_count
	var window: int = maxi(1, roundi(CURVATURE_WINDOW / _spacing))

	# 1) Ham eğrilik (radyan / metre) ve dönüş yönü.
	var raw_kappa: PackedFloat32Array = PackedFloat32Array()
	raw_kappa.resize(count)
	_turn_dirs.resize(count)
	for i: int in range(count):
		var forward_a: Vector3 = _forwards[(i - window + count) % count]
		var forward_b: Vector3 = _forwards[(i + window) % count]
		var angle: float = forward_a.signed_angle_to(forward_b, Vector3.UP)
		raw_kappa[i] = absf(angle) / (2.0 * float(window) * _spacing)
		# UP ekseni etrafında pozitif açı = sola dönüş.
		if absf(angle) < 0.002:
			_turn_dirs[i] = 0
		else:
			_turn_dirs[i] = -1 if angle > 0.0 else 1

	# 2) Yumuşatma (3 geçişli hareketli ortalama) — titremesiz eğrilik.
	var kappa: PackedFloat32Array = raw_kappa
	for _pass: int in range(3):
		var smoothed: PackedFloat32Array = PackedFloat32Array()
		smoothed.resize(count)
		for i: int in range(count):
			smoothed[i] = (kappa[(i - 1 + count) % count] + kappa[i] + kappa[(i + 1) % count]) / 3.0
		kappa = smoothed
	_kappas = kappa

	# 3) Normalize eğrilik ve viraj hız faktörü (v = sqrt(a_yanal * R)).
	_curvatures.resize(count)
	_speed_factors.resize(count)
	var kappa_straight: float = 1.0 / STRAIGHT_RADIUS
	var kappa_sharp: float = 1.0 / SHARP_RADIUS
	for i: int in range(count):
		var k: float = kappa[i]
		_curvatures[i] = clampf((k - kappa_straight) / (kappa_sharp - kappa_straight), 0.0, 1.0)
		var radius: float = 1.0 / maxf(k, 0.000001)
		var corner_speed: float = sqrt(REFERENCE_LATERAL_ACCEL * radius)
		_speed_factors[i] = clampf(corner_speed / REFERENCE_TOP_SPEED, MIN_CORNER_SPEED_FACTOR, 1.0)

	# 4) İleri bakışlı fren zarfı: v_izin = sqrt(v_viraj² + 2·a_fren·s)
	_limit_factors.resize(count)
	_braking.resize(count)
	var lookahead_steps: int = maxi(1, int(ceil(BRAKING_LOOKAHEAD / _spacing)))
	var vmax_sq: float = REFERENCE_TOP_SPEED * REFERENCE_TOP_SPEED
	for i: int in range(count):
		var own_factor: float = _speed_factors[i]
		var limit: float = own_factor
		for step: int in range(1, lookahead_steps + 1):
			var ahead_factor: float = _speed_factors[(i + step) % count]
			if ahead_factor >= limit:
				continue
			var distance_ahead: float = float(step) * _spacing
			var allowed_sq: float = ahead_factor * ahead_factor * vmax_sq + 2.0 * REFERENCE_BRAKE_DECEL * distance_ahead
			var allowed: float = sqrt(allowed_sq) / REFERENCE_TOP_SPEED
			limit = minf(limit, allowed)
		_limit_factors[i] = limit
		_braking[i] = 1 if limit < own_factor - BRAKING_TRIGGER_DELTA else 0


## Kerb haritası: viraj örnekleri (normalize eğrilik >= eşik) ± KERB_DILATE_SAMPLES.
## Görsel (TrackBuilder3D) ve fizik (CarPhysics) aynı haritayı kullanır.
func _compute_kerb_flags() -> void:
	var count: int = _sample_count
	_kerb_flags.resize(count)
	_kerb_flags.fill(1 if kerbs_on_straights else 0)
	if kerbs_on_straights:
		return
	for i: int in range(count):
		if _curvatures[i] >= KERB_CURVATURE_THRESHOLD:
			for k: int in range(-KERB_DILATE_SAMPLES, KERB_DILATE_SAMPLES + 1):
				_kerb_flags[posmod(i + k, count)] = 1


## Fizik için 1 m aralıklı kübik konum + sağ vektör tablosu (Curve3D.sample_baked, cubic = true).
func _compute_fine_samples() -> void:
	_fine_count = maxi(64, int(round(_total_length / FINE_SPACING)))
	_fine_spacing = _total_length / float(_fine_count)
	_fine_positions.resize(_fine_count)
	_fine_rights.resize(_fine_count)
	for i: int in range(_fine_count):
		var position: Vector3 = curve.sample_baked(float(i) * _fine_spacing, true)
		position.y = 0.0
		_fine_positions[i] = position
	for i: int in range(_fine_count):
		var forward: Vector3 = _fine_positions[(i + 1) % _fine_count] - _fine_positions[(i - 1 + _fine_count) % _fine_count]
		forward.y = 0.0
		if forward.length_squared() < 0.000001:
			forward = Vector3.FORWARD
		_fine_rights[i] = forward.normalized().cross(Vector3.UP).normalized()


func _build_sample_dictionaries() -> void:
	samples.clear()
	for i: int in range(_sample_count):
		var distance: float = float(i) * _spacing
		var ratio: float = distance / _total_length
		samples.append({
			"distance": distance,
			"ratio": ratio,
			"position": _positions[i],
			"forward": _forwards[i],
			"right": _rights[i],
			"up": Vector3.UP,
			"curvature": _curvatures[i],
			"corner_speed_factor": _speed_factors[i],
			"speed_limit_factor": _limit_factors[i],
			"is_braking_zone": _braking[i] == 1,
			"sector": _sector_for_ratio(ratio),
			"turn_direction": _turn_dirs[i],
		})


func _build_spatial_grid() -> void:
	_spatial_grid.clear()
	for i: int in range(_sample_count):
		var cell: Vector2i = _cell_of(_positions[i])
		if not _spatial_grid.has(cell):
			_spatial_grid[cell] = []
		(_spatial_grid[cell] as Array).append(i)


# ==============================================================================
# TEMEL SORGULAR
# ==============================================================================
func is_valid() -> bool:
	return _is_valid


func get_total_length() -> float:
	return _total_length


func get_sample_count() -> int:
	return _sample_count


func get_sample_spacing() -> float:
	return _spacing


func get_half_width() -> float:
	return track_width * 0.5


func get_bounds() -> Rect2:
	return _bounds


func wrap_distance(dist: float) -> float:
	if _total_length <= 0.0:
		return 0.0
	return fposmod(dist, _total_length)


## İki pist mesafesi arasındaki en kısa işaretli fark (from -> to). Sıralama/aralık hesabı için.
func distance_delta(from_dist: float, to_dist: float) -> float:
	var half: float = _total_length * 0.5
	return wrapf(to_dist - from_dist, -half, half)


func get_ratio_at(dist: float) -> float:
	if _total_length <= 0.0:
		return 0.0
	return wrap_distance(dist) / _total_length


func get_sector_at(dist: float) -> int:
	return _sector_for_ratio(get_ratio_at(dist))


## Örnek başına yumuşatılmış eğrilik (1 / yarıçap, metre⁻¹). Araç hız profili kalibrasyonu için.
func get_kappa_samples() -> PackedFloat32Array:
	return _kappas


## Mesafenin düştüğü örnek indeksi (aşağı yuvarlanmış).
func get_sample_index_at(dist: float) -> int:
	if not _is_valid:
		return 0
	return int(floor(wrap_distance(dist) / _spacing)) % _sample_count


## Viraj yarıçapı (metre). Düzlükte çok büyük değer döner.
func get_radius_at(dist: float) -> float:
	return 1.0 / maxf(_lerp_packed(_kappas, dist), 0.000001)


func get_sample(index: int) -> Dictionary:
	if samples.is_empty():
		return {}
	return samples[posmod(index, samples.size())]


## İki örnek arasında lineer interpolasyonla titremesiz pist verisi döndürür.
func sample_at_distance(dist: float) -> Dictionary:
	if not _is_valid:
		return {}
	var d: float = wrap_distance(dist)
	var f: float = d / _spacing
	var i0: int = int(floor(f)) % _sample_count
	var i1: int = (i0 + 1) % _sample_count
	var t: float = f - floor(f)

	var forward: Vector3 = _forwards[i0].lerp(_forwards[i1], t).normalized()
	var right: Vector3 = forward.cross(Vector3.UP).normalized()
	var ratio: float = d / _total_length
	return {
		"distance": d,
		"ratio": ratio,
		"position": _positions[i0].lerp(_positions[i1], t),
		"forward": forward,
		"right": right,
		"up": Vector3.UP,
		"curvature": lerpf(_curvatures[i0], _curvatures[i1], t),
		"corner_speed_factor": lerpf(_speed_factors[i0], _speed_factors[i1], t),
		"speed_limit_factor": lerpf(_limit_factors[i0], _limit_factors[i1], t),
		"is_braking_zone": _braking[i0 if t < 0.5 else i1] == 1,
		"sector": _sector_for_ratio(ratio),
		"turn_direction": _turn_dirs[i0 if t < 0.5 else i1],
	}


## Hafif sorgular (Dictionary oluşturmaz) — her karede çok sayıda araç için.
func get_position_at(dist: float) -> Vector3:
	if not _is_valid:
		return Vector3.ZERO
	var f: float = wrap_distance(dist) / _spacing
	var i0: int = int(floor(f)) % _sample_count
	return _positions[i0].lerp(_positions[(i0 + 1) % _sample_count], f - floor(f))


func get_forward_at(dist: float) -> Vector3:
	if not _is_valid:
		return Vector3.FORWARD
	var f: float = wrap_distance(dist) / _spacing
	var i0: int = int(floor(f)) % _sample_count
	return _forwards[i0].lerp(_forwards[(i0 + 1) % _sample_count], f - floor(f)).normalized()


func get_right_at(dist: float) -> Vector3:
	return get_forward_at(dist).cross(Vector3.UP).normalized()


func get_curvature_at(dist: float) -> float:
	return _lerp_packed(_curvatures, dist)


func get_corner_speed_factor_at(dist: float) -> float:
	return _lerp_packed(_speed_factors, dist)


func get_speed_limit_factor_at(dist: float) -> float:
	return _lerp_packed(_limit_factors, dist)


func is_braking_zone_at(dist: float) -> bool:
	if not _is_valid:
		return false
	return _braking[roundi(wrap_distance(dist) / _spacing) % _sample_count] == 1


func get_turn_direction_at(dist: float) -> int:
	if not _is_valid:
		return 0
	return _turn_dirs[roundi(wrap_distance(dist) / _spacing) % _sample_count]


## Yatay konumu (-1 sol kenar .. +1 sağ kenar) metreye çevirir. margin: kenardan güvenlik payı.
func get_lateral_offset_meters(lateral_norm: float, margin: float = DEFAULT_LATERAL_MARGIN) -> float:
	var usable: float = maxf(get_half_width() - margin, 0.0)
	return clampf(lateral_norm, -1.0, 1.0) * usable


## Pist mesafesi + yatay konum -> dünya konumu.
func get_world_position(dist: float, lateral_norm: float, margin: float = DEFAULT_LATERAL_MARGIN) -> Vector3:
	return get_position_at(dist) + get_right_at(dist) * get_lateral_offset_meters(lateral_norm, margin)


## Kırpmasız sürüm: kerb / çim (|lat| > 1) için. Araç görseli bunu kullanır.
func get_world_position_free(dist: float, lateral_norm: float, margin: float = CAR_TRACK_MARGIN) -> Vector3:
	return get_position_at(dist) + get_right_at(dist) * (lateral_norm * maxf(get_half_width() - margin, 0.0))


# ==============================================================================
# YÜZEY / KERB / PİST SINIRI (turn-physics)
# ==============================================================================
## Aracın normalize yatay konumunun (lateral_pos) metre karşılığı için yarı genişlik.
func get_usable_half_width() -> float:
	return maxf(get_half_width() - CAR_TRACK_MARGIN, 0.5)


## Bu mesafede, verilen tarafta (side: -1 sol, +1 sağ) kerb var mı?
## Pit penceresinde sağ tarafta kerb yoktur (pit yolu / pit duvarı tarafı).
func has_kerb_at(dist: float, side: float) -> bool:
	if not _is_valid:
		return false
	if side > 0.0 and is_in_pit_window(dist):
		return false
	if kerbs_on_straights:
		return true
	return _kerb_flags[int(floor(wrap_distance(dist) / _spacing)) % _sample_count] == 1


## Kerb bandının normalize genişliği (kerb yoksa 0). Bant: |lat| ∈ (1.0, 1.0 + genişlik].
func get_kerb_width_at(dist: float, side: float) -> float:
	return kerb_width_norm if has_kerb_at(dist, side) else 0.0


## Görsel kerb şeridinin metre genişliği: aracın merkezi bandın dış sınırındayken
## dış tekeri kerb'in dış kenarına denk gelir (görsel ve fizik aynı yerde biter).
func get_kerb_width_meters() -> float:
	return maxf((1.0 + kerb_width_norm) * get_usable_half_width() + CAR_HALF_WIDTH - get_half_width(), 0.4)


func is_street_circuit() -> bool:
	return track_width <= STREET_WIDTH_LIMIT


## Kerb ile bariyer arasındaki kaçış alanı (m).
func get_runoff_meters() -> float:
	return STREET_RUNOFF if is_street_circuit() else CIRCUIT_RUNOFF


## Pistin en dış sınırı (normalize lat, pozitif). Bariyerin / pit duvarının bir araç yarı genişliği içi.
## Araç bu değerin ötesine geçemez.
func get_track_limit_lateral(dist: float, side: float) -> float:
	if side > 0.0 and is_in_pit_window(dist):
		return _limit_lat_pit
	return _limit_lat_default


func _compute_track_limits() -> void:
	var usable: float = get_usable_half_width()
	var outer: float = get_half_width() + get_kerb_width_meters() + get_runoff_meters()
	_limit_lat_default = maxf((outer - CAR_HALF_WIDTH - BARRIER_CLEARANCE) / usable, 1.0)
	var pit_wall: float = get_half_width() + PIT_LANE_GAP * 0.5
	_limit_lat_pit = maxf((pit_wall - CAR_HALF_WIDTH - BARRIER_CLEARANCE) / usable, 1.0)


## Fizik için pürüzsüz nokta: merkez çizgi + sağ vektör · yatay ofset (metre).
func get_lateral_point(dist: float, lateral_meters: float) -> Vector3:
	var f: float = wrap_distance(dist) / _fine_spacing
	var i0: int = int(floor(f)) % _fine_count
	var i1: int = (i0 + 1) % _fine_count
	var t: float = f - floor(f)
	return _fine_positions[i0].lerp(_fine_positions[i1], t) + _fine_rights[i0].lerp(_fine_rights[i1], t) * lateral_meters


## Pürüzsüz merkez noktası ve sağ birim vektörü (tek interpolasyon; tahmin döngüsü için).
func get_fine_frame(dist: float, out_center: PackedVector3Array, out_right: PackedVector3Array, index: int) -> void:
	var f: float = wrap_distance(dist) / _fine_spacing
	var i0: int = int(floor(f)) % _fine_count
	var i1: int = (i0 + 1) % _fine_count
	var t: float = f - floor(f)
	out_center[index] = _fine_positions[i0].lerp(_fine_positions[i1], t)
	out_right[index] = _fine_rights[i0].lerp(_fine_rights[i1], t)


## Kalibrasyonda kullanılan yumuşatılmış eğrilik, işaretli (1/m, sola dönüş = +).
func get_signed_kappa_at(dist: float) -> float:
	return -float(get_turn_direction_at(dist)) * _lerp_packed(_kappas, dist)


## Pist mesafesindeki yönelim (araç/kamera için). -Z ileri yönü gösterir.
func get_basis_at(dist: float) -> Basis:
	return Basis.looking_at(get_forward_at(dist), Vector3.UP)


func get_transform_at(dist: float, lateral_norm: float = 0.0, margin: float = DEFAULT_LATERAL_MARGIN) -> Transform3D:
	return Transform3D(get_basis_at(dist), get_world_position(dist, lateral_norm, margin))


# ==============================================================================
# PIT YOLU
# ==============================================================================
func get_pit_entry_distance() -> float:
	return _pit_entry_ratio * _total_length


func get_pit_exit_distance() -> float:
	return _pit_exit_ratio * _total_length


func get_pit_window_length() -> float:
	return wrap_distance(get_pit_exit_distance() - get_pit_entry_distance())


func is_in_pit_window(dist: float) -> bool:
	var local: float = wrap_distance(dist - get_pit_entry_distance())
	return local <= get_pit_window_length()


## Pit yolu ile ana pist arasındaki geçiş oranı: 0 = pist kenarı, 1 = tam pit yolu.
func get_pit_lane_blend(dist: float) -> float:
	if not is_in_pit_window(dist):
		return 0.0
	var window_length: float = get_pit_window_length()
	var local: float = wrap_distance(dist - get_pit_entry_distance())
	var ramp: float = minf(PIT_RAMP_LENGTH, window_length * 0.3)
	if ramp <= 0.0:
		return 1.0
	return minf(smoothstep(0.0, ramp, local), smoothstep(0.0, ramp, window_length - local))


## Pit yolu merkezinin, pist merkezine göre sağa doğru yatay ofseti (metre).
func get_pit_lane_center_offset() -> float:
	return get_half_width() + PIT_LANE_GAP + PIT_LANE_WIDTH * 0.5


func get_pit_lane_offset_at(dist: float) -> float:
	var edge_offset: float = get_half_width() - 2.0
	return lerpf(edge_offset, get_pit_lane_center_offset(), get_pit_lane_blend(dist))


## Pit bölgesinde ana pistin sağındaki paralel pit yolu konumu.
## Pit penceresi dışında pistin sağ kenarına yakın konumu döndürür.
func get_pit_lane_position(dist: float) -> Vector3:
	return get_position_at(dist) + get_right_at(dist) * get_pit_lane_offset_at(dist)


# ==============================================================================
# KART KAPILARI
# ==============================================================================
func get_card_gate_ratios() -> Array[float]:
	return _card_gate_ratios.duplicate()


func get_card_gate_distances() -> Array[float]:
	var distances: Array[float] = []
	for ratio: float in _card_gate_ratios:
		distances.append(ratio * _total_length)
	return distances


# ==============================================================================
# REFERANS HIZ / TUR SÜRESİ (Aşama 3 kalibrasyonu için)
# ==============================================================================
## Verilen azami hızla (m/sn), fren zarfına uyan referans sürücünün tur süresi.
func estimate_lap_time(top_speed_mps: float) -> float:
	if not _is_valid or top_speed_mps <= 0.0:
		return 0.0
	var time: float = 0.0
	for i: int in range(_sample_count):
		time += _spacing / (top_speed_mps * maxf(_limit_factors[i], 0.05))
	return time


## Referans sürücünün hedef tur süresini tutturması için gereken azami hız (m/sn).
func get_calibrated_top_speed(target_lap_time: float) -> float:
	if target_lap_time <= 0.0:
		return REFERENCE_TOP_SPEED
	return estimate_lap_time(1.0) / target_lap_time


## Verilen azami hız için pist noktasındaki referans hız (m/sn).
func get_reference_speed(dist: float, top_speed_mps: float) -> float:
	return top_speed_mps * get_speed_limit_factor_at(dist)


# ==============================================================================
# MEKÂNSAL SORGULAR
# ==============================================================================
## Dünya konumuna en yakın pist mesafesi (yarış çizgisi üzerinde, metre).
func get_closest_distance(world_pos: Vector3) -> float:
	var index: int = _find_closest_sample(world_pos)
	if index < 0:
		return 0.0
	var best_distance: float = float(index) * _spacing
	var best_sq: float = INF
	for offset: int in [-1, 0]:
		var a_index: int = (index + offset + _sample_count) % _sample_count
		var b_index: int = (a_index + 1) % _sample_count
		var a: Vector3 = _positions[a_index]
		var b: Vector3 = _positions[b_index]
		var segment: Vector3 = b - a
		var length_sq: float = segment.length_squared()
		var t: float = 0.0
		if length_sq > 0.0:
			t = clampf((world_pos - a).dot(segment) / length_sq, 0.0, 1.0)
		var projected: Vector3 = a + segment * t
		var dist_sq: float = Vector2(projected.x - world_pos.x, projected.z - world_pos.z).length_squared()
		if dist_sq < best_sq:
			best_sq = dist_sq
			best_distance = (float(a_index) + t) * _spacing
	return wrap_distance(best_distance)


## Dünya konumunun pist merkez çizgisine yatay uzaklığı (metre).
func get_distance_to_centerline(world_pos: Vector3) -> float:
	var index: int = _find_closest_sample(world_pos)
	if index < 0:
		return INF
	return Vector2(_positions[index].x - world_pos.x, _positions[index].z - world_pos.z).length()


## Noktanın, pistin hiçbir bölümüne `clearance` metreden yakın olmadığını kontrol eder.
func is_point_clear(world_pos: Vector3, clearance: float) -> bool:
	var cell: Vector2i = _cell_of(world_pos)
	var reach: int = int(ceil(clearance / GRID_CELL_SIZE))
	var clearance_sq: float = clearance * clearance
	for dx: int in range(-reach, reach + 1):
		for dz: int in range(-reach, reach + 1):
			var key: Vector2i = Vector2i(cell.x + dx, cell.y + dz)
			if not _spatial_grid.has(key):
				continue
			for index: int in _spatial_grid[key]:
				var p: Vector3 = _positions[index]
				if Vector2(p.x - world_pos.x, p.z - world_pos.z).length_squared() < clearance_sq:
					return false
	return true


# ==============================================================================
# MİNİ HARİTA
# ==============================================================================
## Pistin 0..1 aralığına normalize edilmiş (en-boy oranı korunmuş, ortalanmış) 2D noktaları.
func get_2d_outline_points(step_count: int = 120) -> PackedVector2Array:
	var points: PackedVector2Array = PackedVector2Array()
	if not _is_valid:
		return points
	var steps: int = maxi(step_count, 8)
	for i: int in range(steps):
		points.append(world_to_map_point(get_position_at(_total_length * float(i) / float(steps))))
	return points


## Dünya konumunu mini harita koordinatına (0..1) dönüştürür.
func world_to_map_point(world_pos: Vector3) -> Vector2:
	var extent: float = maxf(maxf(_bounds.size.x, _bounds.size.y), 0.001)
	var offset: Vector2 = (Vector2(extent, extent) - _bounds.size) * 0.5
	return (Vector2(world_pos.x, world_pos.z) - _bounds.position + offset) / extent


# ==============================================================================
# İÇ YARDIMCILAR
# ==============================================================================
func _sector_for_ratio(ratio: float) -> int:
	return 1 + mini(2, int(floor(clampf(ratio, 0.0, 0.999999) * 3.0)))


func _lerp_packed(values: PackedFloat32Array, dist: float) -> float:
	if not _is_valid:
		return 0.0
	var f: float = wrap_distance(dist) / _spacing
	var i0: int = int(floor(f)) % _sample_count
	return lerpf(values[i0], values[(i0 + 1) % _sample_count], f - floor(f))


func _cell_of(world_pos: Vector3) -> Vector2i:
	return Vector2i(int(floor(world_pos.x / GRID_CELL_SIZE)), int(floor(world_pos.z / GRID_CELL_SIZE)))


func _find_closest_sample(world_pos: Vector3) -> int:
	if not _is_valid:
		return -1
	var cell: Vector2i = _cell_of(world_pos)
	var best_index: int = -1
	var best_sq: float = INF
	for reach: int in range(1, 4):
		for dx: int in range(-reach, reach + 1):
			for dz: int in range(-reach, reach + 1):
				var key: Vector2i = Vector2i(cell.x + dx, cell.y + dz)
				if not _spatial_grid.has(key):
					continue
				for index: int in _spatial_grid[key]:
					var p: Vector3 = _positions[index]
					var dist_sq: float = Vector2(p.x - world_pos.x, p.z - world_pos.z).length_squared()
					if dist_sq < best_sq:
						best_sq = dist_sq
						best_index = index
		if best_index >= 0:
			return best_index
	# Izgaradan uzak noktalar için kaba kuvvet yedeği.
	for i: int in range(_sample_count):
		var p: Vector3 = _positions[i]
		var dist_sq: float = Vector2(p.x - world_pos.x, p.z - world_pos.z).length_squared()
		if dist_sq < best_sq:
			best_sq = dist_sq
			best_index = i
	return best_index
