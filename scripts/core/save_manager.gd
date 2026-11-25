class_name SaveManager
extends RefCounted
## F1 AutoRace PC — Kalıcı JSON kayıt sistemi (Aşama 15).
##   • user://f1_autorace_save.json (+ her yazımdan önce .backup.json yedeği)
##   • Ana dosya bozuksa otomatik olarak yedekten yüklenir
##   • JSON sayıları float'a, sözlük anahtarlarını metne çevirir → yüklemede temizleyiciler (sanitize_*)
##     tam sayıları ve int anahtarlı sözlükleri geri kurar, bozuk / eksik alanları güvenle atlar.

const SAVE_VERSION: int = 1
const SAVE_PATH: String = "user://f1_autorace_save.json"
const BACKUP_PATH: String = "user://f1_autorace_save.backup.json"
const TEMP_PATH: String = "user://f1_autorace_save.tmp"


# ==============================================================================
# DOSYA
# ==============================================================================
## Oyun verisini yazar. Önce mevcut kayıt yedeğe kopyalanır, sonra geçici dosya üzerinden atomik yazım.
static func save_data(data: Dictionary) -> bool:
	var text: String = serialize_to_json(data)
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.copy_absolute(ProjectSettings.globalize_path(SAVE_PATH), ProjectSettings.globalize_path(BACKUP_PATH))
	var file: FileAccess = FileAccess.open(TEMP_PATH, FileAccess.WRITE)
	if file == null:
		push_warning("[SaveManager] Kayıt yazılamadı: %s" % error_string(FileAccess.get_open_error()))
		return false
	file.store_string(text)
	file.close()
	var dir: DirAccess = DirAccess.open("user://")
	if dir == null:
		return false
	if dir.file_exists(SAVE_PATH.get_file()):
		dir.remove(SAVE_PATH.get_file())
	return dir.rename(TEMP_PATH.get_file(), SAVE_PATH.get_file()) == OK


## Kaydı okur: {"data": Dictionary, "source": "main" | "backup" | "none", "saved_at": String}.
static func load_data() -> Dictionary:
	for entry: Array in [[SAVE_PATH, "main"], [BACKUP_PATH, "backup"]]:
		var path: String = String(entry[0])
		if not FileAccess.file_exists(path):
			continue
		var text: String = FileAccess.get_file_as_string(path)
		var envelope: Dictionary = _parse_envelope(text)
		if not envelope.is_empty():
			if String(entry[1]) == "backup":
				push_warning("[SaveManager] Ana kayıt okunamadı, yedekten yüklendi.")
			return {"data": envelope["data"], "source": String(entry[1]), "saved_at": String(envelope.get("saved_at", ""))}
	return {"data": {}, "source": "none", "saved_at": ""}


static func delete_saves() -> void:
	for path: String in [SAVE_PATH, BACKUP_PATH, TEMP_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


static func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH) or FileAccess.file_exists(BACKUP_PATH)


static func get_global_save_path() -> String:
	return ProjectSettings.globalize_path(SAVE_PATH)


static func get_global_save_folder() -> String:
	return ProjectSettings.globalize_path("user://")


# ==============================================================================
# JSON
# ==============================================================================
static func serialize_to_json(data: Dictionary) -> String:
	var envelope: Dictionary = {
		"save_version": SAVE_VERSION,
		"game_version": GameConstants.GAME_VERSION,
		"saved_at": Time.get_datetime_string_from_system(false, true),
		"data": _to_json_safe(data),
	}
	return JSON.stringify(envelope, "\t")


## Metinden veri sözlüğünü çözer (zarf yoksa düz sözlük de kabul edilir). Geçersizse boş sözlük.
static func parse_from_json(text: String) -> Dictionary:
	var envelope: Dictionary = _parse_envelope(text)
	return envelope.get("data", {}) if not envelope.is_empty() else {}


static func _parse_envelope(text: String) -> Dictionary:
	if text.strip_edges().is_empty():
		return {}
	var json: JSON = JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		return {}
	var root: Dictionary = json.data
	var data: Variant = root.get("data", null)
	if data == null:
		# Zarfsız (elle yapıştırılmış) düz veri.
		data = root
	if not (data is Dictionary):
		return {}
	if int(root.get("save_version", SAVE_VERSION)) > SAVE_VERSION:
		push_warning("[SaveManager] Kayıt daha yeni bir sürümden; uyumlu alanlar yüklenecek.")
	return {"data": restore_numbers(data), "saved_at": String(root.get("saved_at", ""))}


## Color → "#rrggbbaa", int anahtarlar → metin; JSON.stringify ile güvenli hale getirir.
static func _to_json_safe(value: Variant) -> Variant:
	if value is Dictionary:
		var result: Dictionary = {}
		for key: Variant in (value as Dictionary).keys():
			result[str(key)] = _to_json_safe(value[key])
		return result
	if value is Array:
		var list: Array = []
		for item: Variant in value:
			list.append(_to_json_safe(item))
		return list
	if value is Color:
		return "#" + (value as Color).to_html(true)
	if value is PackedStringArray or value is PackedInt32Array or value is PackedFloat32Array:
		return _to_json_safe(Array(value))
	return value


