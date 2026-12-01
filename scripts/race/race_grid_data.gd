class_name RaceGridData
extends RefCounted
## F1 AutoRace PC — 11 takım / 22 koltuk F1 grid verisi ve grid oluşturucu.
##
## Tempo kademeleri gerçek F1 gibi dar bir aralıktadır (0.975 – 1.020):
##   üst sıra ~1.015, orta sıra ~0.998, arka sıra ~0.980. Oyuncunun tempo farkı parçalardan gelir.
##
## AŞAMA 7: Oyuncu aktif pilotun kimliğiyle yarışır (isim; GameState.use_driver_livery açıksa
## renkler ve kısa kod). Aynı pilot AI gridinde olmaz: o koltuğa yedek pilot oturur
## (önce gridde olmayan Lawson / Bottas, sonra Drugovich vb. yedekler), takım ve renkler korunur.

const PLAYER_ID: String = "player"
const PLAYER_SHORT_NAME: String = "OYN"
const PLAYER_TEAM_NAME: String = "AutoRace Takımı"
const PLAYER_PRIMARY: Color = Color(0.88, 0.02, 0.0)
const PLAYER_SECONDARY: Color = Color(0.96, 0.96, 0.97)
const PLAYER_HELMET: Color = Color(1.0, 0.84, 0.0)

const PLAYER_GRID_POSITION_NORMAL: int = 5
const PLAYER_GRID_POSITION_GP: int = 12

## Normal yarış (8 araç) için dengeli 7 AI: 2 üst, 3 orta, 2 arka sıra.
const NORMAL_RACE_DRIVERS: Array[String] = ["LEC", "PIA", "ALO", "ALB", "GAS", "OCO", "HUL"]
## 22 araçlık gridde oyuncuya yer açmak için çıkarılan koltuk.
const GP_EXCLUDED_DRIVER: String = "BOT"
## Oyuncu bir grid pilotunu seçtiğinde koltuğa önce bunlardan gridde olmayan oturur.
const SUBSTITUTE_GRID_DRIVERS: Array[String] = ["LAW", "BOT"]
## Takım yedek pilotları (gridde yoklarsa koltuğu bunlar doldurur).
const RESERVE_DRIVERS: Array[Dictionary] = [
	{"name": "Felipe Drugovich", "short": "DRU", "pace": -0.005, "aggression": 0.55, "defend": 0.50, "helmet": Color(0.95, 0.85, 0.15)},
	{"name": "Jack Doohan", "short": "DOO", "pace": -0.006, "aggression": 0.60, "defend": 0.45, "helmet": Color(0.2, 0.5, 0.95)},
	{"name": "Mick Schumacher", "short": "MSC", "pace": -0.005, "aggression": 0.50, "defend": 0.55, "helmet": Color(0.9, 0.1, 0.1)},
]

