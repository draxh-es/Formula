class_name SkillCardDatabase
extends RefCounted
## F1 AutoRace PC — Tur içi yetenek kartı havuzu (Aşama 5).
##
## 16 kart, 5 nadirlik seviyesi (Sıradan, Nadir, Epik, Mitik, Efsanevi).
## Tüm değerler gerçek F1 fiziği içinde dengelenmiştir: kartlar üst üste binse bile
## Kart hız çarpanı en fazla 1.30x; düzlük + DRS + ERS 360 km/s üstünde yumuşak sınırla azalır (en fazla 400).
##
## Şablon alanları:
##   id, name, hud_label (HUD'da BÜYÜK HARF), short (rozet kısaltması), category,
##   values: {değer_anahtarı: [Sıradan, Nadir, Epik, Mitik, Efsanevi]}
##
## Üretilen kart (roll_card_choices / build_card):
##   {uid, id, name, hud_label, short, category, category_label, category_color,
##    rarity, rarity_name, rarity_label, rarity_color, values: {anahtar: float}, description}

const CATEGORY_INSTANT: String = "instant"
const CATEGORY_PASSIVE: String = "passive"
const CATEGORY_TRIGGER: String = "trigger"
const CATEGORY_CONDITIONAL: String = "conditional"
const CATEGORY_CUMULATIVE: String = "cumulative"

const CATEGORY_LABELS: Dictionary = {
	"instant": "ANLIK",
	"passive": "PASİF",
	"trigger": "TETİKLEYİCİ",
	"conditional": "KOŞULLU PASİF",
	"cumulative": "KÜMÜLATİF",
}

const CATEGORY_COLORS: Dictionary = {
	"instant": Color(1.0, 0.42, 0.18),
	"passive": Color(0.45, 0.78, 1.0),
	"trigger": Color(0.2, 0.9, 0.55),
	"conditional": Color(0.95, 0.85, 0.3),
	"cumulative": Color(0.85, 0.5, 1.0),
}

## GameConstants.Rarity sırasıyla büyük harfli Türkçe rozet metinleri (Türkçe İ/I doğru).
const RARITY_LABELS: Array[String] = ["SIRADAN", "NADİR", "EPİK", "MİTİK", "EFSANEVİ"]

