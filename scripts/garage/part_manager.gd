class_name PartManager
extends RefCounted
## F1 AutoRace PC — 6 araç parçasının üretim, stat, birleştirme (merge) ve satış kuralları (Aşama 6).
##
## Saf mantık sınıfı: durum tutmaz (yalnızca uid sayacı), GameState ve GaragePanel kullanır.
##
## PARÇA ŞEMASI: {"uid": String, "part_type": int (GameConstants.PartType),
##                "level": int (1..13), "rarity": int (GameConstants.Rarity)}
##
## İLERLEME MODELİ:
##   güç çarpanı  m = GameConstants.get_part_stat_multiplier(seviye, nadirlik)   (1.0 → 9.0)
##   Güç Puanı    PR = 20 · m                                                    (20 → 180)
##   ilerleme     t = (m - 1) / (m_maks - 1)                                     (0.0 → 1.0)
##   Her alt stat, besleyen parçaların ağırlıklı t ortalamasıdır (ana 1.0, ikincil 0.5).
##   Fizik çarpanı = lerp(Sv.1 Sıradan değeri, Sv.13 Efsanevi değeri, t^0.9).
##
## GERÇEKÇİ F1 SINIRLARI (düzlük, kalibre referans 315 km/s):
##   Sv.1 Sıradan tam set  ≈ 0.970x  (~306 km/s, arka sıra)
##   Sv.7 Epik tam set     ≈ 1.003x  (~316 km/s, orta-üst sıra)
##   Sv.13 Efsanevi tam set ≈ 1.055x (~332 km/s, şampiyonluk aracı)
## F1Car ayrıca kart + DRS + hava koridoru dahil toplam hızı 360 km/s üstünde yumuşak sınırla azaltır (en fazla 400).

const MAIN_WEIGHT: float = 1.0
const SECONDARY_WEIGHT: float = 0.5
## t^0.9: orta seviyeler (Sv.7 Epik) hedeflenen ~1.005x düzlük çarpanına oturur.
const PROGRESS_CURVE: float = 0.9
## VIP stat bonusu ilerlemeye bu oranda eklenir (VIP 3: +%10 → +0.035 ilerleme ≈ +1 km/s).
const VIP_PROGRESS_SCALE: float = 0.35
const MAX_PROGRESS: float = 1.04
## F1Car.BASE_TOP_SPEED_KMH ile aynı referans (garaj gösterimi için tahmini düzlük hızı).
const REFERENCE_TOP_SPEED_KMH: float = 315.0
## Satış değeri: 20 · güç çarpanı · (1 + 0.5 · (seviye - 1)), 5'e yuvarlanır.
const SELL_BASE_VALUE: float = 20.0
const SELL_LEVEL_FACTOR: float = 0.5

## Fizik çarpanları: anahtar -> {kaynak stat, Sv.1 Sıradan değeri (t=0), Sv.13 Efsanevi değeri (t=1)}
const PHYSICS_RANGES: Dictionary = {
	"top_speed_mult": {"stat": "top_speed", "from": 0.970, "to": 1.055},
	"accel_mult": {"stat": "acceleration", "from": 0.950, "to": 1.100},
	"corner_grip_mult": {"stat": "corner_grip", "from": 0.988, "to": 1.030},
	"late_braking_bonus": {"stat": "braking", "from": -0.030, "to": 0.080},
	"lateral_agility_mult": {"stat": "lateral_agility", "from": 0.920, "to": 1.140},
	"ers_duration_mult": {"stat": "ers_power", "from": 0.940, "to": 1.150},
	"ers_power_mult": {"stat": "ers_power", "from": 0.950, "to": 1.100},
	"ers_cooldown_mult": {"stat": "ers_recovery", "from": 1.080, "to": 0.840},
	"slipstream_mult": {"stat": "ers_recovery", "from": 0.950, "to": 1.120},
	"contact_loss_mult": {"stat": "contact_resistance", "from": 1.100, "to": 0.700},
	"tire_wear_mult": {"stat": "tire_durability", "from": 1.080, "to": 0.800},
	"kerb_loss_mult": {"stat": "tire_durability", "from": 1.100, "to": 0.720},
}