const TEAMS: Array[Dictionary] = [
	{
		"name": "McLaren", "tier": 1.015,
		"primary": Color(1.0, 0.50, 0.0), "secondary": Color(0.08, 0.09, 0.11),
		"drivers": [
			{"name": "Lando Norris", "short": "NOR", "pace": 0.002, "aggression": 0.70, "defend": 0.55, "helmet": Color(0.95, 0.85, 0.1)},
			{"name": "Oscar Piastri", "short": "PIA", "pace": 0.001, "aggression": 0.55, "defend": 0.70, "helmet": Color(0.95, 0.95, 0.98)},
		],
	},
	{
		"name": "Ferrari", "tier": 1.013,
		"primary": Color(0.86, 0.0, 0.0), "secondary": Color(1.0, 0.86, 0.0),
		"drivers": [
			{"name": "Charles Leclerc", "short": "LEC", "pace": 0.003, "aggression": 0.72, "defend": 0.65, "helmet": Color(0.95, 0.95, 0.98)},
			{"name": "Lewis Hamilton", "short": "HAM", "pace": 0.0, "aggression": 0.62, "defend": 0.60, "helmet": Color(0.85, 0.75, 0.15)},
		],
	},
	{
		"name": "Red Bull Racing", "tier": 1.014,
		"primary": Color(0.05, 0.10, 0.33), "secondary": Color(0.86, 0.06, 0.14),
		"drivers": [
			{"name": "Max Verstappen", "short": "VER", "pace": 0.005, "aggression": 0.90, "defend": 0.85, "helmet": Color(0.15, 0.30, 0.90)},
			{"name": "Isack Hadjar", "short": "HAD", "pace": -0.006, "aggression": 0.65, "defend": 0.45, "helmet": Color(0.95, 0.95, 0.98)},
		],
	},
	{
		"name": "Mercedes", "tier": 1.013,
		"primary": Color(0.72, 0.74, 0.78), "secondary": Color(0.0, 0.82, 0.74),
		"drivers": [
			{"name": "George Russell", "short": "RUS", "pace": 0.002, "aggression": 0.60, "defend": 0.70, "helmet": Color(0.1, 0.1, 0.12)},
			{"name": "Kimi Antonelli", "short": "ANT", "pace": -0.003, "aggression": 0.68, "defend": 0.40, "helmet": Color(0.0, 0.82, 0.74)},
		],
	},
	{
		"name": "Aston Martin", "tier": 0.999,
		"primary": Color(0.0, 0.40, 0.30), "secondary": Color(0.80, 0.95, 0.20),
		"drivers": [
			{"name": "Fernando Alonso", "short": "ALO", "pace": 0.003, "aggression": 0.80, "defend": 0.85, "helmet": Color(0.15, 0.35, 0.85)},
			{"name": "Lance Stroll", "short": "STR", "pace": -0.004, "aggression": 0.45, "defend": 0.40, "helmet": Color(0.95, 0.95, 0.98)},
		],
	},
	{
		"name": "Williams", "tier": 0.999,
		"primary": Color(0.0, 0.32, 0.80), "secondary": Color(0.95, 0.96, 0.98),
		"drivers": [
			{"name": "Alexander Albon", "short": "ALB", "pace": 0.002, "aggression": 0.55, "defend": 0.75, "helmet": Color(0.0, 0.55, 0.9)},
			{"name": "Carlos Sainz", "short": "SAI", "pace": 0.001, "aggression": 0.60, "defend": 0.70, "helmet": Color(0.9, 0.1, 0.1)},
		],
	},
	{
		"name": "Racing Bulls", "tier": 0.997,
		"primary": Color(0.92, 0.93, 0.97), "secondary": Color(0.15, 0.30, 0.90),
		"drivers": [
			{"name": "Liam Lawson", "short": "LAW", "pace": 0.001, "aggression": 0.78, "defend": 0.60, "helmet": Color(0.1, 0.1, 0.12)},
			{"name": "Arvid Lindblad", "short": "LIN", "pace": -0.003, "aggression": 0.60, "defend": 0.35, "helmet": Color(0.95, 0.85, 0.1)},
		],
	},
	{
		"name": "Alpine", "tier": 0.996,
		"primary": Color(0.0, 0.45, 0.90), "secondary": Color(1.0, 0.45, 0.75),
		"drivers": [
			{"name": "Pierre Gasly", "short": "GAS", "pace": 0.002, "aggression": 0.62, "defend": 0.60, "helmet": Color(0.1, 0.2, 0.55)},
			{"name": "Franco Colapinto", "short": "COL", "pace": -0.003, "aggression": 0.66, "defend": 0.40, "helmet": Color(0.5, 0.75, 0.95)},
		],
	},
	{
		"name": "Haas", "tier": 0.981,
		"primary": Color(0.93, 0.93, 0.95), "secondary": Color(0.80, 0.10, 0.10),
		"drivers": [
			{"name": "Esteban Ocon", "short": "OCO", "pace": 0.001, "aggression": 0.58, "defend": 0.80, "helmet": Color(0.95, 0.4, 0.7)},
			{"name": "Oliver Bearman", "short": "BEA", "pace": 0.0, "aggression": 0.70, "defend": 0.45, "helmet": Color(0.9, 0.9, 0.95)},
		],
	},
	{
		"name": "Audi", "tier": 0.981,
		"primary": Color(0.62, 0.63, 0.66), "secondary": Color(0.85, 0.08, 0.10),
		"drivers": [
			{"name": "Nico Hülkenberg", "short": "HUL", "pace": 0.002, "aggression": 0.50, "defend": 0.75, "helmet": Color(0.95, 0.95, 0.98)},
			{"name": "Gabriel Bortoleto", "short": "BOR", "pace": -0.001, "aggression": 0.62, "defend": 0.45, "helmet": Color(0.1, 0.6, 0.3)},
		],
	},
	{
		"name": "Cadillac", "tier": 0.979,
		"primary": Color(0.08, 0.08, 0.09), "secondary": Color(0.93, 0.93, 0.95),
		"drivers": [
			{"name": "Sergio Pérez", "short": "PER", "pace": 0.001, "aggression": 0.60, "defend": 0.80, "helmet": Color(0.1, 0.2, 0.6)},
			{"name": "Valtteri Bottas", "short": "BOT", "pace": 0.0, "aggression": 0.40, "defend": 0.60, "helmet": Color(0.2, 0.5, 0.95)},
		],
	},
]