const CARD_TEMPLATES: Array[Dictionary] = [
	{
		"id": "ers_full_power",
		"name": "ERS Tam Güç",
		"hud_label": "ERS TAM GÜÇ",
		"short": "ERS",
		"category": "instant",
		"values": {
			"speed": [0.055, 0.075, 0.095, 0.115, 0.135],
			"accel": [0.12, 0.15, 0.18, 0.21, 0.24],
			# Süre: bir şarjın toplam kazancı ≈ aynı nadirlikteki Temiz Hava Temposu kartının tur başına kazancı
			# (2026-11-29 kart dengesi: Temiz Hava %25 zayıfladı → süreler ×0.77; ölçüm CLAUDE.md "KART DENGESİ BANDI").
			"duration": [17.0, 25.0, 29.0, 32.0, 34.0],
		},
	},
	{
		"id": "apex_master",
		"name": "Apex Ustası",
		"hud_label": "APEX USTASI",
		"short": "APX",
		"category": "passive",
		"values": {
			"corner_speed": [0.014, 0.022, 0.031, 0.041, 0.052],
		},
	},
	{
		"id": "low_wing",
		"name": "Düşük Kanat Ayarı",
		"hud_label": "DÜŞÜK KANAT",
		"short": "KNT",
		"category": "passive",
		"values": {
			"top_speed": [0.010, 0.017, 0.024, 0.032, 0.040],
		},
	},
	{
		"id": "short_gearing",
		"name": "Kısa Vites Oranı",
		"hud_label": "KISA VİTES",
		"short": "VİT",
		"category": "passive",
		"values": {
			"acceleration": [0.085, 0.140, 0.200, 0.260, 0.320],
		},
	},
	{
		"id": "overtake_surge",
		"name": "Sollama İvmesi",
		"hud_label": "SOLLAMA İVMESİ",
		"short": "SOL",
		"category": "trigger",
		"values": {
			"boost": [0.045, 0.058, 0.072, 0.086, 0.100],
			"duration": [0.5, 0.6, 0.7, 0.8, 0.9],
		},
	},
	{
		"id": "deep_slipstream",
		"name": "Derin Hava Koridoru",
		"hud_label": "DERİN KORİDOR",
		"short": "KRD",
		"category": "passive",
		"values": {
			"slipstream_bonus": [0.15, 0.25, 0.35, 0.45, 0.55],
		},
	},
	{
		"id": "advanced_drs",
		"name": "Gelişmiş DRS Kanadı",
		"hud_label": "GELİŞMİŞ DRS",
		"short": "DRS",
		"category": "passive",
		"values": {
			"overtake_duration_add": [0.35, 0.60, 0.85, 1.10, 1.35],
			"drs_power": [0.05, 0.075, 0.10, 0.125, 0.15],
		},
	},
	{
		"id": "fast_mguk",
		"name": "Hızlı MGU-K Şarjı",
		"hud_label": "HIZLI MGU-K",
		"short": "MGU",
		"category": "passive",
		"values": {
			"cooldown_reduction": [0.10, 0.155, 0.21, 0.265, 0.32],
			"charge_rate": [0.10, 0.15, 0.20, 0.25, 0.30],
		},
	},
	{
		"id": "carbon_brakes",
		"name": "Karbon Fren Diskleri",
		"hud_label": "KARBON FREN",
		"short": "FRN",
		"category": "passive",
		"values": {
			"late_braking": [0.06, 0.10, 0.14, 0.18, 0.22],
		},
	},
	{
		"id": "suspension_balance",
		"name": "Süspansiyon Dengesi",
		"hud_label": "SÜSPANSİYON",
		"short": "SÜS",
		"category": "passive",
		"values": {
			"kerb_resistance": [0.25, 0.39, 0.53, 0.67, 0.80],
		},
	},
	{
		"id": "precise_steering",
		"name": "Hassas Direksiyon",
		"hud_label": "HASSAS DİREKSİYON",
		"short": "DİR",
		"category": "passive",
		"values": {
			"lateral_agility": [0.04, 0.07, 0.10, 0.13, 0.16],
			"corner_speed": [0.008, 0.014, 0.021, 0.028, 0.035],
		},
	},
	{
		"id": "defense_stability",
		"name": "Savunma Stabilitesi",
		"hud_label": "SAVUNMA",
		"short": "SAV",
		"category": "passive",
		"values": {
			"contact_resistance": [0.20, 0.32, 0.45, 0.58, 0.70],
		},
	},
	{
		"id": "clean_air_pace",
		"name": "Temiz Hava Temposu",
		"hud_label": "TEMİZ HAVA",
		"short": "TMZ",
		"category": "conditional",
		"values": {
			"clean_air_speed": [0.007, 0.011, 0.016, 0.021, 0.026],
		},
	},
	{
		"id": "close_follow_aero",
		"name": "Yakın Takip Aerodinamiği",
		"hud_label": "YAKIN TAKİP",
		"short": "TKP",
		"category": "conditional",
		"values": {
			"dirty_air_bonus": [0.012, 0.020, 0.028, 0.036, 0.045],
		},
	},
	{
		"id": "race_rhythm",
		"name": "Yarış Ritmi",
		"hud_label": "YARIŞ RİTMİ",
		"short": "RTM",
		"category": "cumulative",
		"values": {
			"rhythm_per_lap": [0.0020, 0.0031, 0.0042, 0.0054, 0.0065],
		},
	},
	{
		"id": "tire_management",
		"name": "Lastik Yönetimi",
		"hud_label": "LASTİK YÖNETİMİ",
		"short": "LST",
		"category": "passive",
		"values": {
			"tire_wear_reduction": [0.06, 0.10, 0.14, 0.18, 0.22],
			"tire_grip": [0.007, 0.010, 0.014, 0.018, 0.022],
		},
	},
]

## Yarış Ritmi kartının birikebileceği en fazla kademe.
const RHYTHM_MAX_STACKS: int = 5

static var _rng: RandomNumberGenerator = null
static var _uid_counter: int = 0


# ==============================================================================
# ŞABLON SORGULARI
# ==============================================================================
static func get_all_card_templates() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for template: Dictionary in CARD_TEMPLATES:
		result.append(template.duplicate(true))
	return result


static func get_template(card_id: String) -> Dictionary:
	for template: Dictionary in CARD_TEMPLATES:
		if String(template["id"]) == card_id:
			return template
	return {}


static func get_card_count() -> int:
	return CARD_TEMPLATES.size()


static func get_rarity_label(rarity: int) -> String:
	return RARITY_LABELS[clampi(rarity, 0, RARITY_LABELS.size() - 1)]


static func get_category_label(category: String) -> String:
	return String(CATEGORY_LABELS.get(category, "PASİF"))


static func get_category_color(category: String) -> Color:
	var value: Variant = CATEGORY_COLORS.get(category, Color.WHITE)
	return value if value is Color else Color.WHITE


