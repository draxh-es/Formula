class_name DriverDatabase
extends RefCounted
## F1 AutoRace PC — Gerçek F1 pilotları veritabanı, özel yetenekler ve ustalık (Aşama 7).
##
## Kadro: spec'teki 20 pilot (3 Efsanevi, 3 Mitik, 4 Epik, 5 Nadir, 5 Sıradan) + önceki sürümden
## korunan 2 ek Sıradan pilot (Arvid Lindblad, Sergio Pérez) = 22 pilot.
##
## PİLOT ŞEMASI:
##   id, name, short_name, team_name, rarity, base_pr, primary_color, secondary_color, helmet_color,
##   all_stat_bonus (tüm statlara oran, ör. 0.032 = +%3.2), special_name, special_desc,
##   bonuses: {top_speed_add, accel_add, corner_grip_add, late_braking_add, lateral_agility_add,
##             slipstream_mult_add, overtake_duration_add, overtake_cooldown_mult, kerb_loss_mult,
##             contact_loss_mult, tire_wear_mult, clean_air_add, start_launch_mult, on_overtake_boost_pct}
##
## all_stat_bonus şu statlara çarpan olarak uygulanır: top_speed, acceleration, corner_grip, braking,
## lateral_agility, ers_power (GameState.calculate_base_car_stats birleştirir).
##
## USTALIK (1 → 5): Aşama 8 sandıklarından aynı pilot tekrar çıkınca +1. Her seviye tüm bonusları
## nispi +%8 iyileştirir (Sv.5 = ×1.32), PR'ı +%2 artırır. Sv.5'te kopya → Para tazminatı.

const STARTER_DRIVER_ID: String = "oliver_bearman"
const BEST_DRIVER_ID: String = "max_verstappen"
const MASTERY_MIN: int = 1
const MASTERY_MAX: int = 5
## Her ustalık seviyesinde bonuslara nispi iyileştirme.
const MASTERY_BONUS_STEP: float = 0.08
## Her ustalık seviyesinde PR artışı (oran).
const MASTERY_PR_STEP: float = 0.02
## Sv.5 pilot tekrar çıkarsa nadirliğe göre Para tazminatı (Sıradan → Efsanevi).
const DUPLICATE_COMPENSATION: Array[int] = [150, 350, 800, 2000, 5000]
## all_stat_bonus'un uygulandığı statlar.
const ALL_STAT_KEYS: Array[String] = ["top_speed", "acceleration", "corner_grip", "braking", "lateral_agility", "ers_power"]
## Piastri "Soğukkanlı Geçiş" süresi.
const ON_OVERTAKE_BOOST_TIME: float = 0.5
## Start kalkış bonusunun süresi (yarış saati).
const START_LAUNCH_TIME: float = 4.0

const NEUTRAL_BONUSES: Dictionary = {
	"top_speed_add": 0.0,
	"accel_add": 0.0,
	"corner_grip_add": 0.0,
	"late_braking_add": 0.0,
	"lateral_agility_add": 0.0,
	"slipstream_mult_add": 0.0,
	"overtake_duration_add": 0.0,
	"overtake_cooldown_mult": 1.0,
	"kerb_loss_mult": 1.0,
	"contact_loss_mult": 1.0,
	"tire_wear_mult": 1.0,
	"clean_air_add": 0.0,
	"start_launch_mult": 1.0,
	"on_overtake_boost_pct": 0.0,
}

## Çarpan anahtarları (1.0 nötr); diğerleri toplamsal (0.0 nötr).
const MULTIPLIER_KEYS: Array[String] = ["overtake_cooldown_mult", "kerb_loss_mult", "contact_loss_mult", "tire_wear_mult", "start_launch_mult"]

