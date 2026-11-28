class_name RaceRewardCalculator
extends RefCounted
## F1 AutoRace PC — Yarış sonu ödül ekonomisi (Aşama 8).
##
## Normal Yarış (5 tur / 8 araç) ve Gerçek GP (40–60 tur / 22 araç) için Para, Elmas ve ücretsiz
## kutu/sandık hesabı. GP, uzunluğu ve zorluğu nedeniyle Normal yarışın ~4x–6x Parasını verir.
## Ücretsiz kutu şansları bağımsız rastgele çekilişlerdir (garanti/pity sayacı yok).
##
## Para sırası: (sıralama + sollama + en hızlı tur) × lig çarpanı = lig dahil ara toplam;
## VIP para çarpanından gelen ek para ayrıca vip_bonus_coins olarak raporlanır.

const NORMAL_POSITION_COINS: Array[int] = [450, 340, 260, 200, 160, 130, 110, 90]
const NORMAL_OVERTAKE_COINS: int = 15
const NORMAL_OVERTAKE_CAP: int = 150
const NORMAL_FASTEST_LAP_COINS: int = 60
const NORMAL_DIAMONDS: Array[int] = [6, 4, 2]
## Kariyer yarışı para çarpanı: 1 + bu · (aşama − 1)  (2026-11-29 kariyer dengesi).
const CAREER_COIN_GROWTH: float = 0.05

const GP_OVERTAKE_COINS: int = 25
const GP_OVERTAKE_CAP: int = 500
const GP_FASTEST_LAP_COINS: int = 250

static var _rng: RandomNumberGenerator = null


## race_summary: {mode: "normal" | "gp" (ya da "grand_prix"), finish_position, car_count, total_laps,
##                overtake_count, had_fastest_lap, career_stage (kariyer yarışında aşama, yoksa 0)}
## vip_bonuses: GameState.get_vip_bonuses() (coin_multiplier)
## league_data: GameState.get_current_league() (reward_multiplier)
## Dönen: {base_coins, overtake_coins, fastest_lap_coins, league_bonus_coins, vip_bonus_coins,
##         total_coins, diamonds, crates_earned: Array[String], mode, finish_position,
##         league_multiplier, vip_multiplier}
static func calculate_rewards(race_summary: Dictionary, vip_bonuses: Dictionary, league_data: Dictionary, rng: RandomNumberGenerator = null) -> Dictionary:
	var generator: RandomNumberGenerator = rng if rng != null else _get_rng()
	var mode: String = String(race_summary.get("mode", "normal"))
	var is_gp: bool = mode == "gp" or mode == "grand_prix"
	var position: int = maxi(int(race_summary.get("finish_position", 8)), 1)
	var overtakes: int = maxi(int(race_summary.get("overtake_count", 0)), 0)
	var had_fastest_lap: bool = bool(race_summary.get("had_fastest_lap", false))

	var base_coins: int
	var overtake_coins: int
	var fastest_lap_coins: int = 0
	var diamonds: int
	var crates: Array[String] = []

	if is_gp:
		base_coins = get_gp_position_coins(position)
		overtake_coins = mini(overtakes * GP_OVERTAKE_COINS, GP_OVERTAKE_CAP)
		if had_fastest_lap:
			fastest_lap_coins = GP_FASTEST_LAP_COINS
		diamonds = get_gp_diamonds(position)
		if position <= 3:
			crates.append("part_premium")
			crates.append("part_premium")
			crates.append("driver_premium")
		elif position <= 10:
			crates.append("part_premium")
			crates.append("driver_standard")
		else:
			crates.append("part_standard")
			if generator.randf() < 0.50:
				crates.append("driver_standard")
	else:
		base_coins = NORMAL_POSITION_COINS[clampi(position, 1, NORMAL_POSITION_COINS.size()) - 1]
		overtake_coins = mini(overtakes * NORMAL_OVERTAKE_COINS, NORMAL_OVERTAKE_CAP)
		if had_fastest_lap:
			fastest_lap_coins = NORMAL_FASTEST_LAP_COINS
		diamonds = NORMAL_DIAMONDS[position - 1] if position <= NORMAL_DIAMONDS.size() else 0
		if position == 1:
			crates.append("part_standard")
			if generator.randf() < 0.40:
				crates.append("driver_standard")
		elif position <= 3:
			crates.append("part_standard")
			if generator.randf() < 0.20:
				crates.append("driver_standard")
		elif generator.randf() < 0.45:
			crates.append("part_standard")

	# Kariyer yarışı: para aşamayla artar, parça kutusu bölümün kariyer kutusudur (daha yüksek seviye).
	var career_stage: int = int(race_summary.get("career_stage", 0))
	if not is_gp and career_stage > 0:
		var career_crate: String = CrateManager.get_career_crate_id(CareerDatabase.get_chapter_index(career_stage))
		for i: int in range(crates.size()):
			if crates[i] == "part_standard":
				crates[i] = career_crate
		var stage_mult: float = 1.0 + CAREER_COIN_GROWTH * float(career_stage - 1)
		base_coins = roundi(float(base_coins) * stage_mult)
		overtake_coins = roundi(float(overtake_coins) * stage_mult)
		fastest_lap_coins = roundi(float(fastest_lap_coins) * stage_mult)

	var raw_total: int = base_coins + overtake_coins + fastest_lap_coins
	var league_multiplier: float = maxf(float(league_data.get("reward_multiplier", 1.0)), 0.0)
	var vip_multiplier: float = maxf(float(vip_bonuses.get("coin_multiplier", 1.0)), 0.0)
	var with_league: int = roundi(float(raw_total) * league_multiplier)
	var total_coins: int = roundi(float(with_league) * vip_multiplier)

	return {
		"mode": "gp" if is_gp else "normal",
		"finish_position": position,
		"base_coins": base_coins,
		"overtake_coins": overtake_coins,
		"fastest_lap_coins": fastest_lap_coins,
		"league_bonus_coins": with_league - raw_total,
		"vip_bonus_coins": total_coins - with_league,
		"total_coins": total_coins,
		"diamonds": diamonds,
		"crates_earned": crates,
		"league_multiplier": league_multiplier,
		"vip_multiplier": vip_multiplier,
	}


## GP sıralama parası: 1. 2800, 2. 2200, 3. 1800, 4.–10. 1500 → 900, 11.–22. 750 → 450 (doğrusal).
static func get_gp_position_coins(position: int) -> int:
	match position:
		1:
			return 2800
		2:
			return 2200
		3:
			return 1800
	if position <= 10:
		return roundi(lerpf(1500.0, 900.0, float(position - 4) / 6.0))
	return roundi(lerpf(750.0, 450.0, float(clampi(position, 11, 22) - 11) / 11.0))


## GP Elması: 1. +35, 2.–3. +25, 4.–10. +15, 11.–22. +8.
static func get_gp_diamonds(position: int) -> int:
	if position == 1:
		return 35
	if position <= 3:
		return 25
	if position <= 10:
		return 15
	return 8


static func _get_rng() -> RandomNumberGenerator:
	if _rng == null:
		_rng = RandomNumberGenerator.new()
		_rng.randomize()
	return _rng
