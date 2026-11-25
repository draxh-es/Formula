extends Node
## F1 AutoRace PC — 25 F1 pistinin veri tabanı.
##
## Waypoint koordinatları soyut birimlerdedir (yaklaşık 0..100 kutusu, y aşağı = 3D'de +Z).
## TrackSpline bu noktaları Catmull-Rom ile yumuşatır ve tam `length_meters` uzunluğuna ölçekler.
## Her pist, waypoint sırası yönünde sürülür; 0. waypoint start/finish düzlüğünün ortasıdır.
## Tüm düzenler kendi kendini kesmeyen basit kapalı çokgenlerdir (Aşama 2 doğrulamasından geçmiştir).

const TRACK_COUNT: int = 25
const DEFAULT_TRACK_ID: String = "istanbul_park"

## Tam F1 sezon takvimi (GP modu). İstanbul Park dahil 25 yarış.
const SEASON_ORDER: Array[String] = [
	"bahrain",
	"jeddah",
	"albert_park",
	"suzuka",
	"shanghai",
	"miami",
	"imola",
	"monaco",
	"canada",
	"barcelona",
	"red_bull_ring",
	"silverstone",
	"hungaroring",
	"spa",
	"zandvoort",
	"monza",
	"baku",
	"istanbul_park",
	"marina_bay",
	"cota",
	"mexico",
	"interlagos",
	"las_vegas",
	"lusail",
	"yas_marina",
]

const THEME_NAMES: Dictionary = {
	"day": "Gündüz",
	"sunset": "Gün Batımı",
	"night": "Gece",
	"desert": "Çöl",
	"city": "Şehir",
}

var _tracks: Array[Dictionary] = []
var _track_index: Dictionary = {}
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init() -> void:
	_rng.randomize()
	_build_database()


func _ready() -> void:
	var warnings: PackedStringArray = validate_database()
	for warning: String in warnings:
		push_warning("[TrackDatabase] " + warning)


# ==============================================================================
# GENEL API
# ==============================================================================
func get_all_tracks() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for track: Dictionary in _tracks:
		result.append(track.duplicate(true))
	return result


func get_track_count() -> int:
	return _tracks.size()


func get_track_ids() -> Array[String]:
	var ids: Array[String] = []
	for track: Dictionary in _tracks:
		ids.append(String(track["id"]))
	return ids


func has_track(track_id: String) -> bool:
	return _track_index.has(track_id)


func get_track_by_id(track_id: String) -> Dictionary:
	if _track_index.has(track_id):
		return (_tracks[int(_track_index[track_id])] as Dictionary).duplicate(true)
	push_warning("[TrackDatabase] Bilinmeyen pist: '%s' — varsayılan pist döndürülüyor." % track_id)
	return (_tracks[int(_track_index[DEFAULT_TRACK_ID])] as Dictionary).duplicate(true)


func get_track_index(track_id: String) -> int:
	return int(_track_index.get(track_id, -1))


func get_track_by_index(index: int) -> Dictionary:
	if _tracks.is_empty():
		return {}
	return (_tracks[posmod(index, _tracks.size())] as Dictionary).duplicate(true)


func get_random_track(exclude_id: String = "") -> Dictionary:
	var candidates: Array[Dictionary] = []
	for track: Dictionary in _tracks:
		if String(track["id"]) != exclude_id:
			candidates.append(track)
	if candidates.is_empty():
		return get_track_by_id(DEFAULT_TRACK_ID)
	return candidates[_rng.randi_range(0, candidates.size() - 1)].duplicate(true)


## Sezon takvimi: her elemana "round" (1..25) alanı eklenmiş pist sözlükleri.
func get_season_calendar() -> Array[Dictionary]:
	var calendar: Array[Dictionary] = []
	var round_number: int = 1
	for track_id: String in SEASON_ORDER:
		if not _track_index.has(track_id):
			continue
		var track: Dictionary = get_track_by_id(track_id)
		track["round"] = round_number
		calendar.append(track)
		round_number += 1
	return calendar


func get_theme_name(theme: String) -> String:
	return String(THEME_NAMES.get(theme, theme))


func get_total_season_length_km() -> float:
	var total: float = 0.0
	for track: Dictionary in _tracks:
		total += float(track["length_meters"])
	return total / 1000.0


