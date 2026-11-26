class_name F1AIDriver
extends RefCounted
## F1 AutoRace PC — Hafif F1 yapay zeka beyni (22 araçta bile akıcı).
##
## Yalnızca direksiyon (yatay konum) kararı verir; hız, fren, hava koridoru ve Overtake modu
## F1Car fiziği tarafından oyuncuyla birebir aynı kurallarla yönetilir. Lastik bantlama
## (rubber-banding) veya yapay hız patlaması YOKTUR: tempo farkı yalnızca skill_pace'tir.
##
## Öncelik sırası: yan yana güvenlik > savunma > sollama > hava koridoru > ideal çizgi.
## Yarışın ilk 3 saniyesinde yatay hareket kısıtlanır (start kargaşası önleme).

const OVERTAKE_SCAN_MIN: float = 5.0
const OVERTAKE_SCAN_MAX: float = 42.0
const OVERTAKE_COMMIT_GAP: float = 16.0
const PASS_LATERAL_METERS: float = 2.7
const DEFEND_MIN_GAP: float = 4.0
const DEFEND_MAX_GAP: float = 18.0
const SIDE_BY_SIDE_LONG: float = 5.2
const SIDE_BY_SIDE_SAFE_METERS: float = 2.6
const START_CALM_TIME: float = 3.0
const DEFEND_MEMORY_TIME: float = 9.0

var skill_pace: float = 1.0
var cornering_skill: float = 1.0
var aggression: float = 0.5
var defend_tendency: float = 0.5
var preferred_line: float = 0.0

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _committed_side: float = 0.0
var _commit_timer: float = 0.0
var _commit_target_id: int = 0
var _defend_line: float = 0.0
var _defend_timer: float = 0.0
var _defend_memory: Dictionary = {}


func _init(pace: float = 1.0, corner: float = 1.0, aggr: float = 0.5, defend: float = 0.5, line: float = 0.0, seed_value: int = 0) -> void:
	# Aşama 11: lig/kariyer tempo aralıkları (0.955–1.047) için genişletilmiş gerçekçi sınır.
	skill_pace = clampf(pace, 0.94, 1.05)
	cornering_skill = clampf(corner, 0.97, 1.03)
	aggression = clampf(aggr, 0.25, 0.90)
	defend_tendency = clampf(defend, 0.20, 0.85)
	preferred_line = clampf(line, -0.25, 0.25)
	if seed_value != 0:
		_rng.seed = seed_value
	else:
		_rng.randomize()


static func from_grid_entry(entry: Dictionary) -> F1AIDriver:
	return F1AIDriver.new(
		float(entry.get("skill_pace", 1.0)),
		float(entry.get("cornering_skill", 1.0)),
		float(entry.get("aggression", 0.5)),
		float(entry.get("defend_tendency", 0.5)),
		float(entry.get("preferred_line", 0.0)),
		hash(String(entry.get("id", "")))
	)


