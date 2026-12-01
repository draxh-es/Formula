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
##
## TURN-PHYSICS: İdeal çizgi pist başına hesaplanan en az eğrilikli yarış çizgisidir (RacingLine).
## Direksiyon "hedef yatay hız" komutudur: çizginin eğiminden ileri besleme + konum hatası düzeltmesi;
## tam kırma (bang-bang) yok, böylece lastik limitinde gereksiz understeer üretmez.
## SÜRÜŞ BECERİSİ (driving_skill 0..1) 3 pilot seviyesine düşer; yalnızca sürücüyü etkiler, fizik aynıdır:
##   • Profesyonel (0–0.4): limitin %95.5–96.5'i, çizginin %90–96'sı, az hata.
##   • Elit (0.4–0.8): limitin %97–98'i (manuel oyuncu 0.98), çizginin tamamı, nadir hata.
##   • İmmortal (0.8–1): ATAK tuşu hep basılı gibi sürer (F1Car.ATTACK_MARGIN limit, geç fren zarfı,
##     limitte gazla arka kayabilir, lastik ×1.35 aşınır); hata çok nadir.
## Seviye içinde beceri değeri payı küçük farklar verir. Kariyer aşaması / lig beceriyi belirler
## (skill_for_career_stage / skill_for_league).

## Pilot seviyeleri (alt sınır → ad, viraj payı aralığı, çizgi kullanımı aralığı, hata oranı 1/sn, Atak).
const SKILL_LEVELS: Array[Dictionary] = [
	{"min": 0.0, "name": "Profesyonel", "margin": Vector2(0.955, 0.965), "line": Vector2(0.90, 0.96), "mistake": 0.010, "attack": false},
	{"min": 0.4, "name": "Elit", "margin": Vector2(0.970, 0.980), "line": Vector2(1.0, 1.0), "mistake": 0.004, "attack": false},
	{"min": 0.8, "name": "İmmortal", "margin": Vector2(0.980, 0.980), "line": Vector2(1.0, 1.0), "mistake": 0.002, "attack": true},
]
const DEFAULT_SKILL: float = 0.6
## Direksiyon kontrolü: hedefe ileri bakış süresi (sn) ve konum hatası kazancı (1/sn).
const PREVIEW_TIME: float = 0.35
const LATERAL_GAIN: float = 1.6
## Yön modeli: istenen yanal hıza oturma süresi (sn) — dönüş komutu = (istenen - şu an) / (ivme · τ).
## Plan kaymasının çizgi sınırının ötesine çıkabileceği pay (normalize).
static var plan_edge_extra: float = 0.0
## Takip yasası v2 (hata şu anki noktaya göre + eğim/eğrilik ileri beslemesi). false: eski (ileriye nişan).
static var tracking_v2: bool = true
## v2 konum hatası kazancı (1/sn).
static var tracking_gain: float = 2.5
static var steer_tau: float = 0.18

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
## Sürüş becerisi 0 (Profesyonel) .. 1 (İmmortal).
var driving_skill: float = DEFAULT_SKILL
## Otomatik pilotun viraj limit payı (F1Car.get_target_margin okur; İmmortal'da Atak payı geçerli).
var corner_margin: float = 0.975
## Yarış çizgisi genişliğinin kullanılan oranı.
var line_usage: float = 1.0
## Limitte hata olasılığı (1/sn, CarOversteer).
var mistake_rate: float = 0.004
## İmmortal: Atak tuşu hep basılı gibi (F1Car.attack_active).
var always_attack: bool = false
## Otomatik yarış çizgisi (oyuncu, L tuşu): sollama / savunma / hava koridoru yok; yalnızca çizgi + yan yana güvenlik.
var follow_line_only: bool = false
var _plan_line: RacingLine = null
var _plan_offset: float = 0.0

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _committed_side: float = 0.0
var _commit_timer: float = 0.0
var _commit_target_id: int = 0
var _defend_line: float = 0.0
var _defend_timer: float = 0.0
var _defend_memory: Dictionary = {}


func _init(pace: float = 1.0, corner: float = 1.0, aggr: float = 0.5, defend: float = 0.5, line: float = 0.0, seed_value: int = 0, skill: float = DEFAULT_SKILL) -> void:
	# Aşama 11: lig/kariyer tempo aralıkları (0.955–1.047) için genişletilmiş gerçekçi sınır.
	skill_pace = clampf(pace, 0.94, 1.05)
	cornering_skill = clampf(corner, 0.97, 1.03)
	aggression = clampf(aggr, 0.25, 0.90)
	defend_tendency = clampf(defend, 0.20, 0.85)
	preferred_line = clampf(line, -0.25, 0.25)
	set_driving_skill(skill)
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
		hash(String(entry.get("id", ""))),
		float(entry.get("ai_skill", DEFAULT_SKILL))
	)