## Kartsız / parçasız nötr araç (AI gridi: orta sıra referansı, pist kalibrasyonu bunu hedefler).
const NEUTRAL_PHYSICS: Dictionary = {
	"top_speed_mult": 1.0,
	"accel_mult": 1.0,
	"corner_grip_mult": 1.0,
	"late_braking_bonus": 0.0,
	"lateral_agility_mult": 1.0,
	"ers_duration_mult": 1.0,
	"ers_power_mult": 1.0,
	"ers_cooldown_mult": 1.0,
	"slipstream_mult": 1.0,
	"contact_loss_mult": 1.0,
	"tire_wear_mult": 1.0,
	"kerb_loss_mult": 1.0,
}

## Alt stat -> okunaklı bonus gösterimi (Sv.1 Sıradan'a göre kazanç).
##   mode "up": artış yüzdesi, "down": azalış yüzdesi, "points": yüzde puanı farkı.
const STAT_DISPLAY: Dictionary = {
	"top_speed": {"physics": "top_speed_mult", "mode": "up", "label": "düzlük hızı"},
	"acceleration": {"physics": "accel_mult", "mode": "up", "label": "ivmelenme"},
	"corner_grip": {"physics": "corner_grip_mult", "mode": "up", "label": "viraj hızı"},
	"braking": {"physics": "late_braking_bonus", "mode": "points", "label": "fren gücü"},
	"lateral_agility": {"physics": "lateral_agility_mult", "mode": "up", "label": "direksiyon tepkisi"},
	"ers_power": {"physics": "ers_duration_mult", "mode": "up", "label": "Overtake/DRS süresi"},
	"ers_recovery": {"physics": "ers_cooldown_mult", "mode": "down", "label": "ERS bekleme süresi"},
	"tire_durability": {"physics": "tire_wear_mult", "mode": "down", "label": "lastik aşınması"},
	"contact_resistance": {"physics": "contact_loss_mult", "mode": "down", "label": "temas hız kaybı"},
}

## Garajdaki 6 özet bar: skor anahtarı -> ortalaması alınan alt statlar.
const SCORE_GROUPS: Dictionary = {
	"top_speed_score": ["top_speed"],
	"accel_score": ["acceleration"],
	"corner_score": ["corner_grip"],
	"braking_score": ["braking"],
	"ers_score": ["ers_power", "ers_recovery"],
	"durability_score": ["tire_durability", "contact_resistance", "lateral_agility"],
}

## Garaj barlarının sırası ve Türkçe adları.
const SCORE_ORDER: Array[String] = ["top_speed_score", "accel_score", "corner_score", "braking_score", "ers_score", "durability_score"]
const SCORE_NAMES: Dictionary = {
	"top_speed_score": "Maks. Hız",
	"accel_score": "İvmelenme",
	"corner_score": "Viraj Tutuşu",
	"braking_score": "Frenleme",
	"ers_score": "ERS Verimi",
	"durability_score": "Dayanıklılık / Çeviklik",
}
const SCORE_COLORS: Dictionary = {
	"top_speed_score": Color(0.88, 0.02, 0.0),
	"accel_score": Color(1.0, 0.55, 0.10),
	"corner_score": Color(0.20, 0.80, 0.45),
	"braking_score": Color(0.95, 0.80, 0.20),
	"ers_score": Color(0.30, 0.75, 1.0),
	"durability_score": Color(0.70, 0.72, 0.85),
}

static var _uid_counter: int = 1000


# ==============================================================================
# ÜRETİM
# ==============================================================================
static func create_part(part_type: int, level: int, rarity: int) -> Dictionary:
	_uid_counter += 1
	return {
		"uid": "part_%d" % _uid_counter,
		"part_type": part_type,
		"level": clampi(level, GameConstants.MIN_PART_LEVEL, GameConstants.MAX_PART_LEVEL),
		"rarity": clampi(rarity, GameConstants.Rarity.COMMON, GameConstants.Rarity.LEGENDARY),
	}


## Kayıttan yüklenen parçalarla uid çakışmasını önler (Aşama 13 kayıt sistemi için).
static func sync_uid_counter(parts: Array) -> void:
	for value: Variant in parts:
		if not value is Dictionary:
			continue
		var uid: String = String((value as Dictionary).get("uid", ""))
		if uid.begins_with("part_"):
			var number_text: String = uid.substr(5).get_slice("_", 0)
			if number_text.is_valid_int():
				_uid_counter = maxi(_uid_counter, number_text.to_int())


