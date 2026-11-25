extends Node
## F1 AutoRace PC — Oyun genelindeki tüm sabitler, enum'lar ve veri şemaları.
## Bu dosya durumsuzdur (stateless); yalnızca okunur veri ve saf yardımcı fonksiyonlar içerir.

# ==============================================================================
# GENEL
# ==============================================================================
const GAME_TITLE: String = "F1 AutoRace PC"
const GAME_VERSION: String = "0.13.0"
const CURRENT_PHASE: int = 13
const TOTAL_PHASES: int = 15

## Pist / tur ölçeği (Anayasa Madde 3)
const MIN_TRACK_COUNT: int = 24
const TARGET_LAP_TIME_MIN_SEC: float = 60.0
const TARGET_LAP_TIME_MAX_SEC: float = 90.0

## Serbest yatay konum (Anayasa Madde 2) — şerit kilidi yok, sürekli değer.
const LATERAL_MIN: float = -1.0
const LATERAL_MAX: float = 1.0

## Başlangıç pilotu (pilot veritabanı Aşama 8'de eklenecek).
## Aşama 7: başlangıçta açık tek Sıradan pilot (DriverDatabase.STARTER_DRIVER_ID ile aynı).
const STARTER_DRIVER_ID: String = "oliver_bearman"
const STARTER_DRIVER_NAME: String = "Oliver Bearman"
## En iyi pilot (Efsanevi, PR 100).
const BEST_DRIVER_ID: String = "max_verstappen"

## Input eylemleri için yedek tanımlar (project.godot okunamazsa GameState bunları ekler).
const INPUT_ACTIONS: Dictionary = {
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"pit_request": [KEY_P],
	"pause_race": [KEY_ESCAPE],
	"dev_console": [KEY_F12],
}

# ==============================================================================
# NADİRLİK (Anayasa Madde 5, 6, 7)
# ==============================================================================
enum Rarity { COMMON, RARE, EPIC, MYTHIC, LEGENDARY }

const RARITY_DATA: Dictionary = {
	Rarity.COMMON: {
		"name": "Sıradan",
		"color": Color(0.62, 0.65, 0.70),
		"power_multiplier": 1.0,
		"drop_weight": 600.0,
	},
	Rarity.RARE: {
		"name": "Nadir",
		"color": Color(0.20, 0.55, 1.00),
		"power_multiplier": 1.25,
		"drop_weight": 250.0,
	},
	Rarity.EPIC: {
		"name": "Epik",
		"color": Color(0.66, 0.30, 0.95),
		"power_multiplier": 1.5,
		"drop_weight": 100.0,
	},
	Rarity.MYTHIC: {
		"name": "Mitik",
		"color": Color(0.95, 0.25, 0.45),
		"power_multiplier": 1.8,
		"drop_weight": 40.0,
	},
	Rarity.LEGENDARY: {
		"name": "Efsanevi",
		"color": Color(1.00, 0.72, 0.10),
		"power_multiplier": 2.2,
		"drop_weight": 10.0,
	},
}

## (Eski sürüm katsayısı; Aşama 8 ile VIP şansı yalnızca nispi çarpan olarak uygulanır, bu sabit kullanılmaz.)
const RARITY_LUCK_SCALING: float = 3.0

# ==============================================================================
# ARAÇ STATLARI
# ==============================================================================
## Arayüzde gösterilen 6 özet stat kategorisi (garaj barları ve ana menü özeti).
const STAT_KEYS: Array[String] = [
	"top_speed",
	"acceleration",
	"cornering",
	"braking",
	"ers_power",
	"durability",
]