## Veri tutarlılığı kontrolü — kurallara aykırı alanlar için uyarı listesi döndürür.
func validate_database() -> PackedStringArray:
	var warnings: PackedStringArray = PackedStringArray()
	if _tracks.size() != TRACK_COUNT:
		warnings.append("Pist sayısı %d, beklenen %d." % [_tracks.size(), TRACK_COUNT])
	for track: Dictionary in _tracks:
		var id: String = String(track["id"])
		var length: float = float(track["length_meters"])
		var laps: int = int(track["gp_laps"])
		var lap_time: float = float(track["target_lap_time_sec"])
		var width: float = float(track["track_width"])
		var point_count: int = (track["waypoints"] as Array).size()
		if length < 3337.0 or length > 7004.0:
			warnings.append("%s: uzunluk aralık dışı (%.0f m)." % [id, length])
		if laps < 40 or laps > 60:
			warnings.append("%s: GP tur sayısı aralık dışı (%d)." % [id, laps])
		if lap_time < 60.0 or lap_time > 90.0:
			warnings.append("%s: hedef tur süresi aralık dışı (%.1f sn)." % [id, lap_time])
		if width < 13.5 or width > 20.0:
			warnings.append("%s: pist genişliği aralık dışı (%.1f m)." % [id, width])
		if point_count < 14 or point_count > 22:
			warnings.append("%s: waypoint sayısı aralık dışı (%d)." % [id, point_count])
		if not THEME_NAMES.has(String(track["theme"])):
			warnings.append("%s: bilinmeyen tema '%s'." % [id, String(track["theme"])])
	for track_id: String in SEASON_ORDER:
		if not _track_index.has(track_id):
			warnings.append("Takvimde olup veri tabanında olmayan pist: %s" % track_id)
	return warnings


# ==============================================================================
# VERİ TABANI
# ==============================================================================
func _add_track(data: Dictionary, points: PackedVector2Array) -> void:
	var waypoints: Array[Vector2] = []
	for point: Vector2 in points:
		waypoints.append(point)
	var gates: Array[float] = []
	for gate: Variant in data.get("card_gate_ratios", [0.33, 0.66]):
		gates.append(float(gate))
	data["waypoints"] = waypoints
	data["card_gate_ratios"] = gates
	_track_index[String(data["id"])] = _tracks.size()
	_tracks.append(data)