## Eski şemayı ("type") yeni şemaya ("part_type") çevirir; eksik alanları doldurur.
static func normalize_part(part: Dictionary) -> Dictionary:
	if part.is_empty():
		return part
	if not part.has("part_type"):
		part["part_type"] = int(part.get("type", GameConstants.PartType.ENGINE))
	part.erase("type")
	part["level"] = clampi(int(part.get("level", 1)), GameConstants.MIN_PART_LEVEL, GameConstants.MAX_PART_LEVEL)
	part["rarity"] = clampi(int(part.get("rarity", 0)), GameConstants.Rarity.COMMON, GameConstants.Rarity.LEGENDARY)
	if String(part.get("uid", "")).is_empty():
		_uid_counter += 1
		part["uid"] = "part_%d" % _uid_counter
	return part


# ==============================================================================
# SORGULAR
# ==============================================================================
static func get_part_type(part: Dictionary) -> int:
	return GameConstants.get_part_type_of(part)


static func get_part_type_name(part_type: int) -> String:
	return GameConstants.get_part_name(part_type)


static func get_part_main_stat(part_type: int) -> String:
	return String((GameConstants.PART_DATA.get(part_type, {}) as Dictionary).get("main", ""))


static func get_part_secondary_stat(part_type: int) -> String:
	return String((GameConstants.PART_DATA.get(part_type, {}) as Dictionary).get("secondary", ""))


static func get_power_multiplier(part: Dictionary) -> float:
	if part.is_empty():
		return 1.0
	return GameConstants.get_part_stat_multiplier(int(part.get("level", 1)), int(part.get("rarity", 0)))


## Parçanın 0..1 ilerleme oranı (Sv.1 Sıradan = 0, Sv.13 Efsanevi = 1).
static func get_part_progress(part: Dictionary) -> float:
	if part.is_empty():
		return 0.0
	var max_multiplier: float = GameConstants.get_max_part_stat_multiplier()
	return clampf((get_power_multiplier(part) - 1.0) / maxf(max_multiplier - 1.0, 0.001), 0.0, 1.0)


## Seviye 1 Sıradan ~20 PR → Seviye 13 Efsanevi ~180 PR.
static func get_part_power_rating(part: Dictionary) -> int:
	if part.is_empty():
		return 0
	return roundi(GameConstants.PART_BASE_POWER_RATING * get_power_multiplier(part))


## O tek parçanın ilgili statlara katkısı (Sv.1 Sıradan parçaya göre kazanç) ve okunaklı metinleri.
## Dönen: {part_type, level, rarity, power_rating, progress, main_stat, secondary_stat,
##         bonuses: Array[{stat, name, role, value, text}], summary: String, top_speed_kmh_gain: float}
static func get_part_stat_bonuses(part: Dictionary) -> Dictionary:
	var result: Dictionary = {
		"part_type": -1, "level": 0, "rarity": 0, "power_rating": 0, "progress": 0.0,
		"main_stat": "", "secondary_stat": "", "bonuses": [], "summary": "", "top_speed_kmh_gain": 0.0,
	}
	if part.is_empty():
		return result
	var part_type: int = get_part_type(part)
	var progress: float = get_part_progress(part)
	var weights: Dictionary = _get_stat_weights()
	var bonuses: Array[Dictionary] = []
	var summary_parts: PackedStringArray = PackedStringArray()
	var main_stat: String = get_part_main_stat(part_type)
	var secondary_stat: String = get_part_secondary_stat(part_type)
	var kmh_gain: float = 0.0

	for stat_key: String in [main_stat, secondary_stat]:
		if stat_key.is_empty():
			continue
		var stat_weights: Dictionary = weights.get(stat_key, {})
		var total_weight: float = 0.0
		for weight: Variant in stat_weights.values():
			total_weight += float(weight)
		var own_weight: float = float(stat_weights.get(part_type, 0.0))
		var share: float = own_weight / maxf(total_weight, 0.001)
		var value: float = get_stat_display_value(stat_key, progress * share)
		var text: String = format_stat_bonus(stat_key, value)
		var role: String = "Ana" if stat_key == main_stat else "İkincil"
		bonuses.append({
			"stat": stat_key,
			"name": GameConstants.get_stat_name(stat_key),
			"role": role,
			"value": value,
			"text": text,
		})
		summary_parts.append("%s %s" % [GameConstants.get_stat_name(stat_key), text])
		if stat_key == "top_speed":
			kmh_gain = REFERENCE_TOP_SPEED_KMH * (_physics_value("top_speed_mult", progress * share) - _physics_value("top_speed_mult", 0.0))

	result["part_type"] = part_type
	result["level"] = int(part.get("level", 1))
	result["rarity"] = int(part.get("rarity", 0))
	result["power_rating"] = get_part_power_rating(part)
	result["progress"] = progress
	result["main_stat"] = main_stat
	result["secondary_stat"] = secondary_stat
	result["bonuses"] = bonuses
	result["summary"] = "  •  ".join(summary_parts)
	result["top_speed_kmh_gain"] = kmh_gain
	return result