# ==============================================================================
# RASTGELE SEÇİM
# ==============================================================================
## GameConstants.RARITY_DATA ağırlıkları + VIP_DATA nadirlik şans bonusu ile nadirlik seçer.
static func roll_rarity(vip_level: int = 0, rng: RandomNumberGenerator = null) -> int:
	var level: int = clampi(vip_level, 0, GameConstants.MAX_VIP_LEVEL)
	var luck: float = 0.0
	if GameConstants.VIP_DATA.has(level):
		luck = float((GameConstants.VIP_DATA[level] as Dictionary).get("rarity_luck_bonus", 0.0))
	var weights: Dictionary = GameConstants.get_adjusted_drop_weights(luck)
	var total: float = 0.0
	for rarity: int in GameConstants.Rarity.values():
		total += float(weights.get(rarity, 0.0))
	if total <= 0.0:
		return GameConstants.Rarity.COMMON
	var roll: float = (rng if rng != null else _get_rng()).randf() * total
	var cumulative: float = 0.0
	for rarity: int in GameConstants.Rarity.values():
		cumulative += float(weights.get(rarity, 0.0))
		if roll <= cumulative:
			return rarity
	return GameConstants.Rarity.COMMON


## Birbirinden farklı `count` kart ID'si seçer; her birine nadirlik atar ve kesin değerleri hesaplar.
## exclude_ids: mümkünse tekrar gelmemesi gereken kart ID'leri (ör. yenilemede mevcut seçenekler).
## rng: verilirse (ör. make_offer_rng) teklif deterministiktir — online'da sunucu ve istemci aynı kartları üretir.
static func roll_card_choices(count: int = 3, vip_level: int = 0, exclude_ids: Array[String] = [],
		rng: RandomNumberGenerator = null) -> Array[Dictionary]:
	if rng == null:
		rng = _get_rng()
	var preferred: Array[String] = []
	var fallback: Array[String] = []
	for template: Dictionary in CARD_TEMPLATES:
		var id: String = String(template["id"])
		if exclude_ids.has(id):
			fallback.append(id)
		else:
			preferred.append(id)
	_shuffle_strings(preferred, rng)
	_shuffle_strings(fallback, rng)
	var pool: Array[String] = preferred
	pool.append_array(fallback)

	var choices: Array[Dictionary] = []
	var wanted: int = clampi(count, 1, pool.size())
	for i: int in range(wanted):
		choices.append(build_card(pool[i], roll_rarity(vip_level, rng)))
	return choices


## Kart ID'si ve nadirlikten oynanabilir kart sözlüğü üretir.
static func build_card(card_id: String, rarity: int) -> Dictionary:
	var template: Dictionary = get_template(card_id)
	if template.is_empty():
		return {}
	var tier: int = clampi(rarity, 0, RARITY_LABELS.size() - 1)
	var values: Dictionary = {}
	var template_values: Dictionary = template["values"]
	for key: String in template_values.keys():
		var tiers: Array = template_values[key]
		values[key] = float(tiers[clampi(tier, 0, tiers.size() - 1)])
	var category: String = String(template["category"])
	_uid_counter += 1
	return {
		"uid": "%s_%d_%d" % [card_id, Time.get_ticks_msec(), _uid_counter],
		"id": card_id,
		"name": String(template["name"]),
		"hud_label": String(template["hud_label"]),
		"short": String(template["short"]),
		"category": category,
		"category_label": get_category_label(category),
		"category_color": get_category_color(category),
		"rarity": tier,
		"rarity_name": GameConstants.get_rarity_name(tier),
		"rarity_label": get_rarity_label(tier),
		"rarity_color": GameConstants.get_rarity_color(tier),
		"values": values,
		"description": build_description(card_id, values),
	}


