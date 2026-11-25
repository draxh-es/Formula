class_name LeagueManager
extends RefCounted
## F1 AutoRace PC — 7 lig (Bronz → Şampiyon): kupa dengesi, lig AI temposu, yükselme ödülleri
## ve deterministik (tohumlu) asenkron liderlik tablosu (Aşama 11).

const NORMAL_TROPHIES: Array[int] = [35, 24, 14, 6, 0, -7, -13, -18]
const LEADERBOARD_SIZE: int = 20
const PROMOTION_ZONE: int = 3
const DEMOTION_ZONE: int = 4

const RIVAL_HANDLES: Array[String] = [
	"Apex_Avcisi", "GecFrenKral", "DRS_Kerem", "Pit_Duvari", "Sektor3Hizi", "SlipstreamSude", "TurboTolga", "KerbKirici",
	"MonzaMert", "PoleBurak", "HairpinHale", "ChicaneCan", "ParcFermeEce", "FastLapFatih", "GridGizem", "ApexAyse",
	"OvertakeOnur", "SafetyCarSelin", "PodiumPinar", "UndercutUmut", "BoxBoxBerk", "PurpleSectorDeniz",
]


static func get_league_count() -> int:
	return GameConstants.LEAGUES.size()


static func get_league(league_index: int) -> Dictionary:
	return (GameConstants.LEAGUES[clampi(league_index, 0, get_league_count() - 1)] as Dictionary).duplicate(true)


static func get_league_name(league_index: int) -> String:
	return String(get_league(league_index).get("name", "Bronz"))


## Kupa değişimi. 8 araç: 1. +35 … 8. −18. 22 araç GP: 1. +80, 2. +55, 3. +45, 4.–10. pozitif,
## 11.–22. küçük düşüş. Bronz ligde eksi kupa yarıya iner. (Kupanın 0'ın altına düşmemesi GameState'te.)
static func calculate_trophy_delta(finish_pos: int, car_count: int, league_index: int, is_gp: bool) -> int:
	var position: int = clampi(finish_pos, 1, maxi(car_count, 1))
	var delta: int
	if is_gp or car_count >= 20:
		match position:
			1:
				delta = 80
			2:
				delta = 55
			3:
				delta = 45
			_:
				if position <= 10:
					delta = roundi(lerpf(36.0, 10.0, float(position - 4) / 6.0))
				else:
					delta = -roundi(lerpf(2.0, 16.0, float(position - 11) / 11.0))
	elif car_count == 8:
		delta = NORMAL_TROPHIES[position - 1]
	else:
		var ratio: float = float(position - 1) / float(maxi(car_count - 1, 1))
		delta = roundi(lerpf(35.0, -18.0, ratio))
	if delta < 0 and league_index == 0:
		delta = -floori(float(-delta) / 2.0)
	return delta


## Lig bazlı AI tempo aralığı: Bronz 0.958–0.982 → Şampiyon 1.015–1.040 (doğrusal).
static func get_league_ai_pace_range(league_index: int) -> Dictionary:
	var t: float = float(clampi(league_index, 0, get_league_count() - 1)) / float(get_league_count() - 1)
	return {
		"ai_pace_min": snappedf(lerpf(0.958, 1.015, t), 0.0001),
		"ai_pace_max": snappedf(lerpf(0.982, 1.040, t), 0.0001),
	}


## Yeni lige ilk ulaşma ödülü (Bronz = 0: ödül yok).
static func get_league_promotion_reward(league_index: int) -> Dictionary:
	match league_index:
		1:
			return {"coins": 1500, "diamonds": 20, "crates": ["part_premium"]}
		2:
			return {"coins": 2500, "diamonds": 35, "crates": ["part_premium", "driver_standard"]}
		3:
			return {"coins": 4000, "diamonds": 50, "crates": ["part_premium", "driver_premium"]}
		4:
			return {"coins": 6000, "diamonds": 75, "crates": ["part_elite", "driver_premium"]}
		5:
			return {"coins": 8000, "diamonds": 100, "crates": ["part_elite", "driver_champion"]}
		6:
			return {"coins": 12000, "diamonds": 150, "crates": ["part_elite", "driver_champion"]}
	return {}


## Bir sonraki lige kalan kupa ve ilerleme oranı.
static func get_progress_to_next(trophies: int) -> Dictionary:
	var index: int = GameConstants.get_league_index(trophies)
	if index >= get_league_count() - 1:
		return {"next_index": -1, "remaining": 0, "ratio": 1.0}
	var low: int = int(get_league(index)["trophy_threshold"])
	var high: int = int(get_league(index + 1)["trophy_threshold"])
	return {"next_index": index + 1, "remaining": maxi(high - trophies, 0), "ratio": clampf(float(trophies - low) / float(maxi(high - low, 1)), 0.0, 1.0)}


## 19 tohumlu rakip + oyuncu, kupaya göre sıralı. zone: "promotion" / "safe" / "demotion".
static func get_league_leaderboard(league_index: int, player_name: String, player_trophies: int, player_pr: int, active_driver_short: String) -> Array[Dictionary]:
	var index: int = clampi(league_index, 0, get_league_count() - 1)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash("f1_autorace_league_%d" % index)
	var low: int = int(get_league(index)["trophy_threshold"])
	var high: int = int(get_league(index + 1)["trophy_threshold"]) + 120 if index < get_league_count() - 1 else low + 3200
	var drivers: Array[Dictionary] = DriverDatabase.get_all_drivers()
	var handles: Array[String] = RIVAL_HANDLES.duplicate()
	var rows: Array[Dictionary] = []
	for i: int in range(LEADERBOARD_SIZE - 1):
		var handle_index: int = rng.randi_range(0, handles.size() - 1)
		var handle: String = handles[handle_index]
		handles.remove_at(handle_index)
		var driver: Dictionary = drivers[rng.randi_range(0, drivers.size() - 1)]
		var trophies: int = rng.randi_range(low, high)
		var pr_base: float = lerpf(170.0, 1150.0, float(index) / float(get_league_count() - 1))
		rows.append({
			"name": handle,
			"driver_short": String(driver["short_name"]),
			"pr": roundi(pr_base * rng.randf_range(0.82, 1.18)),
			"trophies": trophies,
			"is_player": false,
		})
	rows.append({
		"name": player_name,
		"driver_short": active_driver_short,
		"pr": player_pr,
		"trophies": player_trophies,
		"is_player": true,
	})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["trophies"]) != int(b["trophies"]):
			return int(a["trophies"]) > int(b["trophies"])
		return bool(a["is_player"]) and not bool(b["is_player"]))
	for i: int in range(rows.size()):
		var rank: int = i + 1
		rows[i]["rank"] = rank
		var zone: String = "safe"
		if rank <= PROMOTION_ZONE and index < get_league_count() - 1:
			zone = "promotion"
		elif rank > LEADERBOARD_SIZE - DEMOTION_ZONE and index > 0:
			zone = "demotion"
		rows[i]["zone"] = zone
	return rows