func set_driving_skill(skill: float) -> void:
	driving_skill = clampf(skill, 0.0, 1.0)
	var index: int = get_skill_level_index(driving_skill)
	var level: Dictionary = SKILL_LEVELS[index]
	var low: float = float(level["min"])
	var high: float = float(SKILL_LEVELS[index + 1]["min"]) if index + 1 < SKILL_LEVELS.size() else 1.0
	var t: float = clampf((driving_skill - low) / maxf(high - low, 0.0001), 0.0, 1.0)
	var margin: Vector2 = level["margin"]
	var line: Vector2 = level["line"]
	corner_margin = lerpf(margin.x, margin.y, t)
	line_usage = lerpf(line.x, line.y, t)
	mistake_rate = float(level["mistake"])
	always_attack = bool(level["attack"])


## Becerinin seviye indeksi (0 Profesyonel, 1 Elit, 2 İmmortal).
static func get_skill_level_index(skill: float) -> int:
	var result: int = 0
	for i: int in SKILL_LEVELS.size():
		if skill >= float(SKILL_LEVELS[i]["min"]) - 0.0001:
			result = i
	return result


## Beceri seviyesinin Türkçe adı (Profesyonel / Elit / İmmortal).
static func get_skill_level_name(skill: float) -> String:
	return String(SKILL_LEVELS[get_skill_level_index(skill)]["name"])


## Becerinin kendi seviyesi içinde kalacak şekilde kırpılması (takım farkı seviye atlatmasın).
static func clamp_skill_to_level(skill: float, level_skill: float) -> float:
	var index: int = get_skill_level_index(level_skill)
	var low: float = float(SKILL_LEVELS[index]["min"])
	var high: float = float(SKILL_LEVELS[index + 1]["min"]) - 0.001 if index + 1 < SKILL_LEVELS.size() else 1.0
	return clampf(skill, low, high)


## Kariyer: aşama 1 → 0.0 (Profesyonel), aşama 30 → 1.0 (İmmortal), doğrusal.
static func skill_for_career_stage(stage: int) -> float:
	return clampf(float(clampi(stage, 1, CareerDatabase.TOTAL_STAGES) - 1) / float(CareerDatabase.TOTAL_STAGES - 1), 0.0, 1.0)


## Lig: Bronz → 0.0 (Profesyonel), Şampiyon → 1.0 (İmmortal), doğrusal.
static func skill_for_league(league_index: int) -> float:
	var last: int = maxi(LeagueManager.get_league_count() - 1, 1)
	return clampf(float(clampi(league_index, 0, last)) / float(last), 0.0, 1.0)


## turn-physics: AI'ın planladığı yol var mı (otomatik pilot tahmini oyuncu gibi direksiyonu
## değil, bu planı kullanır — AI nereye gideceğini bilir).
func has_plan() -> bool:
	return _plan_line != null


## Mesafedeki planlanan normalize yatay konum (yarış çizgisi · beceri + sollama/savunma kayması).
func get_planned_lat(dist: float) -> float:
	# Kayma çizgiyi pist kenarının ötesine itmesin (geniş çizgi zaten kenara yakın).
	var edge: float = minf(RacingLine.max_lat + plan_edge_extra, 0.92)
	return clampf(_plan_line.get_lat_at(dist) * line_usage + _plan_offset, -edge, edge)