## Stat için Sv.1 Sıradan'a göre kazanç (oran). progress: o stat'ın 0..1 ilerlemesi.
static func get_stat_display_value(stat_key: String, progress: float) -> float:
	var display: Dictionary = STAT_DISPLAY.get(stat_key, {})
	if display.is_empty():
		return 0.0
	var physics_key: String = String(display["physics"])
	var base_value: float = _physics_value(physics_key, 0.0)
	var current: float = _physics_value(physics_key, progress)
	match String(display["mode"]):
		"down":
			return (base_value - current) / maxf(absf(base_value), 0.001)
		"points":
			return current - base_value
	return current / maxf(base_value, 0.001) - 1.0


## "+%2.4 düzlük hızı" / "-%8 lastik aşınması"
static func format_stat_bonus(stat_key: String, value: float) -> String:
	var display: Dictionary = STAT_DISPLAY.get(stat_key, {})
	var label: String = String(display.get("label", stat_key))
	var sign_text: String = "-" if String(display.get("mode", "up")) == "down" else "+"
	return "%s%%%s %s" % [sign_text, _format_percent_number(value * 100.0), label]


# ==============================================================================
# BİRLEŞTİRME (MERGE)
# ==============================================================================
## Aynı tür + aynı seviye + seviye < 13 + farklı uid.
static func can_merge(primary: Dictionary, donor: Dictionary) -> bool:
	return GameConstants.can_merge(primary, donor)


## Sv.1→2: 100 Para ... Sv.12→13: 5.500 Para.
static func get_merge_cost(current_level: int) -> int:
	return GameConstants.get_merge_cost(current_level)


## Birleştirme sonucunun önizlemesi (parçaları değiştirmez). Birleştirilemiyorsa boş sözlük.
## Dönen: {uid, part_type, level, rarity, power_rating, power_rating_before, pr_gain, cost,
##         rarity_upgraded, bonuses, bonuses_before}
static func get_merge_result_preview(primary: Dictionary, donor: Dictionary) -> Dictionary:
	if not can_merge(primary, donor):
		return {}
	var result_part: Dictionary = {
		"uid": String(primary.get("uid", "")),
		"part_type": get_part_type(primary),
		"level": GameConstants.get_merge_result_level(int(primary.get("level", 1))),
		"rarity": GameConstants.get_merge_result_rarity(int(primary.get("rarity", 0)), int(donor.get("rarity", 0))),
	}
	var before_pr: int = get_part_power_rating(primary)
	var after_pr: int = get_part_power_rating(result_part)
	result_part["power_rating"] = after_pr
	result_part["power_rating_before"] = before_pr
	result_part["pr_gain"] = after_pr - before_pr
	result_part["cost"] = get_merge_cost(int(primary.get("level", 1)))
	result_part["rarity_upgraded"] = int(result_part["rarity"]) > int(primary.get("rarity", 0))
	result_part["bonuses"] = get_part_stat_bonuses(result_part)
	result_part["bonuses_before"] = get_part_stat_bonuses(primary)
	return result_part