## JSON'un float'a çevirdiği tam sayıları int'e geri döndürür (özyinelemeli).
static func restore_numbers(value: Variant) -> Variant:
	if value is Dictionary:
		var result: Dictionary = {}
		for key: Variant in (value as Dictionary).keys():
			result[key] = restore_numbers(value[key])
		return result
	if value is Array:
		var list: Array = []
		for item: Variant in value:
			list.append(restore_numbers(item))
		return list
	if value is float and is_finite(value) and absf(value) < 9.0e15 and floorf(value) == value:
		return int(value)
	return value


# ==============================================================================
# TEMİZLEYİCİLER (bozuk / eski kayıtlara karşı güvenli)
# ==============================================================================
static func sanitize_int(value: Variant, fallback: int, min_value: int = -2147483647, max_value: int = 2147483647) -> int:
	if value is int or value is float:
		return clampi(int(value), min_value, max_value)
	if value is String and (value as String).is_valid_int():
		return clampi((value as String).to_int(), min_value, max_value)
	return fallback


static func sanitize_float(value: Variant, fallback: float, min_value: float = -1.0e12, max_value: float = 1.0e12) -> float:
	if value is int or value is float:
		return clampf(float(value), min_value, max_value)
	return fallback


static func sanitize_bool(value: Variant, fallback: bool) -> bool:
	return bool(value) if value is bool else fallback


static func sanitize_string(value: Variant, fallback: String) -> String:
	return String(value) if value is String else fallback


## {"0": x, "3": y} → {0: x, 3: y}; geçersiz anahtarlar atlanır.
static func sanitize_int_keyed_dict(value: Variant) -> Dictionary:
	var result: Dictionary = {}
	if not (value is Dictionary):
		return result
	for key: Variant in (value as Dictionary).keys():
		var text: String = str(key)
		if text.is_valid_int():
			result[text.to_int()] = value[key]
	return result


## Parça: {"uid", "part_type", "level", "rarity"}. Geçersizse boş sözlük.
static func sanitize_part_dict(value: Variant) -> Dictionary:
	if not (value is Dictionary):
		return {}
	var source: Dictionary = value
	var part_type: int = sanitize_int(source.get("part_type", source.get("type", -1)), -1)
	if part_type < 0 or part_type >= GameConstants.PartType.size():
		return {}
	var uid: String = sanitize_string(source.get("uid", ""), "")
	var part: Dictionary = {
		"uid": uid,
		"part_type": part_type,
		"level": sanitize_int(source.get("level", 1), 1, GameConstants.MIN_PART_LEVEL, GameConstants.MAX_PART_LEVEL),
		"rarity": sanitize_int(source.get("rarity", 0), 0, GameConstants.Rarity.COMMON, GameConstants.Rarity.LEGENDARY),
	}
	return PartManager.normalize_part(part)


static func sanitize_int_array(value: Variant) -> Array[int]:
	var result: Array[int] = []
	if value is Array:
		for item: Variant in value:
			if item is int or item is float:
				result.append(int(item))
	return result


static func sanitize_string_array(value: Variant) -> Array[String]:
	var result: Array[String] = []
	if value is Array:
		for item: Variant in value:
			if item is String and not (item as String).is_empty() and not result.has(item):
				result.append(item)
	return result


static func sanitize_string_int_dict(value: Variant, min_value: int = 0, max_value: int = 2147483647) -> Dictionary:
	var result: Dictionary = {}
	if value is Dictionary:
		for key: Variant in (value as Dictionary).keys():
			var item: Variant = value[key]
			if item is int or item is float:
				result[str(key)] = clampi(int(item), min_value, max_value)
	return result


## Görev durumu: MissionManager yapısı; temel alanlar yoksa boş döner (yeniden oluşturulur).
static func sanitize_missions_state(value: Variant) -> Dictionary:
	if not (value is Dictionary):
		return {}
	var state: Dictionary = value
	for key: String in ["daily", "weekly", "sponsor"]:
		if state.has(key) and not (state[key] is Array):
			return {}
	return state


static func sanitize_gp_season_state(value: Variant) -> Dictionary:
	if not (value is Dictionary):
		return {}
	var state: Dictionary = value
	if not (state.get("calendar", []) is Array) or not (state.get("driver_standings", {}) is Dictionary) or not (state.get("team_standings", {}) is Dictionary):
		return {}
	state["round_index"] = sanitize_int(state.get("round_index", 0), 0, 0, 99)
	state["season_index"] = sanitize_int(state.get("season_index", 1), 1, 0, 9999)
	return state


## Yarış ortası GP: araç snapshot'ları, grid ve yarış ayarı yoksa geçersiz sayılır.
static func sanitize_mid_race_gp(value: Variant) -> Dictionary:
	if not (value is Dictionary):
		return {}
	var snap: Dictionary = value
	if not (snap.get("race_config", null) is Dictionary) or not (snap.get("cars", null) is Dictionary) or not (snap.get("grid", null) is Array):
		return {}
	if (snap["cars"] as Dictionary).is_empty():
		return {}
	return snap