## Tüm 22 koltuğu düz liste olarak döndürür (sıra: takım sırası).
static func get_all_drivers() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for team: Dictionary in TEAMS:
		var tier: float = float(team["tier"])
		for driver: Dictionary in team["drivers"]:
			var short_code: String = String(driver["short"])
			result.append({
				"id": "ai_" + short_code.to_lower(),
				"name": String(driver["name"]),
				"short_name": short_code,
				"team_name": String(team["name"]),
				"primary_color": team["primary"],
				"secondary_color": team["secondary"],
				"helmet_color": driver["helmet"],
				"is_player": false,
				"skill_pace": clampf(tier + float(driver["pace"]), 0.975, 1.020),
				"aggression": float(driver["aggression"]),
				"defend_tendency": float(driver["defend"]),
			})
	return result


## car_count == 8: 7 dengeli AI + oyuncu (P5). car_count == 22: 21 AI + oyuncu (P12).
## Diğer değerlerde en hızlı (car_count - 1) AI + oyuncu ortada.
## active_driver: GameState.get_active_driver_data() (boşsa eski "OYN" kimliği).
##   • GameState.use_driver_livery açıksa oyuncu aracı pilotun renklerini ve kısa kodunu alır.
##   • Çift pilot önlenir: aynı pilot AI gridindeyse o koltuğa yedek pilot oturur (takım/renk korunur).
## grid_options (Aşama 11):
##   • ai_pace_min / ai_pace_max: AI temposu bu aralığa doğrusal eşlenir (takım sıralaması korunur).
##   • boss_driver_id: o gerçek F1 pilotu is_boss = true, skill_pace = ai_pace_max + 0.005 ile P1'den başlar
##     (oyuncu aynı pilotu kullanıyorsa yedek elit pilot Boss olur).
static func build_grid(car_count: int, player_name: String, active_driver: Dictionary = {}, grid_options: Dictionary = {}) -> Array[Dictionary]:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.randomize()
	var count: int = clampi(car_count, 2, 22)
	var all_drivers: Array[Dictionary] = get_all_drivers()
	var ai_entries: Array[Dictionary] = []
	var player_code: String = String(active_driver.get("short_name", ""))

	if count == 8:
		for code: String in NORMAL_RACE_DRIVERS:
			for driver: Dictionary in all_drivers:
				if String(driver["short_name"]) == code:
					ai_entries.append(driver)
	elif count == 22:
		for driver: Dictionary in all_drivers:
			if String(driver["short_name"]) != GP_EXCLUDED_DRIVER:
				ai_entries.append(driver)
	else:
		var sorted_drivers: Array[Dictionary] = all_drivers.duplicate()
		sorted_drivers.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["skill_pace"]) > float(b["skill_pace"]))
		for i: int in range(mini(count - 1, sorted_drivers.size())):
			ai_entries.append(sorted_drivers[i])

	# Çift pilot çakışması: oyuncunun pilotunun koltuğuna yedek pilot.
	if not player_code.is_empty():
		for i: int in range(ai_entries.size()):
			if String(ai_entries[i]["short_name"]) == player_code:
				ai_entries[i] = _make_substitute(ai_entries[i], ai_entries, all_drivers, player_code)
				break

	# Lig / kariyer tempo aralığı: 0.975–1.020 takım temposu → [ai_pace_min, ai_pace_max].
	var has_range: bool = grid_options.has("ai_pace_min") and grid_options.has("ai_pace_max")
	var pace_min: float = float(grid_options.get("ai_pace_min", 0.975))
	var pace_max: float = float(grid_options.get("ai_pace_max", 1.020))
	# turn-physics: AI sürüş becerisi (0 Profesyonel .. 1 İmmortal; seviye ligden / aşamadan, takım farkı seviye içinde). Taban kariyer aşaması / ligden gelir;
	# hızlı takımların pilotları biraz daha usta (±0.06, tempo eşlemesinden önceki takım temposuna göre).
	var skill_base: float = clampf(float(grid_options.get("ai_skill", F1AIDriver.DEFAULT_SKILL)), 0.0, 1.0)
	for entry: Dictionary in ai_entries:
		var team_t: float = clampf((float(entry["skill_pace"]) - 0.975) / 0.045, 0.0, 1.0)
		entry["ai_skill"] = F1AIDriver.clamp_skill_to_level(skill_base + (team_t - 0.5) * 0.12, skill_base)
	if has_range:
		for entry: Dictionary in ai_entries:
			var t: float = clampf((float(entry["skill_pace"]) - 0.975) / 0.045, 0.0, 1.0)
			entry["skill_pace"] = lerpf(pace_min, pace_max, t)

	# Boss: gerçek F1 pilotu P1'den.
	var boss_entry: Dictionary = {}
	var boss_id: String = String(grid_options.get("boss_driver_id", ""))
	if not boss_id.is_empty():
		boss_entry = _prepare_boss(boss_id, String(active_driver.get("id", "")), ai_entries, all_drivers, pace_max if has_range else 1.020)

	# Kişisel küçük farklar: viraj becerisi, çizgi tercihi; grid sırası için hafif sıralama oynaması.
	for entry: Dictionary in ai_entries:
		entry["cornering_skill"] = clampf(1.0 + (float(entry["skill_pace"]) - 1.0) * 0.8 + rng.randf_range(-0.01, 0.01), 0.97, 1.03)
		entry["preferred_line"] = rng.randf_range(-0.25, 0.25)
		entry["qualifying_score"] = float(entry["skill_pace"]) + rng.randf_range(-0.004, 0.004)
		if bool(entry.get("is_boss", false)):
			entry["qualifying_score"] = 99.0   # Boss her zaman Pole (P1)
			entry["ai_skill"] = minf(skill_base + 0.10, 1.0)   # Boss: o aşamanın bir kademe üstü beceri
	ai_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["qualifying_score"]) > float(b["qualifying_score"]))

	var player_position: int = PLAYER_GRID_POSITION_NORMAL
	if count == 22:
		player_position = PLAYER_GRID_POSITION_GP
	elif count != 8:
		player_position = maxi(1, (count + 1) / 2)
	player_position = clampi(player_position, 1, ai_entries.size() + 1)

	var grid: Array[Dictionary] = []
	var ai_index: int = 0
	for position_number: int in range(1, ai_entries.size() + 2):
		var entry: Dictionary
		if position_number == player_position:
			entry = _make_player_entry(player_name, active_driver)
		else:
			entry = ai_entries[ai_index]
			ai_index += 1
		entry["grid_position"] = position_number
		entry.erase("qualifying_score")
		grid.append(entry)
	return grid


