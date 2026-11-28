class_name CardEffectManager
extends RefCounted
## F1 AutoRace PC — Oyuncunun yarış içinde topladığı yetenek kartlarının etki motoru (Aşama 5).
##
## • collected_cards: bu yarışta seçilen tüm kartlar (sonuç ekranı ve HUD rozetleri için).
## • timed_effects: süreli buff'lar (ERS Tam Güç, Sollama İvmesi).
## • Pasif kartlar _passive sözlüğünde toplanır; F1Car her karede get_combined_multipliers()
##   ile gerçekçi F1 tavanlarıyla sınırlandırılmış çarpanları okur.
##
## GERÇEKÇİ F1 TAVANLARI: kart kaynaklı hız çarpanı en fazla 1.30x (güvenlik). F1Car ayrıca hava koridoru
## ve DRS dahil toplamı 360 km/s üstünde yumuşak sınırla (F1Car.soft_speed_cap) azaltır; güvenlik tavanı 400 km/s.

const MAX_TOP_SPEED_MULT: float = 1.30
const MAX_CORNER_SPEED_MULT: float = 1.14
const MAX_ACCEL_MULT: float = 1.40
const MAX_LATE_BRAKING: float = 0.30
const MAX_SLIPSTREAM_MULT: float = 2.0
const MAX_OVERTAKE_DURATION_ADD: float = 2.5
const MIN_OVERTAKE_COOLDOWN_MULT: float = 0.5
const MAX_OVERTAKE_CHARGE_MULT: float = 1.6
const MAX_DRS_POWER_MULT: float = 1.30
const MIN_KERB_LOSS_MULT: float = 0.10
const MAX_LATERAL_AGILITY_MULT: float = 1.35
const MIN_CONTACT_LOSS_MULT: float = 0.15
const MIN_TIRE_WEAR_MULT: float = 0.45
## Kısa yarışta (lastik aşınması yok) Lastik Yönetimi aşınma azaltmasının tutuşa dönüşme oranı (%22 → +%2.2 viraj).
const TIRE_WEAR_TO_GRIP: float = 0.10

## Aynı tetikleyici kart birden fazla seçildiğinde: 1. kopya %100, 2. %50, 3. %25 ... etki.
const SURGE_STACK_FALLOFF: float = 0.5
const MAX_SURGE_BOOST: float = 0.14
const MAX_SURGE_DURATION: float = 0.9

## Kartı olmayan araç için nötr çarpanlar (F1Car varsayılanları).
const NEUTRAL_MULTIPLIERS: Dictionary = {
	"top_speed_mult": 1.0,
	"corner_speed_mult": 1.0,
	"accel_mult": 1.0,
	"late_braking_bonus": 0.0,
	"slipstream_mult": 1.0,
	"overtake_duration_add": 0.0,
	"overtake_cooldown_mult": 1.0,
	"overtake_charge_mult": 1.0,
	"overtake_power_mult": 1.0,
	"kerb_loss_mult": 1.0,
	"lateral_agility_mult": 1.0,
	"contact_loss_mult": 1.0,
	"tire_wear_mult": 1.0,
	"is_card_boosting": false,
}

## Pasif değer anahtarları (SkillCardDatabase şablon "values" anahtarlarıyla aynı).
const PASSIVE_KEYS: Array[String] = [
	"corner_speed", "top_speed", "acceleration", "slipstream_bonus", "overtake_duration_add",
	"drs_power", "cooldown_reduction", "charge_rate", "late_braking", "kerb_resistance",
	"lateral_agility", "contact_resistance", "clean_air_speed", "dirty_air_bonus",
	"rhythm_per_lap", "tire_wear_reduction", "tire_grip",
]

var collected_cards: Array[Dictionary] = []
## {id, card_id, label, color, rarity, top_speed, acceleration, duration, remaining}
var timed_effects: Array[Dictionary] = []

