class_name TireStrategyManager
extends RefCounted
## F1 AutoRace PC — Gerçekçi F1 lastik hamurları, aşınma eğrisi, pit süresi ve AI stratejileri (Aşama 12).
## YALNIZCA Gerçek GP modunda (40–60 tur / 22 araç) kullanılır; 5 turluk yarışlar sprint olarak kalır.

const PIT_LANE_SPEED_MPS: float = 22.22          # 80 km/s
const PIT_BASE_MIN: float = 2.35
const PIT_BASE_MAX: float = 2.95
const PIT_PLAYER_MIN: float = 1.85
const AI_PIT_ISSUE_CHANCE: float = 0.08
const TWO_COMPOUND_PENALTY_SEC: float = 20.0

const SPECS: Dictionary = {
	0: {"short_code": "S", "name": "Yumuşak", "color": Color(0.92, 0.14, 0.14), "top_speed_mult": 1.003, "corner_grip_mult": 1.022, "accel_mult": 1.024, "base_life_laps": 16.0},
	1: {"short_code": "M", "name": "Orta", "color": Color(0.96, 0.80, 0.10), "top_speed_mult": 1.000, "corner_grip_mult": 1.000, "accel_mult": 1.000, "base_life_laps": 26.0},
	2: {"short_code": "H", "name": "Sert", "color": Color(0.92, 0.94, 0.96), "top_speed_mult": 0.997, "corner_grip_mult": 0.982, "accel_mult": 0.980, "base_life_laps": 38.0},
}

static var _rng: RandomNumberGenerator = null


## SOFT = 0, MEDIUM = 1, HARD = 2 (GameConstants.TireCompound).
static func get_compound_specs(compound: int) -> Dictionary:
	return (SPECS.get(clampi(compound, 0, 2), SPECS[1]) as Dictionary).duplicate(true)


static func get_compound_name(compound: int) -> String:
	return String(get_compound_specs(compound)["name"])


static func get_compound_short(compound: int) -> String:
	return String(get_compound_specs(compound)["short_code"])


static func get_compound_color(compound: int) -> Color:
	return get_compound_specs(compound)["color"]


## Aşınma performans eğrisi (sağlık 0..100). Dönen: corner_mult, accel_mult, top_speed_mult, brake_mult.
static func get_wear_modifiers(tire_health: float) -> Dictionary:
	var h: float = clampf(tire_health, 0.0, 100.0)
	var corner: float
	var accel: float
	var top: float = 1.0
	var brake: float = 1.0
	if h >= 45.0:
		var t: float = (100.0 - h) / 55.0
		corner = lerpf(1.0, 0.985, t)
		accel = lerpf(1.0, 0.988, t)
	elif h >= 20.0:
		var t2: float = (45.0 - h) / 25.0
		corner = lerpf(0.985, 0.955, t2)
		accel = lerpf(0.988, 0.960, t2)
		top = lerpf(1.0, 0.985, t2)
		brake = lerpf(1.0, 0.97, t2)
	else:
		# Lastik uçurumu (cliff): ciddi tempo kaybı; 0'da ~0.80x — araç pite dönebilir.
		var t3: float = (20.0 - h) / 20.0
		corner = lerpf(0.955, 0.885, t3)
		accel = lerpf(0.960, 0.895, t3)
		top = lerpf(0.985, 0.940, t3)
		brake = lerpf(0.97, 0.92, t3)
		if h <= 0.0:
			corner = 0.80
			accel = 0.80
			top = 0.85
			brake = 0.85
	return {"corner_mult": corner, "accel_mult": accel, "top_speed_mult": top, "brake_mult": brake}