## Özet kategoriler + parçaların beslediği 9 gerçek F1 alt stat'ının adları ve renkleri.
const STAT_DATA: Dictionary = {
	"top_speed": {"name": "Maks. Hız", "color": Color(0.88, 0.02, 0.0)},
	"acceleration": {"name": "İvmelenme", "color": Color(1.0, 0.55, 0.10)},
	"cornering": {"name": "Viraj Tutuşu", "color": Color(0.20, 0.80, 0.45)},
	"braking": {"name": "Frenleme", "color": Color(0.95, 0.80, 0.20)},
	"ers_power": {"name": "ERS Verimi", "color": Color(0.30, 0.75, 1.0)},
	"durability": {"name": "Dayanıklılık / Çeviklik", "color": Color(0.70, 0.70, 0.80)},
	"corner_grip": {"name": "Viraj Tutuşu", "color": Color(0.20, 0.80, 0.45)},
	"tire_durability": {"name": "Lastik Dayanımı", "color": Color(0.85, 0.85, 0.90)},
	"lateral_agility": {"name": "Direksiyon Çevikliği", "color": Color(0.55, 0.90, 1.0)},
	"contact_resistance": {"name": "Temas Direnci", "color": Color(0.70, 0.70, 0.80)},
	"ers_recovery": {"name": "ERS Toparlanma", "color": Color(0.45, 0.55, 1.0)},
}

## Parçaların beslediği 9 gerçek F1 alt stat'ı (PartManager bu anahtarlarla çalışır).
const PART_STAT_KEYS: Array[String] = [
	"top_speed",
	"acceleration",
	"corner_grip",
	"braking",
	"lateral_agility",
	"ers_power",
	"ers_recovery",
	"tire_durability",
	"contact_resistance",
]

## Hiç parça takılı olmayan aracın her stattaki taban değeri (eski gösterim; geriye dönük uyumluluk).
const BASE_STAT_VALUE: float = 100.0
## Eski puan sistemi sabitleri (Aşama 1–5). Aşama 6'dan itibaren fizik PartManager çarpanlarını kullanır.
const PART_BASE_POINTS: float = 40.0
const STAT_DISPLAY_MAX: float = 650.0
const TOP_SPEED_KMH_BASE: float = 280.0
const TOP_SPEED_KMH_PER_POINT: float = 0.25

## Garaj stat skorları (0–100): Seviye 1 Sıradan = 30, Seviye 13 Efsanevi = 100.
const STAT_SCORE_MIN: float = 30.0
const STAT_SCORE_MAX: float = 100.0
## Parça Güç Puanı (PR): Seviye 1 Sıradan = 20, Seviye 13 Efsanevi = 180 (6 parça: 120 → 1080).
const PART_BASE_POWER_RATING: float = 20.0

# ==============================================================================
# ARAÇ PARÇALARI (Anayasa Madde 6)
# ==============================================================================
enum PartType { TIRE, FRONT_WING, REAR_WING, ENGINE, CHASSIS, ERS }

## Her parçanın gerçek F1 görevi:
##   "main" -> ana stat (ağırlık 1.0), "secondary" -> ikincil stat (ağırlık 0.5).
##   "stats": etkilenen stat -> ağırlık (arayüzde "Etki" listesi için).
const PART_DATA: Dictionary = {
	PartType.TIRE: {
		"name": "Teker",
		"main": "corner_grip",
		"secondary": "tire_durability",
		"stats": {"corner_grip": 1.0, "tire_durability": 0.5},
		"description": "Lastik hamuru ve karkas: viraj tutuşunu belirler; bordür direncini ve GP lastik ömrünü uzatır.",
	},
	PartType.FRONT_WING: {
		"name": "Ön Kanat",
		"main": "lateral_agility",
		"secondary": "braking",
		"stats": {"lateral_agility": 1.0, "braking": 0.5},
		"description": "Ön aks yere basma kuvveti: sağa/sola direksiyon tepkisini keskinleştirir, viraj girişinde fren dengesini iyileştirir.",
	},
	PartType.REAR_WING: {
		"name": "Arka Kanat",
		"main": "acceleration",
		"secondary": "corner_grip",
		"stats": {"acceleration": 1.0, "corner_grip": 0.5},
		"description": "Arka aks çekişi: viraj çıkışında gazı daha erken açtırır, yüksek hızlı virajlarda dengeyi korur.",
	},
	PartType.ENGINE: {
		"name": "Motor",
		"main": "top_speed",
		"secondary": "acceleration",
		"stats": {"top_speed": 1.0, "acceleration": 0.5},
		"description": "Güç ünitesi: düzlük son hızını doğrudan belirler, genel ivmelenmeye katkı verir.",
	},
	PartType.CHASSIS: {
		"name": "Gövde",
		"main": "braking",
		"secondary": "contact_resistance",
		"stats": {"braking": 1.0, "contact_resistance": 0.5},
		"description": "Karbon monokok ve fren soğutması: fren kararlılığını artırır, yan yana temaslarda hız kaybını azaltır.",
	},
	PartType.ERS: {
		"name": "ERS",
		"main": "ers_power",
		"secondary": "ers_recovery",
		"stats": {"ers_power": 1.0, "ers_recovery": 0.5},
		"description": "MGU-K ve batarya: Overtake/DRS süresini ve hız verimini artırır, bekleme süresini ve hava koridoru verimini iyileştirir.",
	},
}