var _passive: Dictionary = {}
## Sollama İvmesi kopyaları: {boost, duration, rarity, color}
var _surge_cards: Array[Dictionary] = []
var _rhythm_stacks: int = 0
var _effect_counter: int = 0
## Saklanan ERS şarjları (ERS Tam Güç kartı): {card, speed, accel, duration, rarity}. use_ers() ile kullanılır.
var ers_charges: Array[Dictionary] = []
## GP lastik aşınması açık mı (RaceManager ayarlar). Kapalıysa (kısa yarış) Lastik Yönetimi kartının aşınma
## azaltması işe yaramaz → onun yerine ek viraj tutuşu (tire_wear_reduction · TIRE_WEAR_TO_GRIP).
var tire_wear_active: bool = false


func _init() -> void:
	reset()


func reset() -> void:
	collected_cards.clear()
	timed_effects.clear()
	_surge_cards.clear()
	ers_charges.clear()
	_rhythm_stacks = 0
	_passive.clear()
	for key: String in PASSIVE_KEYS:
		_passive[key] = 0.0


# ==============================================================================
# KART UYGULAMA
# ==============================================================================
## Seçilen kartı uygular: anlıksa süreli buff başlatır, pasif/koşullu/kümülatifse birikimli
## stat sözlüğüne işler; tetikleyiciyse sollama listesine ekler. Ardından aracın çarpanlarını yeniler.
func apply_card(card: Dictionary, target_car: F1Car) -> void:
	if card.is_empty():
		return
	collected_cards.append(card.duplicate(true))
	var card_id: String = String(card.get("id", ""))
	var category: String = String(card.get("category", SkillCardDatabase.CATEGORY_PASSIVE))
	var values: Dictionary = card.get("values", {})

	match category:
		SkillCardDatabase.CATEGORY_INSTANT:
			if card_id == "ers_full_power":
				# ERS artık saklanır: Q (oyuncu) / uzun düzlük (AI) ile kullanılır; birden fazlası birikir.
				ers_charges.append({
					"card": card.duplicate(true),
					"speed": float(values.get("speed", 0.0)),
					"accel": float(values.get("accel", 0.0)),
					"duration": float(values.get("duration", 3.0)),
					"rarity": int(card.get("rarity", 0)),
				})
		SkillCardDatabase.CATEGORY_TRIGGER:
			if card_id == "overtake_surge":
				_surge_cards.append({
					"boost": float(values.get("boost", 0.0)),
					"duration": float(values.get("duration", 0.5)),
					"rarity": int(card.get("rarity", 0)),
					"color": card.get("rarity_color", Color.WHITE),
				})
		_:
			for key: String in values.keys():
				if _passive.has(key):
					_passive[key] = float(_passive[key]) + float(values[key])

	if target_car != null:
		if target_car.card_manager != self:
			target_car.set_card_manager(self)
		else:
			target_car.refresh_card_multipliers()


## Oyuncu bir aracı geçti. "Sollama İvmesi" varsa süreli hızlanmayı tetikler.
## Dönen: tetiklendiyse true (HUD bildirimi için).
func on_player_overtake(target_car: F1Car) -> bool:
	if _surge_cards.is_empty():
		return false
	var boosts: Array[float] = []
	var duration: float = 0.0
	var best_rarity: int = 0
	var best_color: Color = Color.WHITE
	for surge: Dictionary in _surge_cards:
		boosts.append(float(surge["boost"]))
		duration = maxf(duration, float(surge["duration"]))
		if int(surge["rarity"]) >= best_rarity:
			best_rarity = int(surge["rarity"])
			best_color = surge["color"]
	boosts.sort()
	boosts.reverse()
	var total_boost: float = 0.0
	var weight: float = 1.0
	for boost: float in boosts:
		total_boost += boost * weight
		weight *= SURGE_STACK_FALLOFF
	total_boost = minf(total_boost, MAX_SURGE_BOOST)
	duration = minf(duration, MAX_SURGE_DURATION)

	# Zaten aktif bir sollama ivmesi varsa yeniden başlatılır (üst üste binmez).
	for effect: Dictionary in timed_effects:
		if String(effect["card_id"]) == "overtake_surge":
			effect["top_speed"] = total_boost
			effect["acceleration"] = total_boost
			effect["duration"] = duration
			effect["remaining"] = duration
			if target_car != null:
				target_car.refresh_card_multipliers()
			return true

	_effect_counter += 1
	timed_effects.append({
		"id": "surge_%d" % _effect_counter,
		"card_id": "overtake_surge",
		"label": "SOLLAMA İVMESİ",
		"color": best_color,
		"rarity": best_rarity,
		"top_speed": total_boost,
		"acceleration": total_boost,
		"duration": duration,
		"remaining": duration,
	})
	if target_car != null:
		target_car.refresh_card_multipliers()
	return true