## Elit yedek boss sırası (oyuncu boss pilotunu kullanıyorsa).
const BOSS_FALLBACKS: Array[String] = ["max_verstappen", "charles_leclerc", "lando_norris", "lewis_hamilton", "george_russell"]


## Boss'u AI listesine yerleştirir: zaten varsa işaretler, yoksa en yavaş AI'ın yerine koyar.
static func _prepare_boss(boss_id: String, player_driver_id: String, ai_entries: Array[Dictionary], all_drivers: Array[Dictionary], pace_max: float) -> Dictionary:
	var chosen: String = boss_id
	if chosen == player_driver_id:
		chosen = ""
		for fallback: String in BOSS_FALLBACKS:
			if fallback != player_driver_id:
				chosen = fallback
				break
	var data: Dictionary = DriverDatabase.get_driver_by_id(chosen)
	if data.is_empty():
		return {}
	var short_code: String = String(data["short_name"])
	var boss: Dictionary = {}
	for entry: Dictionary in ai_entries:
		if String(entry["short_name"]) == short_code:
			boss = entry
	if boss.is_empty():
		for driver: Dictionary in all_drivers:
			if String(driver["short_name"]) == short_code:
				boss = driver.duplicate(true)
		if boss.is_empty():
			boss = {
				"id": "ai_" + short_code.to_lower(), "name": String(data["name"]), "short_name": short_code,
				"team_name": String(data["team_name"]), "primary_color": data["primary_color"], "secondary_color": data["secondary_color"],
				"helmet_color": data["helmet_color"], "is_player": false, "aggression": 0.85, "defend_tendency": 0.8,
			}
		var slowest: int = 0
		for i: int in range(ai_entries.size()):
			if float(ai_entries[i]["skill_pace"]) < float(ai_entries[slowest]["skill_pace"]):
				slowest = i
		ai_entries[slowest] = boss
	boss["is_boss"] = true
	boss["skill_pace"] = pace_max + 0.005
	boss["aggression"] = maxf(float(boss.get("aggression", 0.7)), 0.8)
	boss["defend_tendency"] = maxf(float(boss.get("defend_tendency", 0.6)), 0.75)
	return boss