# ==============================================================================
# PARÇA SEVİYESİ VE BİRLEŞTİRME (MERGE) KURALLARI
# ==============================================================================
const MIN_PART_LEVEL: int = 1
const MAX_PART_LEVEL: int = 13
## Her seviye artışında temel çarpana eklenen oran.
## Seviye 13 Efsanevi = (1 + 12 · 0.2576) · 2.2 ≈ 9.0  (PR 20 → 180, pürüzsüz doğrusal seviye eğrisi).
const PART_LEVEL_GROWTH: float = 0.2576
## Birleştirme için gereken parça adedi.
const MERGE_REQUIRED_COUNT: int = 2
const MERGE_REQUIRES_SAME_TYPE: bool = true
const MERGE_REQUIRES_SAME_LEVEL: bool = true
## Birleştirmede sonuç seviyesi artışı.
const MERGE_LEVEL_GAIN: int = 1
## Sonuç parçanın nadirliği: iki parçanın en yükseği korunur.
const MERGE_KEEPS_HIGHEST_RARITY: bool = true
## Birleştirme para maliyeti: MERGE_BASE_COIN_COST · MERGE_COST_GROWTH^(seviye-1), 10'a yuvarlanır.
## Sv.1→2: 100 Para ... Sv.12→13: 5.500 Para (büyüme = 55^(1/11)).
const MERGE_BASE_COIN_COST: int = 100
const MERGE_COST_GROWTH: float = 1.43952

# ==============================================================================
# VIP (Anayasa Madde 8)
# ==============================================================================
const MAX_VIP_LEVEL: int = 3

## Geliştirici Hile Paneli ana kodu (Ayarlar veya F12 erişim penceresinden girilir).
const DEV_MASTER_CODE: String = "F1DEV"