## Sabit pit kutusu süresi. AI'da %8 küçük aksaklık (3.4–4.0 sn); oyuncuda VIP bonusu (en az 1.85 sn).
static func calculate_pit_box_duration(vip_pit_bonus: float, is_player: bool) -> float:
	var rng: RandomNumberGenerator = _get_rng()
	var base: float = rng.randf_range(PIT_BASE_MIN, PIT_BASE_MAX)
	if is_player:
		return maxf(base * (1.0 - clampf(vip_pit_bonus, 0.0, 0.5)), PIT_PLAYER_MIN)
	if rng.randf() < AI_PIT_ISSUE_CHANCE:
		return rng.randf_range(3.4, 4.0)
	return base


## Tahmini stint ömrü (tur): hamur ömrü / birleşik aşınma çarpanı (Teker parçası + pilot + kart).
static func estimate_life_laps(compound: int, wear_mult: float) -> int:
	return roundi(float(get_compound_specs(compound)["base_life_laps"]) / maxf(wear_mult, 0.3))


## Oyuncu için 3 önerilen strateji (tur sayısına göre).
static func get_recommended_strategies(total_laps: int) -> Array[Dictionary]:
	var laps: int = maxi(total_laps, 10)
	var one_stop: int = clampi(roundi(float(laps) * 0.42), 8, laps - 5)
	var two_a: int = clampi(roundi(float(laps) * 0.28), 6, laps - 10)
	var two_b: int = clampi(roundi(float(laps) * 0.66), two_a + 5, laps - 4)
	var long_first: int = clampi(roundi(float(laps) * 0.62), 10, laps - 4)
	return [
		{"name": "Dengeli 1 Pit (Orta → Sert)", "start_compound": 1, "stints": [{"compound": 1, "until_lap": one_stop}, {"compound": 2, "until_lap": laps}],
			"description": "Orta lastikle başla, ~%d. turda Sert'e geç." % one_stop},
		{"name": "Agresif 2 Pit (Yumuşak → Orta → Yumuşak)", "start_compound": 0, "stints": [{"compound": 0, "until_lap": two_a}, {"compound": 1, "until_lap": two_b}, {"compound": 0, "until_lap": laps}],
			"description": "Yumuşakla atak yap, ~%d. ve ~%d. turlarda pit." % [two_a, two_b]},
		{"name": "Uzun İlk Stint 1 Pit (Sert → Yumuşak)", "start_compound": 2, "stints": [{"compound": 2, "until_lap": long_first}, {"compound": 0, "until_lap": laps}],
			"description": "Sert ile uzun git, ~%d. turda Yumuşak'la bitir." % long_first},
	]


## AI strateji üreteci: çeşitli başlangıç hamuru, dağıtılmış pit turları, en az 2 farklı hamur.
static func generate_ai_strategy(total_laps: int, grid_pos: int) -> Dictionary:
	var rng: RandomNumberGenerator = _get_rng()
	var laps: int = maxi(total_laps, 10)
	var plans: Array = []
	if grid_pos <= 6:
		plans = [[1, 2], [0, 1, 1], [1, 2], [0, 2]]
	elif grid_pos <= 14:
		plans = [[1, 2], [2, 1], [0, 1, 0], [1, 0]]
	else:
		plans = [[2, 1], [2, 0], [1, 2], [0, 1, 0]]
	var plan: Array = plans[rng.randi_range(0, plans.size() - 1)]
	var stints: Array = []
	var start: int = 0
	for i: int in range(plan.size()):
		var compound: int = int(plan[i])
		var until_lap: int = laps
		if i < plan.size() - 1:
			var life: float = float(get_compound_specs(compound)["base_life_laps"])
			var ideal: float = minf(life * rng.randf_range(0.70, 0.92), float(laps - start) * (0.62 if plan.size() == 2 else 0.4))
			until_lap = clampi(start + roundi(ideal) + rng.randi_range(-2, 2), start + 5, laps - 3)
		stints.append({"compound": compound, "until_lap": until_lap})
		start = until_lap
	return {"start_compound": int(plan[0]), "stints": stints, "stops": plan.size() - 1}


static func _get_rng() -> RandomNumberGenerator:
	if _rng == null:
		_rng = RandomNumberGenerator.new()
		_rng.randomize()
	return _rng