## İstenmeyen parçanın satış değeri: Sv.1 Sıradan 20 Para → Sv.13 Efsanevi ~1.260 Para.
static func get_sell_value(part: Dictionary) -> int:
	if part.is_empty():
		return 0
	var level: int = int(part.get("level", 1))
	var raw: float = SELL_BASE_VALUE * get_power_multiplier(part) * (1.0 + SELL_LEVEL_FACTOR * float(level - 1))
	return maxi(roundi(raw / 5.0) * 5, 5)


# ==============================================================================
# ARAÇ STATLARI
# ==============================================================================
## Takılı parçalardan (PartType -> parça) aracın gösterim değerlerini ve fizik çarpanlarını hesaplar.
## Dönen sözlük:
##   Gösterim: power_rating, est_top_speed_kmh, top_speed_score, accel_score, corner_score,
##             braking_score, ers_score, durability_score, parts_pr {PartType: PR}, stat_progress
##   Fizik:    top_speed_mult, accel_mult, corner_grip_mult, late_braking_bonus, lateral_agility_mult,
##             ers_duration_mult, ers_power_mult, ers_cooldown_mult, slipstream_mult,
##             contact_loss_mult, tire_wear_mult, kerb_loss_mult
##   Uyumluluk: top_speed_kmh, overall, vip_level, vip_stat_bonus
## driver_stat_bonus: Aşama 7 pilot genel stat bonusu (ilerlemeye doğrudan eklenir, ör. Efsanevi +0.06).
static func calculate_car_stats(equipped_parts: Dictionary, vip_level: int, driver_stat_bonus: float = 0.0) -> Dictionary:
	var part_progress: Dictionary = {}
	var parts_pr: Dictionary = {}
	var power_rating: int = 0
	for part_type: int in GameConstants.PartType.values():
		var part: Dictionary = {}
		if equipped_parts.has(part_type) and equipped_parts[part_type] is Dictionary:
			part = equipped_parts[part_type]
		part_progress[part_type] = get_part_progress(part)
		var pr: int = get_part_power_rating(part)
		parts_pr[part_type] = pr
		power_rating += pr

	var vip_bonus: float = 0.0
	var clamped_vip: int = clampi(vip_level, 0, GameConstants.MAX_VIP_LEVEL)
	if GameConstants.VIP_DATA.has(clamped_vip):
		vip_bonus = float((GameConstants.VIP_DATA[clamped_vip] as Dictionary).get("stat_bonus", 0.0))

	# Alt stat ilerlemeleri (ağırlıklı ortalama + VIP)
	var weights: Dictionary = _get_stat_weights()
	var stat_progress: Dictionary = {}
	for stat_key: String in GameConstants.PART_STAT_KEYS:
		var stat_weights: Dictionary = weights.get(stat_key, {})
		var weighted: float = 0.0
		var total_weight: float = 0.0
		for part_type: int in stat_weights.keys():
			var weight: float = float(stat_weights[part_type])
			weighted += float(part_progress.get(part_type, 0.0)) * weight
			total_weight += weight
		var progress: float = weighted / total_weight if total_weight > 0.0 else 0.0
		stat_progress[stat_key] = clampf(progress + maxf(driver_stat_bonus, 0.0), 0.0, MAX_PROGRESS + 0.06)

	var stats: Dictionary = {}
	for physics_key: String in PHYSICS_RANGES.keys():
		var range_data: Dictionary = PHYSICS_RANGES[physics_key]
		stats[physics_key] = snappedf(_physics_value(physics_key, float(stat_progress.get(String(range_data["stat"]), 0.0))), 0.0001)

	for score_key: String in SCORE_ORDER:
		var group: Array = SCORE_GROUPS[score_key]
		var sum: float = 0.0
		for stat_key: Variant in group:
			sum += float(stat_progress.get(String(stat_key), 0.0))
		var average: float = sum / float(maxi(group.size(), 1))
		stats[score_key] = snappedf(GameConstants.STAT_SCORE_MIN + (GameConstants.STAT_SCORE_MAX - GameConstants.STAT_SCORE_MIN) * average, 0.1)

	var est_kmh: float = snappedf(REFERENCE_TOP_SPEED_KMH * float(stats["top_speed_mult"]), 0.1)
	stats["power_rating"] = power_rating
	stats["est_top_speed_kmh"] = est_kmh
	stats["parts_pr"] = parts_pr
	stats["stat_progress"] = stat_progress
	stats["vip_level"] = clamped_vip
	stats["vip_stat_bonus"] = vip_bonus
	stats["driver_stat_bonus"] = maxf(driver_stat_bonus, 0.0)
	# Geriye dönük uyumluluk (Aşama 1–5 arayüz anahtarları)
	stats["top_speed_kmh"] = est_kmh
	stats["overall"] = power_rating
	stats["top_speed"] = stats["top_speed_score"]
	stats["acceleration"] = stats["accel_score"]
	stats["cornering"] = stats["corner_score"]
	stats["braking"] = stats["braking_score"]
	stats["ers_power"] = stats["ers_score"]
	stats["durability"] = stats["durability_score"]
	return stats