## Oyuncu turu tamamladı. "Yarış Ritmi" varsa kademe 1 artar (en fazla 5).
## Dönen: kademe arttıysa true.
func on_player_lap_completed(target_car: F1Car) -> bool:
	if float(_passive.get("rhythm_per_lap", 0.0)) <= 0.0:
		return false
	if _rhythm_stacks >= SkillCardDatabase.RHYTHM_MAX_STACKS:
		return false
	_rhythm_stacks += 1
	if target_car != null:
		target_car.refresh_card_multipliers()
	return true


## Süreli buff'ların kalan süresini azaltır, bitenleri temizler. delta zaten F1Car'da sınırlandırılmıştır.
func update(delta: float) -> void:
	if timed_effects.is_empty():
		return
	for i: int in range(timed_effects.size() - 1, -1, -1):
		var effect: Dictionary = timed_effects[i]
		effect["remaining"] = float(effect["remaining"]) - delta
		if float(effect["remaining"]) <= 0.0:
			timed_effects.remove_at(i)


# ==============================================================================
# ÇARPANLAR
# ==============================================================================
## F1Car'ın her karede okuduğu, gerçekçi F1 tavanlı çarpanlar.
func get_combined_multipliers(is_clean_air: bool, is_close_following: bool) -> Dictionary:
	var rhythm_bonus: float = float(_passive["rhythm_per_lap"]) * float(_rhythm_stacks)

	var timed_top: float = 0.0
	var timed_accel: float = 0.0
	for effect: Dictionary in timed_effects:
		timed_top += float(effect["top_speed"])
		timed_accel += float(effect["acceleration"])

	var top: float = float(_passive["top_speed"]) + timed_top + rhythm_bonus
	var corner: float = float(_passive["corner_speed"]) + float(_passive["tire_grip"]) + rhythm_bonus
	if not tire_wear_active:
		corner += float(_passive["tire_wear_reduction"]) * TIRE_WEAR_TO_GRIP
	if is_clean_air:
		top += float(_passive["clean_air_speed"])
		corner += float(_passive["clean_air_speed"])
	if is_close_following:
		corner += float(_passive["dirty_air_bonus"])
	var accel: float = float(_passive["acceleration"]) + timed_accel

	return {
		"top_speed_mult": clampf(1.0 + top, 1.0, MAX_TOP_SPEED_MULT),
		"corner_speed_mult": clampf(1.0 + corner, 1.0, MAX_CORNER_SPEED_MULT),
		"accel_mult": clampf(1.0 + accel, 1.0, MAX_ACCEL_MULT),
		"late_braking_bonus": clampf(float(_passive["late_braking"]), 0.0, MAX_LATE_BRAKING),
		"slipstream_mult": clampf(1.0 + float(_passive["slipstream_bonus"]), 1.0, MAX_SLIPSTREAM_MULT),
		"overtake_duration_add": clampf(float(_passive["overtake_duration_add"]), 0.0, MAX_OVERTAKE_DURATION_ADD),
		"overtake_cooldown_mult": clampf(1.0 - float(_passive["cooldown_reduction"]), MIN_OVERTAKE_COOLDOWN_MULT, 1.0),
		"overtake_charge_mult": clampf(1.0 + float(_passive["charge_rate"]), 1.0, MAX_OVERTAKE_CHARGE_MULT),
		"overtake_power_mult": clampf(1.0 + float(_passive["drs_power"]), 1.0, MAX_DRS_POWER_MULT),
		"kerb_loss_mult": clampf(1.0 - float(_passive["kerb_resistance"]), MIN_KERB_LOSS_MULT, 1.0),
		"lateral_agility_mult": clampf(1.0 + float(_passive["lateral_agility"]), 1.0, MAX_LATERAL_AGILITY_MULT),
		"contact_loss_mult": clampf(1.0 - float(_passive["contact_resistance"]), MIN_CONTACT_LOSS_MULT, 1.0),
		"tire_wear_mult": clampf(1.0 - float(_passive["tire_wear_reduction"]), MIN_TIRE_WEAR_MULT, 1.0),
		"is_card_boosting": not timed_effects.is_empty(),
	}