const DRIVERS: Array[Dictionary] = [
	# ============================== EFSANEVİ ==============================
	{
		"id": "max_verstappen", "name": "Max Verstappen", "short_name": "VER", "team_name": "Red Bull Racing",
		"rarity": 4, "base_pr": 100,
		"primary_color": Color(0.05, 0.10, 0.33), "secondary_color": Color(0.86, 0.06, 0.14), "helmet_color": Color(0.15, 0.30, 0.90),
		"all_stat_bonus": 0.032,
		"special_name": "Geç Frenleme Ustası",
		"special_desc": "Viraj girişlerinde %24 daha geç frenler, viraj içinde +%2.8 hız korur ve bordürlerdeki hız kaybını %35 azaltır. Fren bölgesinden sonra viraj çıkışında daha diri hızlanır.",
		"bonuses": {"late_braking_add": 0.24, "corner_grip_add": 0.028, "kerb_loss_mult": 0.65},
	},
	{
		"id": "lewis_hamilton", "name": "Lewis Hamilton", "short_name": "HAM", "team_name": "Ferrari",
		"rarity": 4, "base_pr": 95,
		"primary_color": Color(0.86, 0.0, 0.0), "secondary_color": Color(1.0, 0.86, 0.0), "helmet_color": Color(0.85, 0.75, 0.15),
		"all_stat_bonus": 0.022,
		"special_name": "Lastik Fısıldayan",
		"special_desc": "Lastik aşınmasını %18 azaltır (Aşama 12 GP stratejisinde büyük avantaj). Önünde 25 m içinde araç yokken temiz havada +%1.5 ekstra tempo.",
		"bonuses": {"tire_wear_mult": 0.82, "clean_air_add": 0.015},
	},
	{
		"id": "fernando_alonso", "name": "Fernando Alonso", "short_name": "ALO", "team_name": "Aston Martin",
		"rarity": 4, "base_pr": 93,
		"primary_color": Color(0.0, 0.40, 0.30), "secondary_color": Color(0.80, 0.95, 0.20), "helmet_color": Color(0.15, 0.35, 0.85),
		"all_stat_bonus": 0.020,
		"special_name": "Savunma Stratejisti",
		"special_desc": "Yan yana temaslarda hız kaybını %45 azaltır. Hava koridoru ve Overtake/DRS verimliliği +%18 (koridor etkisi +%18, Overtake süresi +0.54 sn).",
		"bonuses": {"contact_loss_mult": 0.55, "slipstream_mult_add": 0.18, "overtake_duration_add": 0.54},
	},
	# ============================== MİTİK ==============================
	{
		"id": "charles_leclerc", "name": "Charles Leclerc", "short_name": "LEC", "team_name": "Ferrari",
		"rarity": 3, "base_pr": 88,
		"primary_color": Color(0.86, 0.0, 0.0), "secondary_color": Color(1.0, 0.86, 0.0), "helmet_color": Color(0.95, 0.95, 0.98),
		"all_stat_bonus": 0.016,
		"special_name": "Monako Apeksi",
		"special_desc": "Viraj çıkışı ivmelenmesi +%4.0 ve viraj girişinde %10 daha geç frenleme.",
		"bonuses": {"accel_add": 0.040, "late_braking_add": 0.10},
	},
	{
		"id": "lando_norris", "name": "Lando Norris", "short_name": "NOR", "team_name": "McLaren",
		"rarity": 3, "base_pr": 87,
		"primary_color": Color(1.0, 0.50, 0.0), "secondary_color": Color(0.08, 0.09, 0.11), "helmet_color": Color(0.95, 0.85, 0.1),
		"all_stat_bonus": 0.015,
		"special_name": "Düzlük Temposu",
		"special_desc": "Düzlük maksimum hızı +%1.4 ve Overtake/DRS süresi +0.35 sn.",
		"bonuses": {"top_speed_add": 0.014, "overtake_duration_add": 0.35},
	},
	{
		"id": "oscar_piastri", "name": "Oscar Piastri", "short_name": "PIA", "team_name": "McLaren",
		"rarity": 3, "base_pr": 85,
		"primary_color": Color(1.0, 0.50, 0.0), "secondary_color": Color(0.08, 0.09, 0.11), "helmet_color": Color(0.95, 0.95, 0.98),
		"all_stat_bonus": 0.014,
		"special_name": "Soğukkanlı Geçiş",
		"special_desc": "Her sollamadan sonra 0.5 sn boyunca gerçekçi +%4.0 ek ivme.",
		"bonuses": {"on_overtake_boost_pct": 0.040},
	},
	# ============================== EPİK ==============================
	{
		"id": "george_russell", "name": "George Russell", "short_name": "RUS", "team_name": "Mercedes",
		"rarity": 2, "base_pr": 80,
		"primary_color": Color(0.72, 0.74, 0.78), "secondary_color": Color(0.0, 0.82, 0.74), "helmet_color": Color(0.1, 0.1, 0.12),
		"all_stat_bonus": 0.011,
		"special_name": "Hassas Çizgi",
		"special_desc": "Direksiyon çevikliği +%6.0 ve bordürlerdeki hız kaybı %25 daha az.",
		"bonuses": {"lateral_agility_add": 0.06, "kerb_loss_mult": 0.75},
	},
	{
		"id": "carlos_sainz", "name": "Carlos Sainz", "short_name": "SAI", "team_name": "Williams",
		"rarity": 2, "base_pr": 79,
		"primary_color": Color(0.0, 0.32, 0.80), "secondary_color": Color(0.95, 0.96, 0.98), "helmet_color": Color(0.9, 0.1, 0.1),
		"all_stat_bonus": 0.010,
		"special_name": "Pürüzsüz Fren",
		"special_desc": "Viraj girişinde %9 daha geç frenleme ve ERS/Overtake bekleme süresi %12 daha kısa.",
		"bonuses": {"late_braking_add": 0.09, "overtake_cooldown_mult": 0.88},
	},
	{
		"id": "kimi_antonelli", "name": "Kimi Antonelli", "short_name": "ANT", "team_name": "Mercedes",
		"rarity": 2, "base_pr": 77,
		"primary_color": Color(0.72, 0.74, 0.78), "secondary_color": Color(0.0, 0.82, 0.74), "helmet_color": Color(0.0, 0.82, 0.74),
		"all_stat_bonus": 0.009,
		"special_name": "Genç Refleks",
		"special_desc": "Start kalkış ivmesi +%7.0 (ilk 4 sn) ve direksiyon çevikliği +%5.0.",
		"bonuses": {"start_launch_mult": 1.07, "lateral_agility_add": 0.05},
	},
	{
		"id": "pierre_gasly", "name": "Pierre Gasly", "short_name": "GAS", "team_name": "Alpine",
		"rarity": 2, "base_pr": 75,
		"primary_color": Color(0.0, 0.45, 0.90), "secondary_color": Color(1.0, 0.45, 0.75), "helmet_color": Color(0.1, 0.2, 0.55),
		"all_stat_bonus": 0.008,
		"special_name": "Hava Koridoru Avcısı",
		"special_desc": "Hava koridoru çekim gücü +%20.",
		"bonuses": {"slipstream_mult_add": 0.20},
	},
	# ============================== NADİR ==============================
	{
		"id": "alex_albon", "name": "Alex Albon", "short_name": "ALB", "team_name": "Williams",
		"rarity": 1, "base_pr": 68,
		"primary_color": Color(0.0, 0.32, 0.80), "secondary_color": Color(0.95, 0.96, 0.98), "helmet_color": Color(0.0, 0.55, 0.9),
		"all_stat_bonus": 0.006,
		"special_name": "Lastik Koruyucu",
		"special_desc": "Lastik ömrü +%8 (aşınma ~%7.5 daha az).",
		"bonuses": {"tire_wear_mult": 0.925},
	},
	{
		"id": "yuki_tsunoda", "name": "Yuki Tsunoda", "short_name": "TSU", "team_name": "Racing Bulls",
		"rarity": 1, "base_pr": 67,
		"primary_color": Color(0.92, 0.93, 0.97), "secondary_color": Color(0.15, 0.30, 0.90), "helmet_color": Color(0.95, 0.2, 0.3),
		"all_stat_bonus": 0.006,
		"special_name": "Cesur Fren",
		"special_desc": "Viraj girişinde %5 daha geç frenleme.",
		"bonuses": {"late_braking_add": 0.05},
	},
	{
		"id": "nico_hulkenberg", "name": "Nico Hülkenberg", "short_name": "HUL", "team_name": "Sauber",
		"rarity": 1, "base_pr": 66,
		"primary_color": Color(0.0, 0.78, 0.30), "secondary_color": Color(0.08, 0.08, 0.09), "helmet_color": Color(0.95, 0.95, 0.98),
		"all_stat_bonus": 0.005,
		"special_name": "Tecrübeli Kalkış",
		"special_desc": "Start kalkış ivmesi +%4.0 (ilk 4 sn).",
		"bonuses": {"start_launch_mult": 1.04},
	},
	{
		"id": "esteban_ocon", "name": "Esteban Ocon", "short_name": "OCO", "team_name": "Haas",
		"rarity": 1, "base_pr": 65,
		"primary_color": Color(0.93, 0.93, 0.95), "secondary_color": Color(0.80, 0.10, 0.10), "helmet_color": Color(0.95, 0.4, 0.7),
		"all_stat_bonus": 0.005,
		"special_name": "Savunma Duvarı",
		"special_desc": "Temas dayanıklılığı +%20 (yan yana temas hız kaybı %20 daha az).",
		"bonuses": {"contact_loss_mult": 0.80},
	},
	{
		"id": "liam_lawson", "name": "Liam Lawson", "short_name": "LAW", "team_name": "Racing Bulls",
		"rarity": 1, "base_pr": 64,
		"primary_color": Color(0.92, 0.93, 0.97), "secondary_color": Color(0.15, 0.30, 0.90), "helmet_color": Color(0.1, 0.1, 0.12),
		"all_stat_bonus": 0.005,
		"special_name": "Hızlı Şarj",
		"special_desc": "Overtake/DRS bekleme süresi %8 daha kısa.",
		"bonuses": {"overtake_cooldown_mult": 0.92},
	},
	# ============================== SIRADAN ==============================
	{
		"id": "oliver_bearman", "name": "Oliver Bearman", "short_name": "BEA", "team_name": "Haas",
		"rarity": 0, "base_pr": 55,
		"primary_color": Color(0.93, 0.93, 0.95), "secondary_color": Color(0.80, 0.10, 0.10), "helmet_color": Color(0.9, 0.9, 0.95),
		"all_stat_bonus": 0.002,
		"special_name": "Temiz Başlangıç",
		"special_desc": "Başlangıç pilotu: özel pasif yetenek yok.",
		"bonuses": {},
	},
	{
		"id": "lance_stroll", "name": "Lance Stroll", "short_name": "STR", "team_name": "Aston Martin",
		"rarity": 0, "base_pr": 56,
		"primary_color": Color(0.0, 0.40, 0.30), "secondary_color": Color(0.80, 0.95, 0.20), "helmet_color": Color(0.95, 0.95, 0.98),
		"all_stat_bonus": 0.003,
		"special_name": "Güçlü Start",
		"special_desc": "Start kalkış ivmesi +%2 (ilk 4 sn).",
		"bonuses": {"start_launch_mult": 1.02},
	},
	{
		"id": "franco_colapinto", "name": "Franco Colapinto", "short_name": "COL", "team_name": "Alpine",
		"rarity": 0, "base_pr": 55,
		"primary_color": Color(0.0, 0.45, 0.90), "secondary_color": Color(1.0, 0.45, 0.75), "helmet_color": Color(0.5, 0.75, 0.95),
		"all_stat_bonus": 0.002,
		"special_name": "Çevik Eller",
		"special_desc": "Direksiyon çevikliği +%2.",
		"bonuses": {"lateral_agility_add": 0.02},
	},
	{
		"id": "gabriel_bortoleto", "name": "Gabriel Bortoleto", "short_name": "BOR", "team_name": "Sauber",
		"rarity": 0, "base_pr": 54,
		"primary_color": Color(0.0, 0.78, 0.30), "secondary_color": Color(0.08, 0.08, 0.09), "helmet_color": Color(0.1, 0.6, 0.3),
		"all_stat_bonus": 0.002,
		"special_name": "Lastik Hassasiyeti",
		"special_desc": "Lastik ömrü +%3.",
		"bonuses": {"tire_wear_mult": 0.97},
	},
	{
		"id": "isack_hadjar", "name": "Isack Hadjar", "short_name": "HAD", "team_name": "Racing Bulls",
		"rarity": 0, "base_pr": 54,
		"primary_color": Color(0.92, 0.93, 0.97), "secondary_color": Color(0.15, 0.30, 0.90), "helmet_color": Color(0.95, 0.95, 0.98),
		"all_stat_bonus": 0.002,
		"special_name": "Atak Çıkışı",
		"special_desc": "İvmelenme +%1.5.",
		"bonuses": {"accel_add": 0.015},
	},
	# ---- Önceki sürümden korunan ek pilotlar ----
	{
		"id": "arvid_lindblad", "name": "Arvid Lindblad", "short_name": "LIN", "team_name": "Racing Bulls",
		"rarity": 0, "base_pr": 53,
		"primary_color": Color(0.92, 0.93, 0.97), "secondary_color": Color(0.15, 0.30, 0.90), "helmet_color": Color(0.95, 0.85, 0.1),
		"all_stat_bonus": 0.002,
		"special_name": "Çaylak Hevesi",
		"special_desc": "Start kalkış ivmesi +%5 (ilk 4 sn).",
		"bonuses": {"start_launch_mult": 1.05},
	},
	{
		"id": "sergio_perez", "name": "Sergio Pérez", "short_name": "PER", "team_name": "Cadillac",
		"rarity": 0, "base_pr": 56,
		"primary_color": Color(0.08, 0.08, 0.09), "secondary_color": Color(0.93, 0.93, 0.95), "helmet_color": Color(0.1, 0.2, 0.6),
		"all_stat_bonus": 0.003,
		"special_name": "Lastik Yönetimi",
		"special_desc": "Lastik aşınması %10 daha az.",
		"bonuses": {"tire_wear_mult": 0.90},
	},
]


