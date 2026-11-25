class_name GPSeasonManager
extends RefCounted
## F1 AutoRace PC — 25 yarışlık tam F1 GP sezonu: takvim, pilot / takım puan durumu, şampiyonluk ödülleri (Aşama 13).
## Tüm durum saf Dictionary / Array (Aşama 15 JSON kaydı ile uyumlu).

const POINTS_TABLE: Array[int] = [25, 18, 15, 12, 10, 8, 6, 4, 2, 1]
const FASTEST_LAP_POINT: int = 1
const PLAYER_KEY: String = "player"


## Yeni sezon. Kadro (22 pilot) sezon başında sabitlenir; oyuncu her zaman "AutoRace Takımı" (11. takım).
static func create_new_season(season_number: int, player_name: String, active_driver: Dictionary) -> Dictionary:
	var calendar: Array = []
	for track: Dictionary in TrackDatabase.get_season_calendar():
		calendar.append({
			"round": int(track.get("round", calendar.size() + 1)), "track_id": String(track["id"]),
			"name": String(track.get("name", "")), "country": String(track.get("country", "")),
			"laps": int(track.get("gp_laps", 50)), "completed": false,
			"winner": "", "player_position": 0, "player_points": 0,
		})
	var drivers: Dictionary = {}
	for entry: Dictionary in RaceGridData.build_grid(22, player_name, active_driver):
		var key: String = PLAYER_KEY if bool(entry.get("is_player", false)) else String(entry["id"])
		var team: String = RaceGridData.PLAYER_TEAM_NAME if key == PLAYER_KEY else String(entry["team_name"])
		drivers[key] = _make_driver_row(key, String(entry["name"]), String(entry["short_name"]), team, entry["primary_color"])
	var teams: Dictionary = {}
	for key: String in drivers.keys():
		var row: Dictionary = drivers[key]
		var team_name: String = String(row["team"])
		if not teams.has(team_name):
			teams[team_name] = {"name": team_name, "points": 0, "wins": 0, "color": String(row["color"]), "is_player_team": key == PLAYER_KEY}
	return {
		"active": true,
		"season_index": maxi(season_number, 1),
		"round_index": 0,
		"calendar": calendar,
		"driver_standings": drivers,
		"team_standings": teams,
		"rewards_claimed": false,
		"fastest_laps": {},
	}


static func _make_driver_row(key: String, driver_name: String, short_name: String, team: String, color: Variant) -> Dictionary:
	var hex: String = (color as Color).to_html(false) if color is Color else String(color)
	return {"key": key, "name": driver_name, "short_name": short_name, "team": team, "color": hex,
		"points": 0, "wins": 0, "podiums": 0, "best_finish": 99, "is_player": key == PLAYER_KEY}


static func get_points_for_position(position: int) -> int:
	return POINTS_TABLE[position - 1] if position >= 1 and position <= POINTS_TABLE.size() else 0


static func is_season_finished(state: Dictionary) -> bool:
	var calendar: Array = state.get("calendar", [])
	return not calendar.is_empty() and int(state.get("round_index", 0)) >= calendar.size()


static func get_current_round(state: Dictionary) -> Dictionary:
	var calendar: Array = state.get("calendar", [])
	var index: int = int(state.get("round_index", 0))
	return (calendar[index] as Dictionary) if index >= 0 and index < calendar.size() else {}


