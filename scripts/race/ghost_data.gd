class_name GhostData
extends RefCounted
## F1 AutoRace PC — Hayalet tur verisi (zamana karşı).
##
## Tek bir turun örnekleri: her SAMPLE_EVERY fizik tick'inde bir örnek
##   [t (tur süresi, sn), d (tur içi mesafe, m), x, y, z (dünya konumu), yaw, pitch (araç düğümü), body (gövde açısı)].
## Düz PackedFloat32Array olarak tutulur (STRIDE değer / örnek). Dosya: user://ghosts/<pist_id>.json —
## oyuncu kaydından ayrı (kayıt dosyası küçük kalsın, bozuk hayalet kaydı etkilemesin).
## Pist geometrisi değişirse (uzunluk farkı) hayalet geçersiz sayılır.

const VERSION: int = 1
const STRIDE: int = 8
const SAMPLE_EVERY: int = 2          # 60 Hz fizik → 30 Hz örnek
## Testler geçici klasöre yönlendirir (gerçek oyuncu hayaletlerine dokunmaz).
static var ghost_dir: String = "user://ghosts"
const LENGTH_TOLERANCE: float = 0.5  # m

var track_id: String = ""
var track_length: float = 0.0
var lap_time: float = 0.0
var driver_id: String = ""
var samples: PackedFloat32Array = PackedFloat32Array()


func sample_count() -> int:
	return samples.size() / STRIDE


func add_sample(t: float, d: float, pos: Vector3, yaw: float, pitch: float, body: float) -> void:
	samples.append_array(PackedFloat32Array([t, d, pos.x, pos.y, pos.z, yaw, pitch, body]))


func clear() -> void:
	samples = PackedFloat32Array()
	lap_time = 0.0


func is_valid() -> bool:
	return lap_time > 0.0 and sample_count() >= 2


## t anındaki poz: {pos, yaw, pitch, body, d, speed}. t, örnek aralığının dışındaysa uçlara kırpılır.
func pose_at_time(t: float) -> Dictionary:
	var n: int = sample_count()
	if n == 0:
		return {}
	var i: int = _search(0, t)
	var a: int = clampi(i - 1, 0, n - 1)
	var b: int = clampi(i, 0, n - 1)
	var ta: float = samples[a * STRIDE]
	var tb: float = samples[b * STRIDE]
	var f: float = 0.0 if is_equal_approx(ta, tb) else clampf((t - ta) / (tb - ta), 0.0, 1.0)
	var pa: Vector3 = Vector3(samples[a * STRIDE + 2], samples[a * STRIDE + 3], samples[a * STRIDE + 4])
	var pb: Vector3 = Vector3(samples[b * STRIDE + 2], samples[b * STRIDE + 3], samples[b * STRIDE + 4])
	var da: float = samples[a * STRIDE + 1]
	var db: float = samples[b * STRIDE + 1]
	var speed: float = 0.0
	if tb > ta:
		speed = maxf(db - da, 0.0) / (tb - ta)
	return {
		"pos": pa.lerp(pb, f),
		"yaw": lerp_angle(samples[a * STRIDE + 5], samples[b * STRIDE + 5], f),
		"pitch": lerpf(samples[a * STRIDE + 6], samples[b * STRIDE + 6], f),
		"body": lerp_angle(samples[a * STRIDE + 7], samples[b * STRIDE + 7], f),
		"d": lerpf(da, db, f),
		"speed": speed,
	}


## Hayaletin tur içinde d mesafesine vardığı süre (fark göstergesi için). Bulunamazsa -1.
func time_at_distance(d: float) -> float:
	var n: int = sample_count()
	if n < 2:
		return -1.0
	var i: int = _search(1, d)
	if i <= 0 or i >= n:
		return -1.0
	var da: float = samples[(i - 1) * STRIDE + 1]
	var db: float = samples[i * STRIDE + 1]
	var f: float = 0.0 if is_equal_approx(da, db) else clampf((d - da) / (db - da), 0.0, 1.0)
	return lerpf(samples[(i - 1) * STRIDE], samples[i * STRIDE], f)


## Alan (0 = t, 1 = d) değeri >= value olan ilk örneğin indeksi (ikili arama; alanlar artan sıralı).
func _search(field: int, value: float) -> int:
	var lo: int = 0
	var hi: int = sample_count()
	while lo < hi:
		var mid: int = (lo + hi) >> 1
		if samples[mid * STRIDE + field] < value:
			lo = mid + 1
		else:
			hi = mid
	return lo


# ==============================================================================
# DOSYA
# ==============================================================================
static func path_for(id: String) -> String:
	return "%s/%s.json" % [ghost_dir, id.validate_filename()]


func save_to_file() -> bool:
	if not is_valid() or track_id.is_empty():
		return false
	DirAccess.make_dir_recursive_absolute(ghost_dir)
	var rounded: Array = []
	rounded.resize(samples.size())
	for i: int in range(samples.size()):
		rounded[i] = snappedf(samples[i], 0.001)
	var data: Dictionary = {
		"version": VERSION,
		"track_id": track_id,
		"track_length": track_length,
		"lap_time": lap_time,
		"driver_id": driver_id,
		"stride": STRIDE,
		"samples": rounded,
	}
	var tmp_path: String = path_for(track_id) + ".tmp"
	var file: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		push_warning("GhostData: yazılamadı %s" % tmp_path)
		return false
	file.store_string(JSON.stringify(data))
	file.close()
	return DirAccess.rename_absolute(tmp_path, path_for(track_id)) == OK


## Pistin kayıtlı hayaleti; yoksa / bozuksa / pist değiştiyse null.
static func load_for_track(id: String, expected_length: float) -> GhostData:
	var path: String = path_for(id)
	if not FileAccess.file_exists(path):
		return null
	var text: String = FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return null
	var data: Dictionary = parsed
	if int(data.get("version", 0)) != VERSION or int(data.get("stride", 0)) != STRIDE:
		return null
	var length: float = float(data.get("track_length", 0.0))
	if expected_length > 0.0 and absf(length - expected_length) > LENGTH_TOLERANCE:
		return null
	var raw: Variant = data.get("samples", [])
	if not (raw is Array) or (raw as Array).size() % STRIDE != 0:
		return null
	var ghost: GhostData = GhostData.new()
	ghost.track_id = id
	ghost.track_length = length
	ghost.lap_time = float(data.get("lap_time", 0.0))
	ghost.driver_id = String(data.get("driver_id", ""))
	ghost.samples = PackedFloat32Array(raw as Array)
	return ghost if ghost.is_valid() else null


static func delete_for_track(id: String) -> void:
	var path: String = path_for(id)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