# ==============================================================================
# SORGULAR
# ==============================================================================
## PR'a göre azalan sırada tüm pilotlar (Max Verstappen #1). Her kayda "rank" ve tam "bonuses" eklenir.
static func get_all_drivers() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for driver: Dictionary in DRIVERS:
		result.append(_complete(driver))
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["base_pr"]) != int(b["base_pr"]):
			return int(a["base_pr"]) > int(b["base_pr"])
		if int(a["rarity"]) != int(b["rarity"]):
			return int(a["rarity"]) > int(b["rarity"])
		return String(a["name"]) < String(b["name"]))
	for i: int in range(result.size()):
		result[i]["rank"] = i + 1
	return result


static func get_driver_by_id(driver_id: String) -> Dictionary:
	for driver: Dictionary in DRIVERS:
		if String(driver["id"]) == driver_id:
			return _complete(driver)
	return {}


static func get_drivers_by_rarity(rarity: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for driver: Dictionary in get_all_drivers():
		if int(driver["rarity"]) == rarity:
			result.append(driver)
	return result


static func has_driver(driver_id: String) -> bool:
	for driver: Dictionary in DRIVERS:
		if String(driver["id"]) == driver_id:
			return true
	return false


static func get_driver_count() -> int:
	return DRIVERS.size()


static func get_rank(driver_id: String) -> int:
	for driver: Dictionary in get_all_drivers():
		if String(driver["id"]) == driver_id:
			return int(driver["rank"])
	return 0


static func find_by_short_name(short_name: String) -> Dictionary:
	for driver: Dictionary in DRIVERS:
		if String(driver["short_name"]) == short_name:
			return _complete(driver)
	return {}


# ==============================================================================
# USTALIK VE ETKİLİ BONUSLAR
# ==============================================================================
## Ustalık seviyesine göre iyileştirilmiş bonuslar. Dönen sözlük tüm NEUTRAL_BONUSES anahtarlarını +
## "all_stat_bonus" ve "mastery_level" içerir. Her seviye nötrden sapmayı nispi +%8 büyütür.
static func get_driver_effective_bonuses(driver_id: String, mastery_level: int = 1) -> Dictionary:
	var result: Dictionary = NEUTRAL_BONUSES.duplicate()
	result["all_stat_bonus"] = 0.0
	result["mastery_level"] = clampi(mastery_level, MASTERY_MIN, MASTERY_MAX)
	var driver: Dictionary = get_driver_by_id(driver_id)
	if driver.is_empty():
		return result
	var factor: float = get_mastery_factor(mastery_level)
	result["all_stat_bonus"] = float(driver["all_stat_bonus"]) * factor
	var bonuses: Dictionary = driver["bonuses"]
	for key: String in NEUTRAL_BONUSES.keys():
		var neutral: float = float(NEUTRAL_BONUSES[key])
		var value: float = float(bonuses.get(key, neutral))
		result[key] = neutral + (value - neutral) * factor
	return result


## Ustalık çarpanı: Sv.1 = 1.00, Sv.5 = 1.32.
static func get_mastery_factor(mastery_level: int) -> float:
	return 1.0 + MASTERY_BONUS_STEP * float(clampi(mastery_level, MASTERY_MIN, MASTERY_MAX) - 1)


## PR: Sv.1 = base_pr, her ustalık seviyesi +%2 (Max Verstappen Sv.5 = 108).
static func get_driver_pr(driver_id: String, mastery_level: int = 1) -> int:
	var driver: Dictionary = get_driver_by_id(driver_id)
	if driver.is_empty():
		return 0
	return roundi(float(driver["base_pr"]) * (1.0 + MASTERY_PR_STEP * float(clampi(mastery_level, MASTERY_MIN, MASTERY_MAX) - 1)))


static func get_duplicate_compensation(rarity: int) -> int:
	return DUPLICATE_COMPENSATION[clampi(rarity, 0, DUPLICATE_COMPENSATION.size() - 1)]


# ==============================================================================
# OKUNAKLI METİNLER
# ==============================================================================
## "Tüm Statlar +%3.2"
static func get_all_stat_text(driver_id: String, mastery_level: int = 1) -> String:
	var bonuses: Dictionary = get_driver_effective_bonuses(driver_id, mastery_level)
	return "Tüm Statlar +%s" % _pct(float(bonuses["all_stat_bonus"]))


## Özel yeteneğin ustalığa göre güncel sayısal satırları.
static func get_special_lines(driver_id: String, mastery_level: int = 1) -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray()
	var b: Dictionary = get_driver_effective_bonuses(driver_id, mastery_level)
	if float(b["late_braking_add"]) > 0.0:
		lines.append("Geç frenleme +%s (fren gücü)" % _pct(float(b["late_braking_add"])))
	if float(b["corner_grip_add"]) > 0.0:
		lines.append("Viraj içi hız koruması +%s" % _pct(float(b["corner_grip_add"])))
	if float(b["top_speed_add"]) > 0.0:
		lines.append("Düzlük maks hızı +%s" % _pct(float(b["top_speed_add"])))
	if float(b["accel_add"]) > 0.0:
		lines.append("İvmelenme +%s" % _pct(float(b["accel_add"])))
	if float(b["lateral_agility_add"]) > 0.0:
		lines.append("Direksiyon çevikliği +%s" % _pct(float(b["lateral_agility_add"])))
	if float(b["slipstream_mult_add"]) > 0.0:
		lines.append("Hava koridoru gücü +%s" % _pct(float(b["slipstream_mult_add"])))
	if float(b["overtake_duration_add"]) > 0.0:
		lines.append("Overtake/DRS süresi +%s sn" % _num(float(b["overtake_duration_add"])))
	if float(b["overtake_cooldown_mult"]) < 1.0:
		lines.append("Overtake bekleme süresi -%s" % _pct(1.0 - float(b["overtake_cooldown_mult"])))
	if float(b["kerb_loss_mult"]) < 1.0:
		lines.append("Bordür hız kaybı -%s" % _pct(1.0 - float(b["kerb_loss_mult"])))
	if float(b["contact_loss_mult"]) < 1.0:
		lines.append("Temas hız kaybı -%s" % _pct(1.0 - float(b["contact_loss_mult"])))
	if float(b["tire_wear_mult"]) < 1.0:
		lines.append("Lastik aşınması -%s" % _pct(1.0 - float(b["tire_wear_mult"])))
	if float(b["clean_air_add"]) > 0.0:
		lines.append("Temiz havada tempo +%s" % _pct(float(b["clean_air_add"])))
	if float(b["start_launch_mult"]) > 1.0:
		lines.append("Start kalkış ivmesi +%s (ilk %d sn)" % [_pct(float(b["start_launch_mult"]) - 1.0), roundi(START_LAUNCH_TIME)])
	if float(b["on_overtake_boost_pct"]) > 0.0:
		lines.append("Sollama sonrası %s sn +%s ivme" % [_num(ON_OVERTAKE_BOOST_TIME), _pct(float(b["on_overtake_boost_pct"]))])
	return lines


## Kısa ad: "M. Verstappen"
static func get_short_display_name(driver: Dictionary) -> String:
	var full: String = String(driver.get("name", ""))
	var parts: PackedStringArray = full.split(" ", false)
	if parts.size() < 2:
		return full
	return "%s. %s" % [parts[0].substr(0, 1), " ".join(parts.slice(1))]


# ==============================================================================
# İÇ YARDIMCILAR
# ==============================================================================
## Sabit kaydı kopyalar ve eksik bonus anahtarlarını nötr değerle doldurur.
static func _complete(driver: Dictionary) -> Dictionary:
	var result: Dictionary = driver.duplicate(true)
	var bonuses: Dictionary = NEUTRAL_BONUSES.duplicate()
	var own: Dictionary = driver.get("bonuses", {})
	for key: String in own.keys():
		bonuses[key] = own[key]
	result["bonuses"] = bonuses
	return result


static func _pct(value: float) -> String:
	return "%" + _num(absf(value) * 100.0)


static func _num(value: float) -> String:
	if absf(value - roundf(value)) < 0.05:
		return "%d" % roundi(value)
	if absf(value * 10.0 - roundf(value * 10.0)) < 0.05:
		return "%.1f" % value
	return "%.2f" % value