## sorted_results: [{key, name, short_name, team, color, position}] (bitiriş sırası; DNF dahil sonda).
## fastest_lap_key: en hızlı turun sahibi (ilk 10'daysa +1 puan). Dönen: {player_points, player_position, round}.
static func record_round_result(state: Dictionary, round_index: int, sorted_results: Array, fastest_lap_key: String) -> Dictionary:
	var calendar: Array = state.get("calendar", [])
	if round_index < 0 or round_index >= calendar.size():
		return {}
	var drivers: Dictionary = state.get("driver_standings", {})
	var teams: Dictionary = state.get("team_standings", {})
	var player_points: int = 0
	var player_position: int = 0
	var winner_name: String = ""
	for result: Dictionary in sorted_results:
		var key: String = String(result.get("key", ""))
		if key.is_empty():
			continue
		if not drivers.has(key):
			drivers[key] = _make_driver_row(key, String(result.get("name", key)), String(result.get("short_name", "")), String(result.get("team", "")), result.get("color", Color.WHITE))
		var row: Dictionary = drivers[key]
		var position: int = int(result.get("position", 99))
		var dnf: bool = bool(result.get("dnf", false))
		var points: int = 0 if dnf else get_points_for_position(position)
		if key == fastest_lap_key and position <= 10 and not dnf:
			points += FASTEST_LAP_POINT
		row["points"] = int(row["points"]) + points
		if position == 1 and not dnf:
			row["wins"] = int(row["wins"]) + 1
			winner_name = String(row["name"])
		if position <= 3 and not dnf:
			row["podiums"] = int(row["podiums"]) + 1
		if not dnf:
			row["best_finish"] = mini(int(row.get("best_finish", 99)), position)
		var team_name: String = String(row["team"])
		if not teams.has(team_name):
			teams[team_name] = {"name": team_name, "points": 0, "wins": 0, "color": String(row["color"]), "is_player_team": key == PLAYER_KEY}
		var team: Dictionary = teams[team_name]
		team["points"] = int(team["points"]) + points
		if position == 1 and not dnf:
			team["wins"] = int(team["wins"]) + 1
		if key == PLAYER_KEY:
			player_points = points
			player_position = position
	var round_data: Dictionary = calendar[round_index]
	round_data["completed"] = true
	round_data["winner"] = winner_name
	round_data["player_position"] = player_position
	round_data["player_points"] = player_points
	state["round_index"] = maxi(int(state.get("round_index", 0)), round_index + 1)
	return {"player_points": player_points, "player_position": player_position, "round": round_index + 1,
		"season_finished": is_season_finished(state)}


static func get_sorted_driver_standings(state: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for row: Variant in (state.get("driver_standings", {}) as Dictionary).values():
		result.append(row as Dictionary)
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["points"]) != int(b["points"]):
			return int(a["points"]) > int(b["points"])
		if int(a["wins"]) != int(b["wins"]):
			return int(a["wins"]) > int(b["wins"])
		return int(a.get("best_finish", 99)) < int(b.get("best_finish", 99)))
	return result


static func get_sorted_team_standings(state: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for row: Variant in (state.get("team_standings", {}) as Dictionary).values():
		result.append(row as Dictionary)
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["points"]) != int(b["points"]):
			return int(a["points"]) > int(b["points"])
		return int(a["wins"]) > int(b["wins"]))
	return result


static func get_player_rank(state: Dictionary) -> int:
	var sorted: Array[Dictionary] = get_sorted_driver_standings(state)
	for i: int in range(sorted.size()):
		if bool(sorted[i].get("is_player", false)):
			return i + 1
	return sorted.size()


## Sezon sonu şampiyonluk ödülü (oyuncunun pilotlar sıralamasındaki yerine göre).
static func get_season_championship_rewards(rank: int) -> Dictionary:
	if rank == 1:
		return {"coins": 15000, "diamonds": 200, "crates": {"part_elite": 2, "driver_champion": 2}, "title": "DÜNYA ŞAMPİYONU!"}
	if rank <= 3:
		return {"coins": 9000, "diamonds": 120, "crates": {"part_elite": 1, "driver_champion": 1}, "title": "Şampiyona Podyumu (P%d)" % rank}
	if rank <= 10:
		return {"coins": 5000, "diamonds": 60, "crates": {"part_premium": 2, "driver_premium": 1}, "title": "İlk 10 (P%d)" % rank}
	return {"coins": 2500, "diamonds": 25, "crates": {"part_premium": 1}, "title": "Sezonu Tamamladın (P%d)" % rank}