## -1.0 (tam sol) .. +1.0 (tam sağ) direksiyon komutu.
func compute_steer_input(car: F1Car, all_cars: Array[F1Car], spline: TrackSpline, delta: float) -> float:
	# Pit yolundayken direksiyon yok; pit araçları trafik hesabına girmez.
	if car.is_out_of_play():
		return 0.0
	var usable: float = car.get_usable_half_width()
	var my_distance: float = car.distance_on_track
	_tick_timers(delta)

	# 1) İdeal yarış çizgisi.
	var target: float = _racing_line_target(car, spline)

	if not car.has_finished:
		# Yakındaki araçları tek geçişte tara.
		var ahead: F1Car = null
		var ahead_gap: float = INF
		var behind: F1Car = null
		var behind_gap: float = INF
		for other: F1Car in all_cars:
			if other == car or other.is_out_of_play():
				continue
			var long_diff: float = spline.distance_delta(my_distance, other.distance_on_track)
			if absf(long_diff) > OVERTAKE_SCAN_MAX + 4.0:
				continue
			var lat_m: float = (other.lateral_pos - car.lateral_pos) * usable
			if long_diff > 0.0 and long_diff < ahead_gap and absf(lat_m) < 3.4:
				ahead = other
				ahead_gap = long_diff
			elif long_diff < 0.0 and -long_diff < behind_gap:
				behind = other
				behind_gap = -long_diff

		# 2) Sollama / hava koridoru.
		if ahead != null and ahead_gap >= OVERTAKE_SCAN_MIN and ahead_gap <= OVERTAKE_SCAN_MAX:
			var closing: float = car.current_speed - ahead.current_speed
			var has_pace: bool = car.pace_multiplier >= ahead.pace_multiplier - 0.003 or closing > 0.4
			if ahead_gap > OVERTAKE_COMMIT_GAP:
				if has_pace and aggression > 0.3:
					target = lerpf(target, ahead.lateral_pos, 0.75)   # hava koridoruna gir
			elif has_pace or aggression > 0.7:
				var target_id: int = ahead.get_instance_id()
				if _commit_timer <= 0.0 or _commit_target_id != target_id:
					_committed_side = _choose_pass_side(car, ahead, all_cars, spline, usable)
					_commit_timer = lerpf(1.2, 2.2, aggression)
					_commit_target_id = target_id
				if _committed_side != 0.0:
					target = ahead.lateral_pos + _committed_side * PASS_LATERAL_METERS / usable
				else:
					target = ahead.lateral_pos   # iki taraf kapalı: koridorda bekle
		elif ahead == null or ahead_gap > OVERTAKE_SCAN_MAX:
			_committed_side = 0.0

		# 3) Savunma: arkadan daha hızlı gelen araca karşı TEK temiz hamle.
		if behind != null and behind_gap >= DEFEND_MIN_GAP and behind_gap <= DEFEND_MAX_GAP:
			var attacker_id: int = behind.get_instance_id()
			var faster: bool = behind.current_speed > car.current_speed + 0.3
			if faster and not _defend_memory.has(attacker_id):
				_defend_memory[attacker_id] = DEFEND_MEMORY_TIME
				if _rng.randf() < defend_tendency:
					_defend_line = clampf(behind.lateral_pos, -0.75, 0.75)
					_defend_timer = 2.2
		if _defend_timer > 0.0:
			target = _defend_line

		# 4) Yan yana güvenlik: üstüne kırma, güvenli boşluk bırak.
		for other: F1Car in all_cars:
			if other == car or other.is_out_of_play():
				continue
			var long_side: float = spline.distance_delta(my_distance, other.distance_on_track)
			if absf(long_side) > SIDE_BY_SIDE_LONG:
				continue
			var gap_m: float = (car.lateral_pos - other.lateral_pos) * usable
			if absf(gap_m) < SIDE_BY_SIDE_SAFE_METERS + 0.3:
				var away: float = signf(gap_m)
				if away == 0.0:
					away = 1.0 if car.get_instance_id() > other.get_instance_id() else -1.0
				var safe_target: float = other.lateral_pos + away * SIDE_BY_SIDE_SAFE_METERS / usable
				# Hedef diğer aracın tarafına geçiyorsa güvenli sınıra çek.
				if away > 0.0:
					target = maxf(target, safe_target)
				else:
					target = minf(target, safe_target)

	# turn-physics: asfalt sınırı ±1.0 (kerb olmayan düzlükte ötesi çim) — PD taşmasına pay bırak.
	target = clampf(target, -0.92, 0.92)

	# Basit PD kontrolcüsü: hedefe yumuşakça yaklaş, titreme yok.
	var error_m: float = (target - car.lateral_pos) * usable
	if absf(error_m) < 0.15 and absf(car.lateral_velocity) < 0.4:
		return 0.0
	var steer: float = clampf(error_m * 0.55 - car.lateral_velocity * 0.16, -1.0, 1.0)

	# turn-physics: ön lastikler kayarken (understeer) yayı daha da daraltma — direksiyonu aç.
	# Sola dönüşte (path_curvature > 0) iç taraf sol (-).
	if car.understeer_excess > 0.0 and car.path_curvature != 0.0:
		var inward: float = -1.0 if car.path_curvature > 0.0 else 1.0
		if signf(steer) == inward:
			steer *= 0.35

	# 5) Start kargaşası önleme.
	if car.race_clock < START_CALM_TIME:
		steer *= lerpf(0.2, 1.0, car.race_clock / START_CALM_TIME)
	return steer


func _tick_timers(delta: float) -> void:
	_commit_timer -= delta
	if _defend_timer > 0.0:
		_defend_timer -= delta
	for key: int in _defend_memory.keys():
		var remaining: float = float(_defend_memory[key]) - delta
		if remaining <= 0.0:
			_defend_memory.erase(key)
		else:
			_defend_memory[key] = remaining