func _build_database() -> void:
	_tracks.clear()
	_track_index.clear()

	# 1 ─ İSTANBUL PARK (Türkiye GP) — saat yönünün tersine, efsanevi çok apeksli 8. viraj.
	_add_track({
		"id": "istanbul_park",
		"name": "İstanbul Park",
		"country": "Türkiye",
		"gp_name": "Türkiye Grand Prix",
		"length_meters": 5338.0,
		"gp_laps": 58,
		"target_lap_time_sec": 76.0,
		"track_width": 18.0,
		"theme": "day",
		"ground": "grass",
		"difficulty": 4,
		"pit_entry_ratio": 0.93,
		"pit_exit_ratio": 0.06,
		"card_gate_ratios": [0.34, 0.68],
		"description": "Efsanevi 8. viraj: dört apeksli, uzun ve hızlı bir sol viraj. Yokuşlu, akıcı ve saat yönünün tersine bir düzen.",
	}, PackedVector2Array([
		Vector2(88, 60), Vector2(88, 38), Vector2(85, 28), Vector2(78, 24), Vector2(70, 28),
		Vector2(64, 36), Vector2(56, 38), Vector2(50, 30), Vector2(46, 20), Vector2(38, 13),
		Vector2(26, 12), Vector2(16, 17), Vector2(11, 27), Vector2(13, 39), Vector2(22, 47),
		Vector2(36, 52), Vector2(62, 57), Vector2(70, 54), Vector2(75, 60), Vector2(82, 66),
	]))

	# 2 ─ BAHREYN (Sakhir — Gece)
	_add_track({
		"id": "bahrain",
		"name": "Bahreyn Uluslararası Pisti",
		"country": "Bahreyn",
		"gp_name": "Bahreyn Grand Prix",
		"length_meters": 5412.0,
		"gp_laps": 57,
		"target_lap_time_sec": 77.0,
		"track_width": 18.5,
		"theme": "night",
		"ground": "sand",
		"difficulty": 3,
		"pit_entry_ratio": 0.92,
		"pit_exit_ratio": 0.06,
		"card_gate_ratios": [0.33, 0.66],
		"description": "Sakhir çölünde ışıklar altında gece yarışı. Sert fren noktaları ve uzun DRS düzlükleri.",
	}, PackedVector2Array([
		Vector2(70, 72), Vector2(30, 72), Vector2(16, 70), Vector2(14, 62), Vector2(22, 56),
		Vector2(44, 54), Vector2(52, 46), Vector2(46, 36), Vector2(34, 32), Vector2(24, 26),
		Vector2(26, 14), Vector2(40, 10), Vector2(52, 16), Vector2(60, 28), Vector2(72, 24),
		Vector2(84, 14), Vector2(94, 22), Vector2(92, 40), Vector2(88, 60), Vector2(82, 70),
	]))

	# 3 ─ CİDDE (Suudi Arabistan — Gece Cadde)
	_add_track({
		"id": "jeddah",
		"name": "Cidde Corniche Pisti",
		"country": "Suudi Arabistan",
		"gp_name": "Suudi Arabistan Grand Prix",
		"length_meters": 6174.0,
		"gp_laps": 50,
		"target_lap_time_sec": 80.0,
		"track_width": 15.0,
		"theme": "night",
		"ground": "urban",
		"difficulty": 5,
		"pit_entry_ratio": 0.94,
		"pit_exit_ratio": 0.05,
		"card_gate_ratios": [0.35, 0.70],
		"description": "Dünyanın en hızlı cadde pisti: duvarlara sıfır, kör ve yüksek hızlı viraj dizileri.",
	}, PackedVector2Array([
		Vector2(40, 40), Vector2(56, 40), Vector2(70, 42), Vector2(80, 40), Vector2(86, 33),
		Vector2(83, 25), Vector2(73, 21), Vector2(61, 24), Vector2(50, 19), Vector2(38, 23),
		Vector2(26, 19), Vector2(14, 22), Vector2(7, 28), Vector2(9, 36), Vector2(18, 40),
	]))

	# 4 ─ ALBERT PARK (Avustralya)
	_add_track({
		"id": "albert_park",
		"name": "Albert Park",
		"country": "Avustralya",
		"gp_name": "Avustralya Grand Prix",
		"length_meters": 5278.0,
		"gp_laps": 58,
		"target_lap_time_sec": 74.0,
		"track_width": 16.5,
		"theme": "day",
		"ground": "grass",
		"difficulty": 2,
		"pit_entry_ratio": 0.93,
		"pit_exit_ratio": 0.06,
		"card_gate_ratios": [0.32, 0.64],
		"description": "Melbourne'de göl çevresinde akıcı, hızlı yarı-cadde pisti.",
	}, PackedVector2Array([
		Vector2(12, 55), Vector2(12, 35), Vector2(16, 24), Vector2(24, 20), Vector2(30, 12),
		Vector2(42, 10), Vector2(56, 14), Vector2(68, 10), Vector2(82, 14), Vector2(90, 24),
		Vector2(88, 36), Vector2(80, 44), Vector2(84, 54), Vector2(78, 64), Vector2(64, 68),
		Vector2(48, 66), Vector2(34, 70), Vector2(20, 68),
	]))

	# 5 ─ SUZUKA (Japonya)
	_add_track({
		"id": "suzuka",
		"name": "Suzuka",
		"country": "Japonya",
		"gp_name": "Japonya Grand Prix",
		"length_meters": 5807.0,
		"gp_laps": 53,
		"target_lap_time_sec": 82.0,
		"track_width": 17.0,
		"theme": "day",
		"ground": "grass",
		"difficulty": 5,
		"pit_entry_ratio": 0.93,
		"pit_exit_ratio": 0.05,
		"card_gate_ratios": [0.30, 0.62],
		"description": "S virajları, Degner, Spoon ve efsanevi 130R ile gerçek bir sürücü pisti.",
	}, PackedVector2Array([
		Vector2(70, 66), Vector2(40, 66), Vector2(28, 62), Vector2(22, 54), Vector2(28, 47),
		Vector2(22, 40), Vector2(28, 33), Vector2(24, 26), Vector2(30, 18), Vector2(42, 16),
		Vector2(48, 24), Vector2(56, 30), Vector2(64, 24), Vector2(62, 14), Vector2(72, 8),
		Vector2(86, 12), Vector2(92, 24), Vector2(86, 36), Vector2(90, 48), Vector2(86, 58),
		Vector2(80, 64),
	]))

	# 6 ─ ŞANGHAY (Çin)
	_add_track({
		"id": "shanghai",
		"name": "Şanghay Uluslararası Pisti",
		"country": "Çin",
		"gp_name": "Çin Grand Prix",
		"length_meters": 5451.0,
		"gp_laps": 56,
		"target_lap_time_sec": 79.0,
		"track_width": 19.0,
		"theme": "day",
		"ground": "grass",
		"difficulty": 3,
		"pit_entry_ratio": 0.93,
		"pit_exit_ratio": 0.06,
		"card_gate_ratios": [0.36, 0.68],
		"description": "Salyangoz biçimli, daralan 1. viraj ve 1.2 km'lik dev arka düzlük.",
	}, PackedVector2Array([
		Vector2(15, 60), Vector2(15, 35), Vector2(18, 24), Vector2(28, 18), Vector2(36, 24),
		Vector2(32, 32), Vector2(40, 38), Vector2(52, 34), Vector2(60, 24), Vector2(72, 20),
		Vector2(84, 26), Vector2(80, 36), Vector2(70, 42), Vector2(76, 52), Vector2(88, 56),
		Vector2(92, 66), Vector2(80, 72), Vector2(50, 72), Vector2(30, 70),
	]))

	# 7 ─ MIAMI (ABD)
	_add_track({
		"id": "miami",
		"name": "Miami Uluslararası Otodromu",
		"country": "ABD",
		"gp_name": "Miami Grand Prix",
		"length_meters": 5412.0,
		"gp_laps": 57,
		"target_lap_time_sec": 77.0,
		"track_width": 16.5,
		"theme": "sunset",
		"ground": "urban",
		"difficulty": 3,
		"pit_entry_ratio": 0.93,
		"pit_exit_ratio": 0.06,
		"card_gate_ratios": [0.34, 0.66],
		"description": "Stadyum çevresinde uzun düzlükler ve yavaş, teknik bir şikan bölümü.",
	}, PackedVector2Array([
		Vector2(60, 70), Vector2(80, 68), Vector2(90, 60), Vector2(92, 48), Vector2(84, 40),
		Vector2(88, 30), Vector2(82, 20), Vector2(66, 16), Vector2(50, 18), Vector2(40, 12),
		Vector2(26, 14), Vector2(16, 22), Vector2(18, 34), Vector2(26, 40), Vector2(20, 50),
		Vector2(24, 60), Vector2(38, 64),
	]))

	# 8 ─ IMOLA (Emilia Romagna)
	_add_track({
		"id": "imola",
		"name": "Imola (Enzo e Dino Ferrari)",
		"country": "İtalya",
		"gp_name": "Emilia Romagna Grand Prix",
		"length_meters": 4909.0,
		"gp_laps": 60,
		"target_lap_time_sec": 72.0,
		"track_width": 17.0,
		"theme": "day",
		"ground": "grass",
		"difficulty": 4,
		"pit_entry_ratio": 0.93,
		"pit_exit_ratio": 0.06,
		"card_gate_ratios": [0.33, 0.66],
		"description": "Tamburello, Tosa, Acque Minerali ve Rivazza: eski usul, dar ve affetmeyen bir klasik.",
	}, PackedVector2Array([
		Vector2(20, 64), Vector2(50, 66), Vector2(66, 62), Vector2(76, 54), Vector2(86, 46),
		Vector2(94, 36), Vector2(88, 30), Vector2(78, 32), Vector2(70, 24), Vector2(62, 16),
		Vector2(50, 12), Vector2(40, 18), Vector2(34, 26), Vector2(26, 22), Vector2(16, 24),
		Vector2(10, 34), Vector2(14, 46), Vector2(10, 56),
	]))

	# 9 ─ MONAKO (Monte Carlo — Dar Cadde)
	_add_track({
		"id": "monaco",
		"name": "Monako (Monte Carlo)",
		"country": "Monako",
		"gp_name": "Monako Grand Prix",
		"length_meters": 3337.0,
		"gp_laps": 60,
		"target_lap_time_sec": 62.0,
		"track_width": 13.5,
		"theme": "city",
		"ground": "urban",
		"difficulty": 5,
		"pit_entry_ratio": 0.93,
		"pit_exit_ratio": 0.07,
		"card_gate_ratios": [0.30, 0.62],
		"description": "Takvimin en dar ve en yavaş pisti: Grand Hotel firketesi, tünel ve liman şikanı.",
	}, PackedVector2Array([
		Vector2(50, 60), Vector2(30, 60), Vector2(22, 56), Vector2(14, 52), Vector2(12, 40),
		Vector2(18, 32), Vector2(12, 26), Vector2(16, 16), Vector2(28, 12), Vector2(36, 16),
		Vector2(46, 12), Vector2(64, 14), Vector2(72, 20), Vector2(76, 28), Vector2(84, 26),
		Vector2(88, 34), Vector2(82, 40), Vector2(72, 40), Vector2(64, 46), Vector2(60, 56),
	]))

	# 10 ─ GILLES VILLENEUVE (Kanada)
	_add_track({
		"id": "canada",
		"name": "Gilles Villeneuve Pisti",
		"country": "Kanada",
		"gp_name": "Kanada Grand Prix",
		"length_meters": 4361.0,
		"gp_laps": 60,
		"target_lap_time_sec": 66.0,
		"track_width": 16.5,
		"theme": "day",
		"ground": "grass",
		"difficulty": 3,
		"pit_entry_ratio": 0.93,
		"pit_exit_ratio": 0.06,
		"card_gate_ratios": [0.35, 0.66],
		"description": "Ada üzerinde dur-kalk karakterli pist: firkete, şikanlar ve Şampiyonlar Duvarı.",
	}, PackedVector2Array([
		Vector2(60, 58), Vector2(36, 58), Vector2(16, 56), Vector2(8, 50), Vector2(14, 44),
		Vector2(24, 42), Vector2(34, 38), Vector2(48, 38), Vector2(60, 34), Vector2(74, 32),
		Vector2(84, 28), Vector2(94, 30), Vector2(96, 38), Vector2(88, 42), Vector2(84, 50),
		Vector2(76, 54),
	]))

	# 11 ─ BARSELONA-KATALUNYA (İspanya)
	_add_track({
		"id": "barcelona",
		"name": "Barselona-Katalunya",
		"country": "İspanya",
		"gp_name": "İspanya Grand Prix",
		"length_meters": 4657.0,
		"gp_laps": 60,
		"target_lap_time_sec": 70.0,
		"track_width": 18.0,
		"theme": "day",
		"ground": "grass",
		"difficulty": 3,
		"pit_entry_ratio": 0.93,
		"pit_exit_ratio": 0.06,
		"card_gate_ratios": [0.33, 0.65],
		"description": "Uzun ana düzlük, hızlı 3. viraj ve aerodinamiği sınayan orta hızlı virajlar.",
	}, PackedVector2Array([
		Vector2(14, 62), Vector2(14, 30), Vector2(18, 20), Vector2(26, 22), Vector2(32, 14),
		Vector2(46, 10), Vector2(60, 14), Vector2(66, 24), Vector2(60, 32), Vector2(70, 38),
		Vector2(84, 34), Vector2(92, 42), Vector2(88, 52), Vector2(74, 50), Vector2(66, 56),
		Vector2(70, 64), Vector2(60, 70), Vector2(40, 70), Vector2(26, 70),
	]))

	# 12 ─ RED BULL RING / SPIELBERG (Avusturya)
	_add_track({
		"id": "red_bull_ring",
		"name": "Red Bull Ring (Spielberg)",
		"country": "Avusturya",
		"gp_name": "Avusturya Grand Prix",
		"length_meters": 4318.0,
		"gp_laps": 60,
		"target_lap_time_sec": 64.0,
		"track_width": 18.0,
		"theme": "day",
		"ground": "grass",
		"difficulty": 2,
		"pit_entry_ratio": 0.93,
		"pit_exit_ratio": 0.06,
		"card_gate_ratios": [0.32, 0.64],
		"description": "Alp dağlarında kısa, yokuşlu ve hızlı tur: üç büyük fren noktası.",
	}, PackedVector2Array([
		Vector2(30, 64), Vector2(12, 60), Vector2(8, 50), Vector2(14, 42), Vector2(22, 36),
		Vector2(30, 30), Vector2(40, 24), Vector2(50, 18), Vector2(64, 10), Vector2(72, 14),
		Vector2(68, 22), Vector2(80, 30), Vector2(90, 38), Vector2(88, 48), Vector2(78, 52),
		Vector2(70, 60), Vector2(56, 66),
	]))

	# 13 ─ SILVERSTONE (Büyük Britanya)
	_add_track({
		"id": "silverstone",
		"name": "Silverstone",
		"country": "Büyük Britanya",
		"gp_name": "Britanya Grand Prix",
		"length_meters": 5891.0,
		"gp_laps": 52,
		"target_lap_time_sec": 81.0,
		"track_width": 19.0,
		"theme": "day",
		"ground": "grass",
		"difficulty": 4,
		"pit_entry_ratio": 0.93,
		"pit_exit_ratio": 0.06,
		"card_gate_ratios": [0.34, 0.67],
		"description": "Maggotts-Becketts-Chapel kombinasyonu ve Copse ile yüksek hızlı efsane.",
	}, PackedVector2Array([
		Vector2(50, 70), Vector2(30, 70), Vector2(16, 64), Vector2(10, 54), Vector2(16, 46),
		Vector2(10, 36), Vector2(14, 24), Vector2(24, 18), Vector2(32, 26), Vector2(40, 18),
		Vector2(48, 24), Vector2(56, 16), Vector2(66, 12), Vector2(80, 10), Vector2(90, 18),
		Vector2(88, 30), Vector2(80, 36), Vector2(86, 46), Vector2(92, 56), Vector2(84, 66),
		Vector2(70, 68),
	]))

	# 14 ─ HUNGARORING (Macaristan)
	_add_track({
		"id": "hungaroring",
		"name": "Hungaroring",
		"country": "Macaristan",
		"gp_name": "Macaristan Grand Prix",
		"length_meters": 4381.0,
		"gp_laps": 60,
		"target_lap_time_sec": 70.0,
		"track_width": 16.5,
		"theme": "day",
		"ground": "grass",
		"difficulty": 4,
		"pit_entry_ratio": 0.93,
		"pit_exit_ratio": 0.06,
		"card_gate_ratios": [0.33, 0.66],
		"description": "Dar ve kıvrımlı 'düzlüksüz Monako': sollama zor, strateji kritik.",
	}, PackedVector2Array([
		Vector2(60, 66), Vector2(36, 66), Vector2(22, 62), Vector2(16, 54), Vector2(22, 46),
		Vector2(36, 44), Vector2(42, 36), Vector2(34, 28), Vector2(22, 24), Vector2(18, 14),
		Vector2(30, 8), Vector2(46, 12), Vector2(56, 20), Vector2(66, 14), Vector2(80, 12),
		Vector2(90, 20), Vector2(86, 30), Vector2(76, 34), Vector2(84, 44), Vector2(90, 54),
		Vector2(80, 62),
	]))

	# 15 ─ SPA-FRANCORCHAMPS (Belçika)
	_add_track({
		"id": "spa",
		"name": "Spa-Francorchamps",
		"country": "Belçika",
		"gp_name": "Belçika Grand Prix",
		"length_meters": 7004.0,
		"gp_laps": 44,
		"target_lap_time_sec": 90.0,
		"track_width": 18.5,
		"theme": "day",
		"ground": "grass",
		"difficulty": 5,
		"pit_entry_ratio": 0.94,
		"pit_exit_ratio": 0.05,
		"card_gate_ratios": [0.30, 0.64],
		"description": "Takvimin en uzun pisti: La Source, Eau Rouge-Raidillon, Kemmel düzlüğü ve Blanchimont.",
	}, PackedVector2Array([
		Vector2(18, 48), Vector2(18, 30), Vector2(16, 20), Vector2(22, 13), Vector2(30, 16),
		Vector2(38, 24), Vector2(48, 28), Vector2(64, 32), Vector2(80, 38), Vector2(92, 44),
		Vector2(90, 54), Vector2(84, 58), Vector2(88, 66), Vector2(80, 72), Vector2(68, 70),
		Vector2(62, 62), Vector2(52, 60), Vector2(44, 68), Vector2(32, 66), Vector2(26, 58),
	]))

	# 16 ─ ZANDVOORT (Hollanda)
	_add_track({
		"id": "zandvoort",
		"name": "Zandvoort",
		"country": "Hollanda",
		"gp_name": "Hollanda Grand Prix",
		"length_meters": 4259.0,
		"gp_laps": 60,
		"target_lap_time_sec": 66.0,
		"track_width": 16.5,
		"theme": "sunset",
		"ground": "sand",
		"difficulty": 4,
		"pit_entry_ratio": 0.93,
		"pit_exit_ratio": 0.07,
		"card_gate_ratios": [0.33, 0.66],
		"description": "Kum tepeleri arasında eğimli virajlar: Tarzan firketesi ve Arie Luyendyk virajı.",
	}, PackedVector2Array([
		Vector2(60, 66), Vector2(30, 66), Vector2(18, 62), Vector2(16, 52), Vector2(26, 48),
		Vector2(36, 40), Vector2(30, 30), Vector2(18, 26), Vector2(20, 16), Vector2(34, 12),
		Vector2(48, 18), Vector2(60, 12), Vector2(76, 12), Vector2(88, 20), Vector2(86, 32),
		Vector2(76, 36), Vector2(82, 46), Vector2(88, 56), Vector2(80, 64),
	]))

	# 17 ─ MONZA (İtalya — Yüksek Hız)
	_add_track({
		"id": "monza",
		"name": "Monza",
		"country": "İtalya",
		"gp_name": "İtalya Grand Prix",
		"length_meters": 5793.0,
		"gp_laps": 53,
		"target_lap_time_sec": 74.0,
		"track_width": 19.0,
		"theme": "day",
		"ground": "grass",
		"difficulty": 2,
		"pit_entry_ratio": 0.94,
		"pit_exit_ratio": 0.05,
		"card_gate_ratios": [0.34, 0.68],
		"description": "Hız tapınağı: uzun düzlükler, Rettifilo, Lesmo virajları ve Parabolica.",
	}, PackedVector2Array([
		Vector2(60, 72), Vector2(30, 72), Vector2(22, 68), Vector2(18, 62), Vector2(12, 50),
		Vector2(10, 36), Vector2(14, 28), Vector2(12, 22), Vector2(18, 14), Vector2(28, 10),
		Vector2(38, 14), Vector2(50, 24), Vector2(58, 30), Vector2(64, 40), Vector2(70, 44),
		Vector2(78, 52), Vector2(86, 58), Vector2(84, 66), Vector2(74, 70),
	]))

	# 18 ─ BAKÜ (Azerbaycan — Uzun Düzlük + Cadde)
	_add_track({
		"id": "baku",
		"name": "Bakü Şehir Pisti",
		"country": "Azerbaycan",
		"gp_name": "Azerbaycan Grand Prix",
		"length_meters": 6003.0,
		"gp_laps": 51,
		"target_lap_time_sec": 82.0,
		"track_width": 14.5,
		"theme": "city",
		"ground": "urban",
		"difficulty": 5,
		"pit_entry_ratio": 0.94,
		"pit_exit_ratio": 0.05,
		"card_gate_ratios": [0.32, 0.62],
		"description": "2.2 km tam gaz sahil düzlüğü ve eski şehir surlarının arasındaki daracık kale bölümü.",
	}, PackedVector2Array([
		Vector2(30, 70), Vector2(60, 70), Vector2(88, 68), Vector2(94, 60), Vector2(90, 50),
		Vector2(80, 46), Vector2(84, 38), Vector2(78, 30), Vector2(66, 30), Vector2(60, 22),
		Vector2(48, 22), Vector2(40, 14), Vector2(30, 18), Vector2(28, 28), Vector2(18, 30),
		Vector2(10, 40), Vector2(14, 50), Vector2(8, 58), Vector2(14, 66),
	]))

	# 19 ─ MARINA BAY (Singapur — Gece Cadde)
	_add_track({
		"id": "marina_bay",
		"name": "Marina Bay",
		"country": "Singapur",
		"gp_name": "Singapur Grand Prix",
		"length_meters": 4940.0,
		"gp_laps": 60,
		"target_lap_time_sec": 80.0,
		"track_width": 14.5,
		"theme": "night",
		"ground": "urban",
		"difficulty": 5,
		"pit_entry_ratio": 0.93,
		"pit_exit_ratio": 0.06,
		"card_gate_ratios": [0.33, 0.66],
		"description": "Projektörler altında nemli ve yorucu gece yarışı: çok sayıda 90 derecelik viraj.",
	}, PackedVector2Array([
		Vector2(20, 66), Vector2(46, 66), Vector2(52, 60), Vector2(60, 62), Vector2(72, 60),
		Vector2(80, 52), Vector2(90, 50), Vector2(92, 40), Vector2(84, 34), Vector2(86, 24),
		Vector2(76, 18), Vector2(62, 20), Vector2(56, 12), Vector2(42, 10), Vector2(34, 18),
		Vector2(24, 16), Vector2(14, 22), Vector2(12, 34), Vector2(20, 40), Vector2(14, 50),
		Vector2(12, 60),
	]))

	# 20 ─ COTA / AUSTIN (ABD)
	_add_track({
		"id": "cota",
		"name": "Amerika Pisti (COTA)",
		"country": "ABD",
		"gp_name": "ABD Grand Prix",
		"length_meters": 5513.0,
		"gp_laps": 56,
		"target_lap_time_sec": 80.0,
		"track_width": 19.5,
		"theme": "day",
		"ground": "grass",
		"difficulty": 4,
		"pit_entry_ratio": 0.93,
		"pit_exit_ratio": 0.06,
		"card_gate_ratios": [0.30, 0.64],
		"description": "Dik yokuşlu 1. viraj, Silverstone esintili S'ler ve stadyum bölümü.",
	}, PackedVector2Array([
		Vector2(84, 68), Vector2(84, 46), Vector2(86, 34), Vector2(80, 26), Vector2(72, 32),
		Vector2(64, 26), Vector2(56, 32), Vector2(48, 26), Vector2(40, 30), Vector2(28, 28),
		Vector2(14, 24), Vector2(8, 32), Vector2(14, 40), Vector2(36, 42), Vector2(58, 44),
		Vector2(68, 46), Vector2(66, 54), Vector2(56, 56), Vector2(48, 62), Vector2(52, 70),
		Vector2(66, 74), Vector2(76, 72),
	]))

	# 21 ─ HERMANOS RODRÍGUEZ (Meksika)
	_add_track({
		"id": "mexico",
		"name": "Hermanos Rodríguez",
		"country": "Meksika",
		"gp_name": "Meksika Grand Prix",
		"length_meters": 4304.0,
		"gp_laps": 60,
		"target_lap_time_sec": 68.0,
		"track_width": 18.0,
		"theme": "sunset",
		"ground": "grass",
		"difficulty": 3,
		"pit_entry_ratio": 0.93,
		"pit_exit_ratio": 0.06,
		"card_gate_ratios": [0.33, 0.66],
		"description": "Yüksek rakımda ince hava: uzun ana düzlük ve coşkulu Foro Sol stadyum bölümü.",
	}, PackedVector2Array([
		Vector2(70, 70), Vector2(40, 70), Vector2(18, 70), Vector2(10, 64), Vector2(14, 56),
		Vector2(26, 52), Vector2(30, 42), Vector2(22, 34), Vector2(28, 24), Vector2(40, 22),
		Vector2(52, 18), Vector2(64, 22), Vector2(76, 18), Vector2(88, 24), Vector2(90, 36),
		Vector2(80, 40), Vector2(76, 48), Vector2(84, 56), Vector2(86, 64), Vector2(80, 70),
	]))

	# 22 ─ INTERLAGOS (Brezilya)
	_add_track({
		"id": "interlagos",
		"name": "Interlagos (José Carlos Pace)",
		"country": "Brezilya",
		"gp_name": "São Paulo Grand Prix",
		"length_meters": 4309.0,
		"gp_laps": 60,
		"target_lap_time_sec": 64.0,
		"track_width": 17.0,
		"theme": "day",
		"ground": "grass",
		"difficulty": 3,
		"pit_entry_ratio": 0.93,
		"pit_exit_ratio": 0.06,
		"card_gate_ratios": [0.33, 0.66],
		"description": "Senna S'si, Descida do Lago ve yokuş yukarı tam gaz finiş: dramın adresi.",
	}, PackedVector2Array([
		Vector2(76, 12), Vector2(56, 10), Vector2(46, 14), Vector2(42, 22), Vector2(34, 26),
		Vector2(24, 26), Vector2(14, 32), Vector2(10, 44), Vector2(16, 54), Vector2(28, 58),
		Vector2(40, 52), Vector2(48, 44), Vector2(56, 48), Vector2(52, 58), Vector2(60, 66),
		Vector2(72, 64), Vector2(80, 54), Vector2(76, 44), Vector2(84, 36), Vector2(90, 24),
		Vector2(86, 14),
	]))

	# 23 ─ LAS VEGAS (ABD — Gece)
	_add_track({
		"id": "las_vegas",
		"name": "Las Vegas Strip Pisti",
		"country": "ABD",
		"gp_name": "Las Vegas Grand Prix",
		"length_meters": 6201.0,
		"gp_laps": 50,
		"target_lap_time_sec": 78.0,
		"track_width": 15.0,
		"theme": "night",
		"ground": "urban",
		"difficulty": 3,
		"pit_entry_ratio": 0.94,
		"pit_exit_ratio": 0.05,
		"card_gate_ratios": [0.34, 0.66],
		"description": "Neon ışıkları altında Strip bulvarı boyunca 1.9 km'lik tam gaz düzlük.",
	}, PackedVector2Array([
		Vector2(20, 60), Vector2(50, 62), Vector2(80, 62), Vector2(88, 56), Vector2(86, 48),
		Vector2(76, 46), Vector2(72, 38), Vector2(78, 30), Vector2(86, 24), Vector2(84, 14),
		Vector2(70, 12), Vector2(40, 12), Vector2(26, 16), Vector2(20, 24), Vector2(26, 32),
		Vector2(18, 40), Vector2(12, 50),
	]))

	# 24 ─ LUSAIL (Katar — Gece)
	_add_track({
		"id": "lusail",
		"name": "Lusail Uluslararası Pisti",
		"country": "Katar",
		"gp_name": "Katar Grand Prix",
		"length_meters": 5419.0,
		"gp_laps": 57,
		"target_lap_time_sec": 76.0,
		"track_width": 19.0,
		"theme": "night",
		"ground": "sand",
		"difficulty": 3,
		"pit_entry_ratio": 0.93,
		"pit_exit_ratio": 0.06,
		"card_gate_ratios": [0.33, 0.66],
		"description": "Çölde projektörler altında akıcı, orta-yüksek hızlı viraj dizileri.",
	}, PackedVector2Array([
		Vector2(70, 70), Vector2(30, 70), Vector2(16, 66), Vector2(10, 56), Vector2(16, 46),
		Vector2(12, 36), Vector2(18, 24), Vector2(30, 16), Vector2(44, 20), Vector2(52, 12),
		Vector2(66, 10), Vector2(80, 14), Vector2(90, 24), Vector2(86, 36), Vector2(92, 48),
		Vector2(88, 60), Vector2(80, 68),
	]))

	# 25 ─ YAS MARINA (Abu Dabi — Gün Batımı/Gece)
	_add_track({
		"id": "yas_marina",
		"name": "Yas Marina",
		"country": "Birleşik Arap Emirlikleri",
		"gp_name": "Abu Dabi Grand Prix",
		"length_meters": 5281.0,
		"gp_laps": 58,
		"target_lap_time_sec": 78.0,
		"track_width": 18.0,
		"theme": "sunset",
		"ground": "sand",
		"difficulty": 3,
		"pit_entry_ratio": 0.93,
		"pit_exit_ratio": 0.06,
		"card_gate_ratios": [0.33, 0.66],
		"description": "Gün batımında başlayıp ışıklar altında biten sezon finali; otel altından geçen bölüm.",
	}, PackedVector2Array([
		Vector2(30, 70), Vector2(60, 70), Vector2(76, 68), Vector2(84, 60), Vector2(80, 52),
		Vector2(88, 44), Vector2(92, 32), Vector2(86, 22), Vector2(72, 20), Vector2(56, 14),
		Vector2(40, 12), Vector2(28, 18), Vector2(26, 28), Vector2(16, 32), Vector2(10, 42),
		Vector2(16, 52), Vector2(12, 62), Vector2(18, 68),
	]))