## 3 kademeli VIP (Aşama 9). Tüm bonuslar gerçekçi F1 sınırları içindedir:
##   • stat_bonus: tüm temel araç statlarına oran (hız tavanı 362 km/s yine geçerlidir).
##   • rarity_luck_bonus: YALNIZCA nispi çarpan (Epik+ oranı × (1 + şans)); pity/garanti YOK.
##   • extra_mission_slots / double_sponsor_missions: Aşama 10 görevleri okur.
##   • pit_speed_bonus: Aşama 12 GP pit stop süresini kısaltır.
const VIP_DATA: Dictionary = {
	0: {
		"name": "Standart Sürücü",
		"short_name": "VIP 0",
		"coin_multiplier": 1.0,
		"rarity_luck_bonus": 0.0,
		"stat_bonus": 0.0,
		"card_rerolls": 0,
		"pit_speed_bonus": 0.0,
		"extra_mission_slots": 0,
		"double_sponsor_missions": false,
		"daily_coins": 0,
		"daily_diamonds": 0,
		"unlock_diamond_cost": 0,
		"color": Color(0.58, 0.62, 0.70),
		"perks": [
			"Standart yarış parası",
			"Temel kutu ve sandık oranları",
			"3 Günlük / 3 Haftalık / 2 Sponsor görev yuvası",
		],
		"description": "VIP ayrıcalığı yok. VIP kademeleri kalıcı güçlendirmeler sağlar.",
	},
	1: {
		"name": "Bronz Paddock",
		"short_name": "VIP 1",
		"coin_multiplier": 1.25,
		"rarity_luck_bonus": 0.10,
		"stat_bonus": 0.005,
		"card_rerolls": 1,
		"pit_speed_bonus": 0.0,
		"extra_mission_slots": 0,
		"double_sponsor_missions": false,
		"daily_coins": 350,
		"daily_diamonds": 5,
		"unlock_diamond_cost": 120,
		"color": Color(0.80, 0.52, 0.28),
		"perks": [
			"+%25 Yarış Parası",
			"Epik / Mitik / Efsanevi şansı ×1.10 (nispi)",
			"Yarış başına 1 Kart Yenileme hakkı",
			"Tüm temel araç statları +%0.5",
			"Günlük bonus: +350 Para, +5 Elmas",
		],
		"description": "Bronz Paddock: daha fazla yarış parası, hafif nispi şans ve günlük bonus.",
	},
	2: {
		"name": "Gümüş Paddock",
		"short_name": "VIP 2",
		"coin_multiplier": 1.50,
		"rarity_luck_bonus": 0.20,
		"stat_bonus": 0.010,
		"card_rerolls": 2,
		"pit_speed_bonus": 0.10,
		"extra_mission_slots": 1,
		"double_sponsor_missions": false,
		"daily_coins": 800,
		"daily_diamonds": 12,
		"unlock_diamond_cost": 300,
		"color": Color(0.80, 0.82, 0.88),
		"perks": [
			"+%50 Yarış Parası",
			"Epik / Mitik / Efsanevi şansı ×1.20 (nispi)",
			"Yarış başına 2 Kart Yenileme hakkı",
			"Tüm temel araç statları +%1.0",
			"GP pit stop -%10 daha hızlı",
			"+1 Günlük ve +1 Haftalık görev yuvası",
			"Günlük bonus: +800 Para, +12 Elmas",
		],
		"description": "Gümüş Paddock: yüksek gelir, ek görev yuvası ve hızlı pit ekibi.",
	},
	3: {
		"name": "Altın Paddock",
		"short_name": "VIP 3",
		"coin_multiplier": 2.00,
		"rarity_luck_bonus": 0.35,
		"stat_bonus": 0.018,
		"card_rerolls": 3,
		"pit_speed_bonus": 0.18,
		"extra_mission_slots": 2,
		"double_sponsor_missions": true,
		"daily_coins": 1600,
		"daily_diamonds": 25,
		"unlock_diamond_cost": 650,
		"color": Color(1.00, 0.78, 0.20),
		"perks": [
			"+%100 Yarış Parası (çift gelir)",
			"Epik / Mitik / Efsanevi şansı ×1.35 (nispi)",
			"Yarış başına 3 Kart Yenileme hakkı",
			"Tüm temel araç statları +%1.8",
			"GP pit stop -%18 daha hızlı (elit pit ekibi)",
			"+2 Günlük ve +2 Haftalık görev yuvası",
			"Çift Sponsor Sözleşmesi (4 eşzamanlı)",
			"Günlük bonus: +1.600 Para, +25 Elmas",
		],
		"description": "Altın Paddock: çift gelir, en yüksek nispi şans, elit pit ekibi ve çift sponsor.",
	},
}

# ==============================================================================
# YARIŞ MODLARI (Anayasa Madde 4)
# ==============================================================================
enum RaceMode { NORMAL, GRAND_PRIX }