## -1.0 (tam sol) .. +1.0 (tam sağ) direksiyon komutu.
func compute_steer_input(car: F1Car, all_cars: Array[F1Car], spline: TrackSpline, delta: float) -> float:
	# Pit yolundayken direksiyon yok; pit araçları trafik hesabına girmez.
	if car.is_out_of_play():
		return 0.0
	var usable: float = car.get_usable_half_width()
	var my_distance: float = car.distance_on_track
	_tick_timers(delta)

	# 1) İdeal yarış çizgisi (RacingLine, beceriye göre genişlik) — biraz ileriye bakarak.
	var line: RacingLine = RacingLine.get_for(spline)
	var preview: float = clampf(car.current_speed * PREVIEW_TIME, 4.0, 32.0)
	var line_target: float = _racing_line_target(car, spline, line, preview)
	var target: float = line_target
	_plan_line = line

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

		# Otomatik yarış çizgisi: önde / arkada kimse "yok" sayılır (yan yana güvenlik aşağıda yine çalışır).
		if follow_line_only:
			ahead = null
			behind = null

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
	# Otomatik pilotun ileri tahmini için plan: yarış çizgisi + şu anki sollama/savunma kayması.
	_plan_offset = target - line.get_lat_at(my_distance + preview) * line_usage

	# turn-physics: hedef yatay hız komutu (tam kırma yok).
	#   istenen v_yatay = çizgi eğimi · hız (ileri besleme) + konum hatası · kazanç
	# Fizik lateral_velocity'yi steer · azami_yatay_hız değerine sınırlı ivmeyle taşır; bu yüzden
	# steer = istenen / azami vermek yatay hızı yumuşakça hedefe oturtur.
	var phys: CarPhysics = car.physics
	var max_lat: float = phys.max_lateral_speed(car.current_speed) * car.get_agility_mult()
	if phys.heading_model:
		# Yön modeli: yanal hız sınırı açıya bağlı; AI yine de sakin kalsın (en fazla ~%70'i).
		max_lat = maxf(max_lat, car.current_speed * sin(phys.max_heading) * 0.7)
	if max_lat < 0.1:
		return 0.0
	var error_m: float = (target - car.lateral_pos) * usable
	var feed_forward: float = line.get_slope_at(my_distance + preview * 0.5) * line_usage * car.current_speed * usable
	# Sollama / savunma hedefi çizgiden uzaklaştıkça çizginin eğimine daha az uyulur.
	feed_forward *= clampf(1.0 - absf(target - line_target) * 2.0, 0.0, 1.0)
	var desired: float = clampf(feed_forward + error_m * LATERAL_GAIN, -max_lat, max_lat)
	var steer: float
	if phys.heading_model:
		# Yön modeli: direksiyon = yanal ivme. İstenen yanal hıza STEER_TAU sürede oturacak dönüş komutu;
		# hedef hızı korurken direksiyon yardımı yanal hızı söndürmesin (hold_lateral).
		var control: float = phys.grass_lateral_control if car.surface == CarPhysics.Surface.GRASS else 1.0
		var accel: float = maxf(phys.steer_accel(car.current_speed, car.get_agility_mult(), control), 0.1)
		var ff_accel: float = 0.0
		if tracking_v2:
			# Takip yasası v2: hata çizginin ŞU ANKİ noktasına göre (ileriye nişan almak kıvrılan çizgide
			# virajı keser), ileri besleme hem eğim (yanal hız = n'·v) hem eğrilik (yanal ivme = n''·v²).
			var off: float = target - line_target
			var v: float = car.current_speed
			var w: float = line_usage * usable
			var line_now: float = line.get_lat_at(my_distance) * line_usage + off
			var slope_now: float = line.get_slope_at(my_distance)
			var slope_ahead: float = line.get_slope_at(my_distance + 2.0)
			var slope_behind: float = line.get_slope_at(my_distance - 2.0)
			var err_now: float = (line_now - car.lateral_pos) * usable
			var ff_v: float = slope_now * w * v * clampf(1.0 - absf(off) * 2.0, 0.0, 1.0)
			ff_accel = (slope_ahead - slope_behind) / 4.0 * w * v * v * clampf(1.0 - absf(off) * 2.0, 0.0, 1.0)
			desired = clampf(ff_v + err_now * tracking_gain, -max_lat, max_lat)
			error_m = err_now
		car.controls.hold_lateral = absf(desired) > 0.3 or absf(ff_accel) > 0.5
		steer = clampf((desired - car.lateral_velocity) / (accel * steer_tau) + ff_accel / accel, -1.0, 1.0)
		if absf(error_m) < 0.1 and absf(desired) < 0.3 and absf(ff_accel) < 0.5:
			car.controls.hold_lateral = false
			return 0.0
	else:
		if absf(error_m) < 0.1 and absf(desired) < 0.3:
			return 0.0
		steer = clampf(desired / max_lat, -1.0, 1.0)

	# turn-physics: ön lastikler kayarken (understeer) yayı daha da daraltma — direksiyonu aç.
	# Sola dönüşte (path_curvature > 0) iç taraf sol (-).
	var k_ai: float = phys.grip_curvature(car)
	if car.understeer_excess > 0.0 and k_ai != 0.0:
		var inward: float = -1.0 if k_ai > 0.0 else 1.0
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


## turn-physics: en az eğrilikli yarış çizgisi (dış-iç-dış), beceriye göre daraltılmış.
## Uzun düzlüklerde kişisel çizgi tercihi eklenir (herkes aynı şeritte tren olmasın).
func _racing_line_target(car: F1Car, spline: TrackSpline, line: RacingLine, preview: float) -> float:
	var d: float = car.distance_on_track
	var target: float = line.get_lat_at(d + preview) * line_usage
	if spline.get_curvature_at(d) < 0.08 and spline.get_curvature_at(d + 120.0) < 0.08:
		target += preferred_line * 0.35
	return target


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


## Şu anki sollama / savunma kayması (normalize; 0 = yarış çizgisinde).
func get_plan_offset() -> float:
	return _plan_offset