## Oyuncu girişi: aktif pilot varsa adı onun; takım renkleri ayarı açıksa renkler + kısa kod da.
static func _make_player_entry(player_name: String, active_driver: Dictionary) -> Dictionary:
	var entry: Dictionary = {
		"id": PLAYER_ID,
		"name": player_name if not player_name.strip_edges().is_empty() else "Oyuncu",
		"short_name": PLAYER_SHORT_NAME,
		"team_name": PLAYER_TEAM_NAME,
		# Görsel paket 3: pilot renkleri kapalıysa Tasarım Stüdyosu renkleri.
		"primary_color": CarDesignDatabase.get_color(GameState.car_design, "primary"),
		"secondary_color": CarDesignDatabase.get_color(GameState.car_design, "secondary"),
		"helmet_color": CarDesignDatabase.get_color(GameState.car_design, "helmet"),
		"accent_color": CarDesignDatabase.get_color(GameState.car_design, "accent"),
		"design": CarDesignDatabase.sanitize(GameState.car_design.get("design", {})),
		"driver_id": "",
		"driver_rarity": -1,
		"is_player": true,
		"skill_pace": 1.0,
		"cornering_skill": 1.0,
		"aggression": 0.5,
		"defend_tendency": 0.5,
		"preferred_line": 0.0,
	}
	if active_driver.is_empty():
		return entry
	entry["name"] = String(active_driver.get("name", entry["name"]))
	entry["driver_id"] = String(active_driver.get("id", ""))
	entry["driver_rarity"] = int(active_driver.get("rarity", 0))
	if GameState.use_driver_livery:
		entry["short_name"] = String(active_driver.get("short_name", PLAYER_SHORT_NAME))
		entry["team_name"] = String(active_driver.get("team_name", PLAYER_TEAM_NAME))
		entry["primary_color"] = active_driver.get("primary_color", PLAYER_PRIMARY)
		entry["secondary_color"] = active_driver.get("secondary_color", PLAYER_SECONDARY)
		entry["helmet_color"] = active_driver.get("helmet_color", PLAYER_HELMET)
	return entry


## Oyuncunun seçtiği pilotun koltuğuna yedek: önce gridde olmayan Lawson / Bottas, sonra yedek pilotlar.
## Yedek, koltuğun takımını ve renklerini korur; tempo = takım kademesi + yedeğin kişisel farkı.
static func _make_substitute(seat: Dictionary, ai_entries: Array[Dictionary], all_drivers: Array[Dictionary], player_code: String) -> Dictionary:
	var used: Array[String] = [player_code]
	for entry: Dictionary in ai_entries:
		used.append(String(entry["short_name"]))
	var substitute: Dictionary = {}
	for code: String in SUBSTITUTE_GRID_DRIVERS:
		if used.has(code):
			continue
		for driver: Dictionary in all_drivers:
			if String(driver["short_name"]) == code:
				substitute = driver
		if not substitute.is_empty():
			break
	var tier: float = _get_team_tier(String(seat["team_name"]))
	var pace_offset: float = -0.004
	if substitute.is_empty():
		for reserve: Dictionary in RESERVE_DRIVERS:
			if not used.has(String(reserve["short"])):
				substitute = {
					"id": "ai_" + String(reserve["short"]).to_lower(),
					"name": String(reserve["name"]),
					"short_name": String(reserve["short"]),
					"helmet_color": reserve["helmet"],
					"aggression": float(reserve["aggression"]),
					"defend_tendency": float(reserve["defend"]),
				}
				pace_offset = float(reserve["pace"])
				break
	else:
		pace_offset = float(substitute["skill_pace"]) - _get_team_tier(String(substitute["team_name"]))
	if substitute.is_empty():
		return seat
	return {
		"id": String(substitute["id"]),
		"name": String(substitute["name"]),
		"short_name": String(substitute["short_name"]),
		"team_name": String(seat["team_name"]),
		"primary_color": seat["primary_color"],
		"secondary_color": seat["secondary_color"],
		"helmet_color": substitute["helmet_color"],
		"is_player": false,
		"is_substitute": true,
		"skill_pace": clampf(tier + pace_offset, 0.975, 1.020),
		"aggression": float(substitute["aggression"]),
		"defend_tendency": float(substitute["defend_tendency"]),
	}


static func _get_team_tier(team_name: String) -> float:
	for team: Dictionary in TEAMS:
		if String(team["name"]) == team_name:
			return float(team["tier"])
	return 0.995