const RACE_MODE_CONFIG: Dictionary = {
	RaceMode.NORMAL: {
		"id": "normal",
		"name": "Normal Yarış / Kariyer",
		"description": "5 turluk hızlı yarışlar, 30 aşamalı kariyer ve lig sistemi. Her yarışta rastgele pist.",
		"min_laps": 5,
		"max_laps": 5,
		"car_count": 8,
		"card_interval_laps": 1,
		"card_trigger_sectors": [2],
		"random_track_each_race": true,
		"tire_strategy": false,
		"pit_stops": false,
		"race_flags": false,
		"ai_crashes": false,
		"mid_race_save": false,
		"reward_multiplier": 1.0,
	},
	RaceMode.GRAND_PRIX: {
		"id": "grand_prix",
		"name": "Gerçek GP Mücadelesi",
		"description": "Tam F1 sezonu: uzun yarışlar, lastik stratejisi, pit stop, bayraklar ve güvenlik aracı.",
		"min_laps": 40,
		"max_laps": 60,
		"car_count": 22,
		"card_interval_laps": 5,
		"card_trigger_sectors": [1],
		"random_track_each_race": false,
		"tire_strategy": true,
		"pit_stops": true,
		"race_flags": true,
		"ai_crashes": true,
		"mid_race_save": true,
		"reward_multiplier": 4.0,
	},
}

# ==============================================================================
# LASTİKLER
# ==============================================================================
enum TireCompound { SOFT, MEDIUM, HARD }

const TIRE_DATA: Dictionary = {
	TireCompound.SOFT: {
		"name": "Yumuşak",
		"short": "Y",
		"grip": 1.08,
		"wear_rate": 1.8,
		"optimal_laps": 15,
		"color": Color(0.90, 0.10, 0.12),
	},
	TireCompound.MEDIUM: {
		"name": "Orta",
		"short": "O",
		"grip": 1.0,
		"wear_rate": 1.0,
		"optimal_laps": 25,
		"color": Color(1.00, 0.82, 0.10),
	},
	TireCompound.HARD: {
		"name": "Sert",
		"short": "S",
		"grip": 0.94,
		"wear_rate": 0.6,
		"optimal_laps": 38,
		"color": Color(0.95, 0.95, 0.95),
	},
}

# ==============================================================================
# YARIŞ BAYRAKLARI
# ==============================================================================
enum FlagState { GREEN, YELLOW, VSC, SAFETY_CAR, RED }

const FLAG_DATA: Dictionary = {
	FlagState.GREEN: {
		"name": "Yeşil Bayrak",
		"speed_limit_multiplier": 1.0,
		"overtaking_allowed": true,
		"color": Color(0.15, 0.80, 0.30),
	},
	FlagState.YELLOW: {
		"name": "Sarı Bayrak",
		"speed_limit_multiplier": 0.8,
		"overtaking_allowed": false,
		"color": Color(1.00, 0.85, 0.10),
	},
	FlagState.VSC: {
		"name": "Sanal Güvenlik Aracı (VSC)",
		"speed_limit_multiplier": 0.6,
		"overtaking_allowed": false,
		"color": Color(1.00, 0.65, 0.10),
	},
	FlagState.SAFETY_CAR: {
		"name": "Güvenlik Aracı",
		"speed_limit_multiplier": 0.5,
		"overtaking_allowed": false,
		"color": Color(1.00, 0.50, 0.05),
	},
	FlagState.RED: {
		"name": "Kırmızı Bayrak",
		"speed_limit_multiplier": 0.0,
		"overtaking_allowed": false,
		"color": Color(0.90, 0.05, 0.05),
	},
}

# ==============================================================================
# LİGLER VE KARİYER
# ==============================================================================
const MAX_CAREER_STAGE: int = 30

