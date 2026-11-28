class_name CrateManager
extends RefCounted
## F1 AutoRace PC — Araç Parçası Kutuları ve F1 Pilot Sandıkları (Aşama 8).
##
## SAF ŞANS KURALI: Garanti / pity / "X açılışta kesin çıkar" sayacı YOKTUR.
## Her açılış önceki açılışlardan tamamen bağımsız bir rastgele çekiliştir.
##
## VIP ŞANSI: Yalnızca Epik / Mitik / Efsanevi oranları (1 + vip_luck) ile NİSPİ ölçeklenir
## (VIP 3: ×1.35 → %0.1 Efsanevi %0.135 olur, %10 olmaz). Oluşan küçük fark en düşük mevcut
## nadirlikten (Sıradan, yoksa Nadir) düşülür; toplam her zaman tam %100'dür.
##
## KUTU ŞEMASI: {id, name, kind ("part" | "driver"), price, currency ("coins" | "diamonds"),
##               odds: [Sıradan, Nadir, Epik, Mitik, Efsanevi] (yüzde), levels: [olası seviyeler],
##               bonus_level, bonus_level_chance, description, accent}

const BULK_COUNT: int = 5
const BULK_DISCOUNT: float = 0.10

const CRATES: Array[Dictionary] = [
	# ------------------------- ARAÇ PARÇASI KUTULARI -------------------------
	{
		"id": "part_standard", "name": "Standart Parça Kutusu", "kind": "part",
		"price": 400, "currency": "coins",
		"odds": [78.0, 18.0, 3.3, 0.6, 0.1],
		"levels": [1], "bonus_level": 2, "bonus_level_chance": 0.08,
		"description": "6 parçadan rastgele biri. Seviye 1 (%8 şansla Seviye 2).",
		"accent": Color(0.62, 0.65, 0.70),
	},
	{
		"id": "part_premium", "name": "Gelişmiş Parça Kutusu", "kind": "part",
		"price": 1100, "currency": "coins",
		"odds": [48.0, 36.0, 12.5, 2.9, 0.6],
		"levels": [1, 2], "bonus_level": 3, "bonus_level_chance": 0.10,
		"description": "6 parçadan rastgele biri. Seviye 1–2 (%10 şansla Seviye 3).",
		"accent": Color(0.20, 0.55, 1.00),
	},
	{
		"id": "part_elite", "name": "Elit Parça Kasası", "kind": "part",
		"price": 55, "currency": "diamonds",
		"odds": [0.0, 52.0, 34.0, 11.0, 3.0],
		"levels": [2], "bonus_level": 3, "bonus_level_chance": 0.15,
		"description": "Sıradan çıkmaz. Seviye 2 (%15 şansla Seviye 3).",
		"accent": Color(0.66, 0.30, 0.95),
	},
	# ------------------------- F1 PİLOT SANDIKLARI -------------------------
	{
		"id": "driver_standard", "name": "Standart Pilot Sandığı", "kind": "driver",
		"price": 600, "currency": "coins",
		"odds": [80.0, 16.5, 2.8, 0.6, 0.1],
		"levels": [], "bonus_level": 0, "bonus_level_chance": 0.0,
		"description": "Gerçek F1 pilotlarından biri. Max Verstappen Efsanevi havuzunda!",
		"accent": Color(0.62, 0.65, 0.70),
	},
	{
		"id": "driver_premium", "name": "Gelişmiş Pilot Sandığı", "kind": "driver",
		"price": 1800, "currency": "coins",
		"odds": [50.0, 36.0, 11.0, 2.5, 0.5],
		"levels": [], "bonus_level": 0, "bonus_level_chance": 0.0,
		"description": "Daha yüksek Nadir / Epik şansı. Kopya pilot ustalığı +1 yapar.",
		"accent": Color(0.20, 0.55, 1.00),
	},
	{
		"id": "driver_champion", "name": "Şampiyon Pilot Sandığı", "kind": "driver",
		"price": 75, "currency": "diamonds",
		"odds": [0.0, 54.0, 33.0, 10.5, 2.5],
		"levels": [], "bonus_level": 0, "bonus_level_chance": 0.0,
		"description": "Sıradan çıkmaz. En yüksek Mitik ve Efsanevi şansı.",
		"accent": Color(1.00, 0.72, 0.10),
	},
]

static var _rng: RandomNumberGenerator = null