# ==============================================================================
# DİNAMİK TÜRKÇE AÇIKLAMALAR
# ==============================================================================
static func build_description(card_id: String, values: Dictionary) -> String:
	match card_id:
		"ers_full_power":
			return "ERS şarjı: Q tuşuna bastığında %s sn boyunca +%s maks. hız ve +%s ivme. Birden fazla alınırsa birikir; aktifken basarsan süresine eklenir." % [
				format_seconds(_v(values, "duration")), format_percent(_v(values, "speed")), format_percent(_v(values, "accel"))]
		"apex_master":
			return "Virajlardaki yavaşlama azalır: viraj hızı +%s." % format_percent(_v(values, "corner_speed"))
		"low_wing":
			return "Düşük sürtünmeli kanat ayarı: düzlük maksimum hızı +%s." % format_percent(_v(values, "top_speed"))
		"short_gearing":
			return "Kısa vites oranları: viraj çıkışı ve genel hızlanma +%s ivme." % format_percent(_v(values, "acceleration"))
		"overtake_surge":
			return "Her sollamadan sonra %s sn boyunca +%s hız ve ivme patlaması." % [
				format_seconds(_v(values, "duration")), format_percent(_v(values, "boost"))]
		"deep_slipstream":
			return "Hava koridoru çekim etkisi +%s güçlenir (koridorda hız ve ivme kazancı artar)." % format_percent(_v(values, "slipstream_bonus"))
		"advanced_drs":
			return "Overtake/DRS modu +%s sn daha uzun sürer, DRS hız etkisi +%s artar." % [
				format_seconds(_v(values, "overtake_duration_add")), format_percent(_v(values, "drs_power"))]
		"fast_mguk":
			return "Overtake modu bekleme süresi -%s kısalır, şarj dolum hızı +%s artar." % [
				format_percent(_v(values, "cooldown_reduction")), format_percent(_v(values, "charge_rate"))]
		"carbon_brakes":
			return "Fren gücü +%s: daha geç frenleme; fren bitince 1.2 sn çıkış ivmesi +%s." % [format_percent(_v(values, "late_braking")), format_percent(_v(values, "late_braking") * F1Car.CARD_EXIT_ACCEL_FACTOR)]
		"suspension_balance":
			return "Kırmızı-beyaz bordürlere çıkıldığında hız kaybı -%s azalır." % format_percent(_v(values, "kerb_resistance"))
		"precise_steering":
			return "Direksiyon tepkisi +%s, viraj hızı +%s." % [format_percent(_v(values, "lateral_agility")), format_percent(_v(values, "corner_speed"))]
		"defense_stability":
			return "Yan yana temaslarda hız kaybı -%s azalır." % format_percent(_v(values, "contact_resistance"))
		"clean_air_pace":
			return "Önünde 25 m içinde araç yokken +%s tempo (düzlük ve viraj hızı)." % format_percent(_v(values, "clean_air_speed"))
		"close_follow_aero":
			return "Öndeki araca 20 m içindeyken kirli havada viraj hızı +%s korunur." % format_percent(_v(values, "dirty_air_bonus"))
		"race_rhythm":
			var per_lap: float = _v(values, "rhythm_per_lap")
			return "Her tamamlanan turda +%s tempo kazanılır (en fazla %d kademe, toplam +%s)." % [
				format_percent(per_lap), RHYTHM_MAX_STACKS, format_percent(per_lap * float(RHYTHM_MAX_STACKS))]
		"tire_management":
			return "Lastik aşınması -%s azalır (GP), viraj tutuşu +%s artar. Kısa yarışta aşınma olmadığından aşınma payı tutuşa dönüşür (toplam +%s)." % [
				format_percent(_v(values, "tire_wear_reduction")), format_percent(_v(values, "tire_grip")), format_percent(_v(values, "tire_grip") + _v(values, "tire_wear_reduction") * CardEffectManager.TIRE_WEAR_TO_GRIP)]
	return ""


## 0.055 -> "%5.5", 0.04 -> "%4", 0.0042 -> "%0.42" (Türkçe yüzde işareti önde).
static func format_percent(value: float) -> String:
	return "%" + _format_number(absf(value) * 100.0)


## 3.0 -> "3", 0.35 -> "0.35", 3.6 -> "3.6"
static func format_seconds(value: float) -> String:
	return _format_number(value)


static func _format_number(value: float) -> String:
	if absf(value - roundf(value)) < 0.0005:
		return "%d" % roundi(value)
	if absf(value * 10.0 - roundf(value * 10.0)) < 0.005:
		return "%.1f" % value
	return "%.2f" % value


static func _v(values: Dictionary, key: String) -> float:
	return float(values.get(key, 0.0))


## Kart teklifi tohumu: (yarış tohumu, araç kimliği, tur, kapı, yenileme sırası) → aynı girdi = aynı 3 kart.
static func make_offer_rng(race_seed: int, car_key: String, lap: int, gate: int, reroll: int) -> RandomNumberGenerator:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash([race_seed, car_key, lap, gate, reroll])
	return rng


# ==============================================================================
# İÇ YARDIMCILAR
# ==============================================================================
static func _get_rng() -> RandomNumberGenerator:
	if _rng == null:
		_rng = RandomNumberGenerator.new()
		_rng.randomize()
	return _rng


## Fisher–Yates karıştırma (kendi RNG'mizle).
static func _shuffle_strings(items: Array[String], rng: RandomNumberGenerator) -> void:
	for i: int in range(items.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var temp: String = items[i]
		items[i] = items[j]
		items[j] = temp