const LEAGUES: Array[Dictionary] = [
	{"id": "bronze", "name": "Bronz", "trophy_threshold": 0, "color": Color(0.80, 0.50, 0.25), "reward_multiplier": 1.0},
	{"id": "silver", "name": "Gümüş", "trophy_threshold": 300, "color": Color(0.75, 0.78, 0.82), "reward_multiplier": 1.15},
	{"id": "gold", "name": "Altın", "trophy_threshold": 800, "color": Color(1.00, 0.80, 0.20), "reward_multiplier": 1.3},
	{"id": "platinum", "name": "Platin", "trophy_threshold": 1500, "color": Color(0.40, 0.85, 0.80), "reward_multiplier": 1.5},
	{"id": "diamond", "name": "Elmas", "trophy_threshold": 2500, "color": Color(0.35, 0.75, 1.00), "reward_multiplier": 1.75},
	{"id": "master", "name": "Usta", "trophy_threshold": 4000, "color": Color(0.70, 0.35, 0.95), "reward_multiplier": 2.0},
	{"id": "champion", "name": "Şampiyon", "trophy_threshold": 6000, "color": Color(0.88, 0.02, 0.0), "reward_multiplier": 2.5},
]


# ==============================================================================
# YARDIMCI FONKSİYONLAR
# ==============================================================================
func get_rarity_data(rarity: int) -> Dictionary:
	if RARITY_DATA.has(rarity):
		return RARITY_DATA[rarity]
	return RARITY_DATA[Rarity.COMMON]


func get_rarity_name(rarity: int) -> String:
	return String(get_rarity_data(rarity).get("name", "Bilinmiyor"))


func get_rarity_color(rarity: int) -> Color:
	var value: Variant = get_rarity_data(rarity).get("color", Color.WHITE)
	return value if value is Color else Color.WHITE


func get_part_name(part_type: int) -> String:
	if PART_DATA.has(part_type):
		return String((PART_DATA[part_type] as Dictionary).get("name", "Parça"))
	return "Parça"


func get_stat_name(stat_key: String) -> String:
	if STAT_DATA.has(stat_key):
		return String((STAT_DATA[stat_key] as Dictionary).get("name", stat_key))
	return stat_key


## Parçanın seviye ve nadirliğine göre güç çarpanı (pürüzsüz: seviye doğrusal, nadirlik çarpımsal).
## Seviye 1 Sıradan = 1.0  •  Seviye 7 Epik ≈ 3.82  •  Seviye 13 Efsanevi ≈ 9.0
## PartManager bu değeri hem PR'ye (×20) hem de 0..1 ilerleme oranına dönüştürür.
func get_part_stat_multiplier(level: int, rarity: int) -> float:
	var clamped_level: int = clampi(level, MIN_PART_LEVEL, MAX_PART_LEVEL)
	var level_factor: float = 1.0 + float(clamped_level - 1) * PART_LEVEL_GROWTH
	var rarity_factor: float = float(get_rarity_data(rarity).get("power_multiplier", 1.0))
	return level_factor * rarity_factor


## Tüm parça güç çarpanlarının üst sınırı (Seviye 13 Efsanevi).
func get_max_part_stat_multiplier() -> float:
	return get_part_stat_multiplier(MAX_PART_LEVEL, Rarity.LEGENDARY)


## Parçanın tür anahtarı: Aşama 6 şeması "part_type", eski şema "type" (geriye dönük uyumlu).
func get_part_type_of(part: Dictionary) -> int:
	if part.has("part_type"):
		return int(part["part_type"])
	return int(part.get("type", -1))


## İki parça birleştirilebilir mi? (aynı tür + aynı seviye + maks seviyenin altında + farklı parça)
func can_merge(part_a: Dictionary, part_b: Dictionary) -> bool:
	if part_a.is_empty() or part_b.is_empty():
		return false
	if String(part_a.get("uid", "")) == String(part_b.get("uid", "")):
		return false
	var level_a: int = int(part_a.get("level", 0))
	var level_b: int = int(part_b.get("level", 0))
	if level_a >= MAX_PART_LEVEL or level_b >= MAX_PART_LEVEL:
		return false
	if MERGE_REQUIRES_SAME_TYPE and get_part_type_of(part_a) != get_part_type_of(part_b):
		return false
	if MERGE_REQUIRES_SAME_LEVEL and level_a != level_b:
		return false
	return true