## KARİYER PARÇA KUTULARI (2026-11-29, kariyer dengesi): kariyer yarışlarında bölüme göre (6 bölüm) kazanılır,
## mağazada SATILMAZ. Bölüm ilerledikçe daha yüksek seviyeli parça → birleştirmenin üstel maliyeti ileri aşamalarda
## kırılır (hedef: 2. bitiren oyuncu 30. aşamaya ~250 yarışta). Seviye CAREER_CRATE_LEVELS[bölüm], şansla +1.
const CAREER_CRATE_LEVELS: Array[int] = [1, 2, 3, 4, 6, 8]
const CAREER_CRATE_BONUS_CHANCE: float = 0.15
## Nadirlik şansları: Bölüm 1 = Gelişmiş Parça Kutusu oranları, Bölüm 6 = CAREER_CRATE_ODDS_LAST (doğrusal).
const CAREER_CRATE_ODDS: Array[float] = [48.0, 36.0, 12.5, 2.9, 0.6]
const CAREER_CRATE_ODDS_LAST: Array[float] = [10.0, 30.0, 34.0, 18.0, 8.0]


## Bölüm (0..5) için kariyer kutusu kimliği.
static func get_career_crate_id(chapter_index: int) -> String:
	return "part_career_%d" % (clampi(chapter_index, 0, CAREER_CRATE_LEVELS.size() - 1) + 1)


static func _career_crates() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for i: int in range(CAREER_CRATE_LEVELS.size()):
		var level: int = CAREER_CRATE_LEVELS[i]
		result.append({
			"id": "part_career_%d" % (i + 1), "name": "Kariyer Parça Kutusu %d" % (i + 1), "kind": "part",
			"price": 0, "currency": "coins", "shop": false,
			"odds": _career_odds(i),
			"levels": [level], "bonus_level": level + 1, "bonus_level_chance": CAREER_CRATE_BONUS_CHANCE,
			"description": "Kariyer Bölüm %d ödülü: rastgele parça, Seviye %d (%%%d şansla Seviye %d)." % [i + 1, level, roundi(CAREER_CRATE_BONUS_CHANCE * 100.0), level + 1],
			"accent": Color(1.0, 0.55, 0.15),
		})
	return result


static func _all_definitions() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	result.append_array(CRATES)
	result.append_array(_career_crates())
	return result


# ==============================================================================
# SORGULAR
# ==============================================================================
static func get_all_crates() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for crate: Dictionary in _all_definitions():
		result.append(crate.duplicate(true))
	return result


static func get_crate_by_id(crate_id: String) -> Dictionary:
	for crate: Dictionary in _all_definitions():
		if String(crate["id"]) == crate_id:
			return crate.duplicate(true)
	return {}