## AI araçları için nötr statlar (tüm fizik çarpanları 1.0; orta sıra referans aracı).
static func get_neutral_car_stats() -> Dictionary:
	var stats: Dictionary = NEUTRAL_PHYSICS.duplicate()
	stats["power_rating"] = 0
	stats["est_top_speed_kmh"] = REFERENCE_TOP_SPEED_KMH
	return stats


## Referans: 6 parçanın tamamı Seviye 1 Sıradan, VIP yok.
static func get_baseline_car_stats() -> Dictionary:
	var parts: Dictionary = {}
	for part_type: int in GameConstants.PartType.values():
		parts[part_type] = {"uid": "baseline_%d" % part_type, "part_type": part_type, "level": 1, "rarity": GameConstants.Rarity.COMMON}
	return calculate_car_stats(parts, 0)


## İki stat sözlüğü arasındaki fark (garaj canlı karşılaştırması için).
static func compare_car_stats(current: Dictionary, candidate: Dictionary) -> Dictionary:
	var diff: Dictionary = {
		"power_rating": int(candidate.get("power_rating", 0)) - int(current.get("power_rating", 0)),
		"est_top_speed_kmh": float(candidate.get("est_top_speed_kmh", 0.0)) - float(current.get("est_top_speed_kmh", 0.0)),
	}
	for score_key: String in SCORE_ORDER:
		diff[score_key] = float(candidate.get(score_key, 0.0)) - float(current.get(score_key, 0.0))
	return diff


# ==============================================================================
# İÇ YARDIMCILAR
# ==============================================================================
## stat -> {PartType: ağırlık}, GameConstants.PART_DATA'nın "main"/"secondary" alanlarından üretilir.
static func _get_stat_weights() -> Dictionary:
	var weights: Dictionary = {}
	for part_type: int in GameConstants.PartType.values():
		var info: Dictionary = GameConstants.PART_DATA.get(part_type, {})
		var main_stat: String = String(info.get("main", ""))
		var secondary_stat: String = String(info.get("secondary", ""))
		if not main_stat.is_empty():
			if not weights.has(main_stat):
				weights[main_stat] = {}
			(weights[main_stat] as Dictionary)[part_type] = MAIN_WEIGHT
		if not secondary_stat.is_empty():
			if not weights.has(secondary_stat):
				weights[secondary_stat] = {}
			(weights[secondary_stat] as Dictionary)[part_type] = SECONDARY_WEIGHT
	return weights


## Fizik değeri: lerp(from, to, eğri(t)). t > 1 (VIP) doğrusal ve hafif devam eder.
static func _physics_value(physics_key: String, progress: float) -> float:
	var range_data: Dictionary = PHYSICS_RANGES.get(physics_key, {})
	if range_data.is_empty():
		return float(NEUTRAL_PHYSICS.get(physics_key, 1.0))
	var curved: float
	if progress <= 1.0:
		curved = pow(maxf(progress, 0.0), PROGRESS_CURVE)
	else:
		curved = 1.0 + (progress - 1.0) * PROGRESS_CURVE
	return lerpf(float(range_data["from"]), float(range_data["to"]), curved)


static func _format_percent_number(value: float) -> String:
	var absolute: float = absf(value)
	if absolute < 0.05:
		return "0"
	if absf(absolute - roundf(absolute)) < 0.05:
		return "%d" % roundi(absolute)
	return "%.1f" % absolute