func get_merge_result_level(level: int) -> int:
	return mini(level + MERGE_LEVEL_GAIN, MAX_PART_LEVEL)


func get_merge_result_rarity(rarity_a: int, rarity_b: int) -> int:
	if MERGE_KEEPS_HIGHEST_RARITY:
		return maxi(rarity_a, rarity_b)
	return mini(rarity_a, rarity_b)


## Sv.1→2: 100, Sv.2→3: 140, ... Sv.12→13: 5.500 Para (10'a yuvarlanmış).
func get_merge_cost(level: int) -> int:
	var clamped_level: int = clampi(level, MIN_PART_LEVEL, MAX_PART_LEVEL - 1)
	var raw: float = float(MERGE_BASE_COIN_COST) * pow(MERGE_COST_GROWTH, float(clamped_level - 1))
	return maxi(roundi(raw / 10.0) * 10, MERGE_BASE_COIN_COST)


func get_top_speed_kmh(top_speed_rating: float) -> float:
	return TOP_SPEED_KMH_BASE + maxf(top_speed_rating - BASE_STAT_VALUE, 0.0) * TOP_SPEED_KMH_PER_POINT


## VIP şans bonusuna göre ayarlanmış nadirlik ağırlıkları (Rarity -> ağırlık).
## Aşama 8 kuralı: VIP oranları bozmaz. Yalnızca Epik / Mitik / Efsanevi ağırlıkları (1 + şans) ile NİSPİ
## ölçeklenir (VIP 3: ×1.35); toplamı korumak için aradaki küçük fark en düşük nadirlikten (Sıradan) düşülür.
func get_adjusted_drop_weights(luck_bonus: float) -> Dictionary:
	var weights: Dictionary = {}
	var luck: float = maxf(luck_bonus, 0.0)
	var extra: float = 0.0
	for rarity: int in Rarity.values():
		var base_weight: float = float(get_rarity_data(rarity).get("drop_weight", 0.0))
		if rarity >= Rarity.EPIC:
			var scaled: float = base_weight * (1.0 + luck)
			extra += scaled - base_weight
			weights[rarity] = scaled
		else:
			weights[rarity] = base_weight
	weights[Rarity.COMMON] = maxf(float(weights[Rarity.COMMON]) - extra, 0.0)
	return weights


## Nadirlik olasılıkları (0..1) — arayüzde gösterim için.
func get_drop_chances(luck_bonus: float) -> Dictionary:
	var weights: Dictionary = get_adjusted_drop_weights(luck_bonus)
	var total: float = 0.0
	for rarity: int in weights.keys():
		total += float(weights[rarity])
	var chances: Dictionary = {}
	for rarity: int in weights.keys():
		chances[rarity] = float(weights[rarity]) / total if total > 0.0 else 0.0
	return chances


## Ağırlıklı rastgele nadirlik seçimi.
func roll_rarity(luck_bonus: float, rng: RandomNumberGenerator = null) -> int:
	var generator: RandomNumberGenerator = rng
	if generator == null:
		generator = RandomNumberGenerator.new()
		generator.randomize()
	var weights: Dictionary = get_adjusted_drop_weights(luck_bonus)
	var total: float = 0.0
	for rarity: int in weights.keys():
		total += float(weights[rarity])
	var roll: float = generator.randf() * total
	var cumulative: float = 0.0
	for rarity: int in Rarity.values():
		cumulative += float(weights[rarity])
		if roll <= cumulative:
			return rarity
	return Rarity.COMMON


func get_league_index(trophies: int) -> int:
	var index: int = 0
	for i: int in range(LEAGUES.size()):
		if trophies >= int(LEAGUES[i].get("trophy_threshold", 0)):
			index = i
	return index


func get_race_mode_config(mode: int) -> Dictionary:
	if RACE_MODE_CONFIG.has(mode):
		return (RACE_MODE_CONFIG[mode] as Dictionary).duplicate(true)
	return (RACE_MODE_CONFIG[RaceMode.NORMAL] as Dictionary).duplicate(true)