## Viraj öncesi dışa açıl, virajda apekse (içe) yaklaş, düzlükte kişisel çizgi.
func _racing_line_target(car: F1Car, spline: TrackSpline) -> float:
	var d: float = car.distance_on_track
	var near: float = clampf(car.current_speed * 0.45, 12.0, 45.0)
	var far: float = clampf(car.current_speed * 1.7, 50.0, 150.0)
	var curvature_near: float = spline.get_curvature_at(d + near)
	var curvature_far: float = spline.get_curvature_at(d + far)
	if curvature_near > 0.18:
		var direction: float = float(spline.get_turn_direction_at(d + near))
		return direction * lerpf(0.35, 0.78, clampf(curvature_near * 1.4, 0.0, 1.0))
	if curvature_far > 0.22:
		var entry_direction: float = float(spline.get_turn_direction_at(d + far))
		return -entry_direction * 0.55
	return preferred_line


## Sol (-1) / sağ (+1) sollama tarafı. Her iki taraf da trafikle kapalıysa 0.
func _choose_pass_side(car: F1Car, ahead: F1Car, all_cars: Array[F1Car], spline: TrackSpline, usable: float) -> float:
	var offset: float = PASS_LATERAL_METERS / usable
	var next_turn: float = float(spline.get_turn_direction_at(car.distance_on_track + 90.0))
	var best_side: float = 0.0
	var best_score: float = -INF
	for side: float in [-1.0, 1.0]:
		var candidate: float = ahead.lateral_pos + side * offset
		if absf(candidate) > 0.97:
			continue
		var score: float = -absf(candidate - car.lateral_pos)
		if next_turn != 0.0 and signf(side) == signf(next_turn):
			score += 0.35   # virajın içinden geçmek avantajlı
		for other: F1Car in all_cars:
			if other == car or other == ahead or other.is_out_of_play():
				continue
			var long_diff: float = spline.distance_delta(car.distance_on_track, other.distance_on_track)
			if long_diff < -7.0 or long_diff > 26.0:
				continue
			if absf((other.lateral_pos - candidate) * usable) < 2.4:
				score -= 10.0
		if score > best_score:
			best_score = score
			best_side = side
	if best_score < -5.0:
		return 0.0
	return best_side


# ==============================================================================
# GP PİT STRATEJİSİ (Aşama 12)
# ==============================================================================
## {start_compound, stints: [{compound, until_lap}], stops} — TireStrategyManager.generate_ai_strategy.
var gp_strategy: Dictionary = {}


func set_gp_strategy(strategy: Dictionary) -> void:
	gp_strategy = strategy.duplicate(true)


## Planlı pit turu veya lastik < %21 (en az 3 tur kaldıysa) → pit isteği. Son 2 turda acil değilse pite girmez.
## Sonraki hamur: plandaki stint; 2 hamur kuralı için henüz kullanılmamış bir hamur seçilir.
## current_flag: Aşama 13 (VSC / Güvenlik Aracı fırsat pitleri) için ayrılmıştır.
func evaluate_gp_pit_decision(car: F1Car, total_laps: int, current_flag: int = 0) -> void:
	if not car.tire_wear_enabled or car.pit_state != F1Car.PitState.ON_TRACK or car.has_finished or car.pit_requested:
		return
	var laps_left: int = total_laps - car.current_lap + 1
	if laps_left <= 2 and car.tire_health > 10.0:
		return
	var stints: Array = gp_strategy.get("stints", [])
	var stint_index: int = mini(car.pit_stops_made, maxi(stints.size() - 1, 0))
	var planned_lap: int = int((stints[stint_index] as Dictionary).get("until_lap", total_laps)) if not stints.is_empty() else total_laps
	var planned: bool = car.pit_stops_made < stints.size() - 1 and car.current_lap >= planned_lap
	var worn: bool = car.tire_health < 21.0 and laps_left >= 3
	var two_rule: bool = not car.has_satisfied_two_compound_rule() and laps_left <= 6 and laps_left >= 3
	var cheap_stop: bool = (current_flag == GameConstants.FlagState.VSC or current_flag == GameConstants.FlagState.SAFETY_CAR) \
		and car.tire_health < 48.0 and laps_left >= 4
	if not (planned or worn or two_rule or cheap_stop):
		return
	var next_compound: int = car.next_pit_compound
	if stint_index + 1 < stints.size():
		next_compound = int((stints[stint_index + 1] as Dictionary).get("compound", next_compound))
	if not car.has_satisfied_two_compound_rule() and next_compound == car.tire_compound:
		next_compound = GameConstants.TireCompound.HARD if car.tire_compound != GameConstants.TireCompound.HARD else GameConstants.TireCompound.MEDIUM
	car.request_pit(next_compound)