## Mağazada satılan kutular (kariyer kutuları hariç).
static func get_crates_by_kind(kind: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for crate: Dictionary in CRATES:
		if String(crate["kind"]) == kind and bool(crate.get("shop", true)):
			result.append(crate.duplicate(true))
	return result


static func has_crate(crate_id: String) -> bool:
	return not get_crate_by_id(crate_id).is_empty()


## count adet için toplam fiyat: 5'li alımda %10 indirim (yuvarlanmış).
static func get_bulk_price(crate_id: String, count: int) -> int:
	var crate: Dictionary = get_crate_by_id(crate_id)
	if crate.is_empty():
		return 0
	var total: float = float(crate["price"]) * float(maxi(count, 1))
	if count >= BULK_COUNT:
		total *= 1.0 - BULK_DISCOUNT
	return roundi(total)


static func get_currency_name(currency: String) -> String:
	return "Elmas" if currency == "diamonds" else "Para"


# ==============================================================================
# VIP ŞANSI (NİSPİ, ORANLARI BOZMAZ)
# ==============================================================================
## Rarity -> yüzde (toplam tam 100.0). Epik+ oranları (1 + vip_luck) ile çarpılır,
## fark en düşük mevcut nadirlikten (Sıradan, yoksa Nadir) düşülür.
static func get_effective_odds(crate_id: String, vip_level: int) -> Dictionary:
	var result: Dictionary = {}
	var crate: Dictionary = get_crate_by_id(crate_id)
	if crate.is_empty():
		return result
	var odds: Array = crate["odds"]
	var luck: float = _get_vip_luck(vip_level)
	var extra: float = 0.0
	for rarity: int in GameConstants.Rarity.values():
		var base_value: float = float(odds[rarity])
		if rarity >= GameConstants.Rarity.EPIC:
			var scaled: float = base_value * (1.0 + luck)
			extra += scaled - base_value
			result[rarity] = scaled
		else:
			result[rarity] = base_value
	var lowest: int = GameConstants.Rarity.COMMON if float(result[GameConstants.Rarity.COMMON]) > 0.0 else GameConstants.Rarity.RARE
	result[lowest] = maxf(float(result[lowest]) - extra, 0.0)
	# Kayan nokta artığını en düşük nadirlikte düzelt: toplam tam 100.0.
	var total: float = 0.0
	for rarity: int in GameConstants.Rarity.values():
		total += float(result[rarity])
	result[lowest] = float(result[lowest]) + (100.0 - total)
	return result


## Arayüz için "%0.1", "%78", "%0.135" biçimi (gerektiği kadar ondalık, en fazla 3).
static func format_odds(percent: float) -> String:
	if percent <= 0.0:
		return "%0"
	var text: String
	if absf(percent - roundf(percent)) < 0.0005:
		text = "%d" % roundi(percent)
	elif absf(percent * 10.0 - roundf(percent * 10.0)) < 0.005:
		text = "%.1f" % percent
	elif absf(percent * 100.0 - roundf(percent * 100.0)) < 0.05:
		text = "%.2f" % percent
	else:
		text = "%.3f" % percent
	return "%" + text


# ==============================================================================
# ÇEKİLİŞ (SAF RNG — sayaç / garanti yok)
# ==============================================================================
## Dönen: {crate_id, kind ("part" | "driver"), rarity, part_type, level, driver_id}
## (Parça değilse part_type = -1, level = 0; pilot değilse driver_id = "".)
static func roll_crate_reward(crate_id: String, vip_level: int, rng: RandomNumberGenerator = null) -> Dictionary:
	var generator: RandomNumberGenerator = rng if rng != null else _get_rng()
	var crate: Dictionary = get_crate_by_id(crate_id)
	var reward: Dictionary = {"crate_id": crate_id, "kind": "", "rarity": 0, "part_type": -1, "level": 0, "driver_id": ""}
	if crate.is_empty():
		return reward
	var rarity: int = _roll_rarity(get_effective_odds(crate_id, vip_level), generator)
	reward["kind"] = String(crate["kind"])
	reward["rarity"] = rarity

	if String(crate["kind"]) == "part":
		var types: Array = GameConstants.PartType.values()
		reward["part_type"] = int(types[generator.randi_range(0, types.size() - 1)])
		var levels: Array = crate["levels"]
		var level: int = int(levels[generator.randi_range(0, levels.size() - 1)]) if not levels.is_empty() else 1
		if generator.randf() < float(crate["bonus_level_chance"]):
			level = int(crate["bonus_level"])
		reward["level"] = clampi(level, GameConstants.MIN_PART_LEVEL, GameConstants.MAX_PART_LEVEL)
	else:
		var pool: Array[Dictionary] = DriverDatabase.get_drivers_by_rarity(rarity)
		var fallback: int = rarity
		while pool.is_empty() and fallback > 0:
			fallback -= 1
			pool = DriverDatabase.get_drivers_by_rarity(fallback)
		if not pool.is_empty():
			var driver: Dictionary = pool[generator.randi_range(0, pool.size() - 1)]
			reward["driver_id"] = String(driver["id"])
			reward["rarity"] = int(driver["rarity"])
	return reward


static func _roll_rarity(odds: Dictionary, generator: RandomNumberGenerator) -> int:
	var roll: float = generator.randf() * 100.0
	var cumulative: float = 0.0
	var last_valid: int = GameConstants.Rarity.COMMON
	for rarity: int in GameConstants.Rarity.values():
		var chance: float = float(odds.get(rarity, 0.0))
		if chance <= 0.0:
			continue
		last_valid = rarity
		cumulative += chance
		if roll < cumulative:
			return rarity
	return last_valid


static func _get_vip_luck(vip_level: int) -> float:
	var level: int = clampi(vip_level, 0, GameConstants.MAX_VIP_LEVEL)
	if GameConstants.VIP_DATA.has(level):
		return maxf(float((GameConstants.VIP_DATA[level] as Dictionary).get("rarity_luck_bonus", 0.0)), 0.0)
	return 0.0


static func _get_rng() -> RandomNumberGenerator:
	if _rng == null:
		_rng = RandomNumberGenerator.new()
		_rng.randomize()
	return _rng


## Bölüm i (0..5) kariyer kutusu nadirlik şansları: ilk ve son bölüm oranları arasında doğrusal.
static func _career_odds(chapter_index: int) -> Array:
	var t: float = float(chapter_index) / float(maxi(CAREER_CRATE_LEVELS.size() - 1, 1))
	var odds: Array = []
	for r: int in range(CAREER_CRATE_ODDS.size()):
		odds.append(snappedf(lerpf(CAREER_CRATE_ODDS[r], CAREER_CRATE_ODDS_LAST[r], t), 0.1))
	return odds