# ==============================================================================
# SORGULAR
# ==============================================================================
func get_active_timed_effects() -> Array[Dictionary]:
	return timed_effects.duplicate()


func get_collected_cards() -> Array[Dictionary]:
	return collected_cards.duplicate()


func get_card_count() -> int:
	return collected_cards.size()


func has_card(card_id: String) -> bool:
	for card: Dictionary in collected_cards:
		if String(card.get("id", "")) == card_id:
			return true
	return false


func get_rhythm_stacks() -> int:
	return _rhythm_stacks


func get_passive_totals() -> Dictionary:
	return _passive.duplicate()


# ==============================================================================
# İÇ MANTIK
# ==============================================================================
func _start_timed_effect(prefix: String, card: Dictionary, top_speed: float, acceleration: float, duration: float) -> void:
	_effect_counter += 1
	timed_effects.append({
		"id": "%s_%d" % [prefix, _effect_counter],
		"card_id": String(card.get("id", "")),
		"label": String(card.get("hud_label", "KART")),
		"color": card.get("rarity_color", Color.WHITE),
		"rarity": int(card.get("rarity", 0)),
		"top_speed": top_speed,
		"acceleration": acceleration,
		"duration": maxf(duration, 0.1),
		"remaining": maxf(duration, 0.1),
	})


## ERS şarjı kullan (oyuncu Q, AI uzun düzlükte). En güçlü şarj kullanılır. ERS zaten aktifse yeni şarj
## ÜZERİNE EKLENİR: kalan süreye eklenir, güç ikisinin büyüğü olur. Dönen: kullanıldıysa true.
func use_ers(target_car: F1Car) -> bool:
	if ers_charges.is_empty():
		return false
	var best: int = 0
	for i: int in range(ers_charges.size()):
		if float(ers_charges[i]["speed"]) > float(ers_charges[best]["speed"]):
			best = i
	var charge: Dictionary = ers_charges[best]
	ers_charges.remove_at(best)
	var stacked: bool = false
	for effect: Dictionary in timed_effects:
		if String(effect["card_id"]) == "ers_full_power":
			effect["remaining"] = float(effect["remaining"]) + float(charge["duration"])
			effect["duration"] = float(effect["remaining"])
			effect["top_speed"] = maxf(float(effect["top_speed"]), float(charge["speed"]))
			effect["acceleration"] = maxf(float(effect["acceleration"]), float(charge["accel"]))
			stacked = true
			break
	if not stacked:
		_start_timed_effect("ers", charge["card"], float(charge["speed"]), float(charge["accel"]), float(charge["duration"]))
	if target_car != null:
		target_car.refresh_card_multipliers()
	return true


func get_ers_charge_count() -> int:
	return ers_charges.size()


func is_ers_active() -> bool:
	for effect: Dictionary in timed_effects:
		if String(effect["card_id"]) == "ers_full_power":
			return true
	return false
