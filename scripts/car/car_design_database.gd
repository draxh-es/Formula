class_name CarDesignDatabase
extends RefCounted
## F1 AutoRace PC — Araç ve parça tasarım seçenekleri (görsel paket 3).
## Tasarım sözlüğü: {"front_wing", "nose", "sidepod", "rear_wing", "engine_cover", "wheel_cover", "halo", "pattern"} (int)
## Renkler ayrı: primary / secondary / accent / helmet. Tüm tasarımlar gerçek F1 çizgisinde, saf görseldir
## (performansa etkisi yok).

const PART_KEYS: Array[String] = ["front_wing", "nose", "sidepod", "rear_wing", "engine_cover", "wheel_cover", "halo", "pattern"]

const OPTIONS: Dictionary = {
	"front_wing": [
		{"name": "Klasik 2 Flap", "desc": "Öne ok şeklinde ana plaka, kademeli 2 üst flap."},
		{"name": "Kaşık Kanat", "desc": "Ortası alçak, uçları yukarı kıvrık akışkan kanat."},
		{"name": "Çok Elemanlı 4 Flap", "desc": "Dört kademeli flap; yüksek ön yere basma."},
		{"name": "Yüksek Uç Plakalı", "desc": "Uzun uç plakaları, dik flap açısı, çift diveplane."},
		{"name": "Monza Düşük Sürtünme", "desc": "Tek ince flap, küçük uç plakaları."},
	],
	"nose": [
		{"name": "Uzun İnce Burun", "desc": "Modern, öne incelen ve aşağı eğimli koni."},
		{"name": "Kısa Küt Burun", "desc": "Kanadın gerisinde biten kısa burun, uzun pylon'lar."},
		{"name": "Geniş Ördek Gagası", "desc": "Alçak ve geniş, yassı burun ucu."},
		{"name": "Yüksek Burun", "desc": "Yerden yüksek burun, uzun dikmelerle kanada bağlı."},
	],
	"sidepod": [
		{"name": "Undercut Sidepod", "desc": "Altı içe çekik, arkaya daralan klasik form."},
		{"name": "Sıfır-Pod", "desc": "Neredeyse yok denecek kadar ince sidepod'lar."},
		{"name": "Downwash Rampa", "desc": "Arkaya doğru dik inen rampa üst yüzey."},
		{"name": "Küvet (Bathtub)", "desc": "Dış kenarı yükseltilmiş, üstü oyuk sidepod."},
	],
	"rear_wing": [
		{"name": "Kaşık Arka Kanat", "desc": "Dengeli, çift kuğu boynu dikmeli."},
		{"name": "Yüksek Basma Kuvveti", "desc": "Derin ana plaka, büyük uç plakaları, çift beam wing."},
		{"name": "Monza Düşük Basma", "desc": "İnce ve yatık ana plaka, küçük DRS kanatçığı."},
		{"name": "Tek Dikmeli", "desc": "Merkezde tek kalın kuğu boynu, yuvarlatılmış uç plakaları."},
	],
	"engine_cover": [
		{"name": "Köpekbalığı Yüzgeci", "desc": "Motor kapağı üzerinde ince dikey yüzgeç."},
		{"name": "Yüzgeçsiz Temiz", "desc": "Yüzgeçsiz, sade ve alçak motor kapağı."},
		{"name": "Uzun Yüzgeç + T-Kanat", "desc": "Arka kanada uzanan yüzgeç ve küçük T-kanat."},
	],
	"wheel_cover": [
		{"name": "Düz Aero Kapak", "desc": "Kapalı jant kapağı, ince dönüş çizgisi."},
		{"name": "5 Kollu Jant", "desc": "Açık beş kollu yarış jantı."},
		{"name": "Çift Katmanlı Kapak", "desc": "Kabartmalı iç disk ve bijon detayları."},
		{"name": "10 İnce Kollu", "desc": "Hafif görünümlü on ince kollu jant."},
	],
	"halo": [
		{"name": "Karbon Halo", "desc": "Mat koyu karbon."},
		{"name": "Takım Renkli Halo", "desc": "Ana boya renginde."},
		{"name": "Titanyum Halo", "desc": "Parlak metalik titanyum."},
	],
	"pattern": [
		{"name": "Düz Renk", "desc": "Tek renk parlak boya."},
		{"name": "Orta Yarış Şeridi", "desc": "Burundan arkaya tek geniş şerit."},
		{"name": "Çift İnce Şerit", "desc": "Klasik ikiz yarış şeritleri."},
		{"name": "Ön / Arka İki Ton", "desc": "Ön yarı vurgu renginde."},
		{"name": "Alt / Üst İki Ton", "desc": "Alt gövde vurgu renginde."},
		{"name": "Çapraz Hız Çizgisi", "desc": "Yanlarda arkaya yükselen çizgi."},
		{"name": "Ok Şeritleri", "desc": "Arkaya bakan ok (chevron) bantları."},
		{"name": "Renk Geçişi", "desc": "Önden arkaya yumuşak renk geçişi."},
		{"name": "Klasik Kokpit Bandı", "desc": "Kokpit çevresinde geniş bant + burun ucu."},
		{"name": "Şimşek Çizgisi", "desc": "Yanlarda dalgalı ince çizgi."},
		{"name": "Dijital Kamuflaj", "desc": "Piksel bloklu kamuflaj."},
		{"name": "Yan Hız Bandı", "desc": "Sidepod boyunca kalın yatay bant."},
		{"name": "Kareli Bayrak Kuyruk", "desc": "Arka bölümde damalı bayrak deseni."},
		{"name": "Dikey Bantlar", "desc": "Gövde boyunca aralıklı dikey bantlar."},
		{"name": "Kenar Vurgusu", "desc": "Gövdenin dış kenarlarında ince vurgu."},
	],
}

## 12 hazır komple tasarım (isim, renkler, parçalar, desen).
const PRESETS: Array[Dictionary] = [
	{"name": "Kızıl Şimşek", "primary": Color(0.85, 0.04, 0.03), "secondary": Color(0.96, 0.96, 0.97), "accent": Color(1.0, 0.82, 0.10), "helmet": Color(1.0, 0.85, 0.1),
		"design": {"front_wing": 0, "nose": 0, "sidepod": 0, "rear_wing": 0, "engine_cover": 0, "wheel_cover": 0, "halo": 0, "pattern": 9}},
	{"name": "Gece Kartalı", "primary": Color(0.04, 0.05, 0.08), "secondary": Color(0.85, 0.66, 0.24), "accent": Color(0.85, 0.66, 0.24), "helmet": Color(0.85, 0.66, 0.24),
		"design": {"front_wing": 2, "nose": 0, "sidepod": 2, "rear_wing": 1, "engine_cover": 2, "wheel_cover": 1, "halo": 2, "pattern": 14}},
	{"name": "Buzul Mavisi", "primary": Color(0.55, 0.78, 0.95), "secondary": Color(0.05, 0.10, 0.25), "accent": Color(0.96, 0.97, 1.0), "helmet": Color(0.95, 0.95, 1.0),
		"design": {"front_wing": 1, "nose": 2, "sidepod": 1, "rear_wing": 2, "engine_cover": 1, "wheel_cover": 0, "halo": 1, "pattern": 7}},
	{"name": "Klasik 70'ler", "primary": Color(0.96, 0.95, 0.90), "secondary": Color(0.80, 0.10, 0.08), "accent": Color(0.80, 0.10, 0.08), "helmet": Color(0.95, 0.75, 0.10),
		"design": {"front_wing": 3, "nose": 3, "sidepod": 3, "rear_wing": 1, "engine_cover": 1, "wheel_cover": 1, "halo": 0, "pattern": 2}},
	{"name": "Zehirli Yeşil", "primary": Color(0.06, 0.07, 0.07), "secondary": Color(0.55, 1.0, 0.15), "accent": Color(0.55, 1.0, 0.15), "helmet": Color(0.55, 1.0, 0.15),
		"design": {"front_wing": 2, "nose": 0, "sidepod": 2, "rear_wing": 3, "engine_cover": 2, "wheel_cover": 3, "halo": 0, "pattern": 6}},
	{"name": "Gün Batımı", "primary": Color(0.98, 0.45, 0.05), "secondary": Color(0.25, 0.05, 0.35), "accent": Color(0.95, 0.12, 0.35), "helmet": Color(1.0, 0.85, 0.2),
		"design": {"front_wing": 1, "nose": 0, "sidepod": 0, "rear_wing": 0, "engine_cover": 0, "wheel_cover": 2, "halo": 1, "pattern": 7}},
	{"name": "Gümüş Ok", "primary": Color(0.72, 0.74, 0.78), "secondary": Color(0.05, 0.75, 0.70), "accent": Color(0.05, 0.06, 0.08), "helmet": Color(0.05, 0.75, 0.70),
		"design": {"front_wing": 0, "nose": 0, "sidepod": 1, "rear_wing": 0, "engine_cover": 0, "wheel_cover": 0, "halo": 2, "pattern": 4}},
	{"name": "Kraliyet Moru", "primary": Color(0.30, 0.08, 0.55), "secondary": Color(0.95, 0.80, 0.25), "accent": Color(0.95, 0.80, 0.25), "helmet": Color(0.95, 0.80, 0.25),
		"design": {"front_wing": 3, "nose": 2, "sidepod": 3, "rear_wing": 3, "engine_cover": 2, "wheel_cover": 2, "halo": 1, "pattern": 8}},
	{"name": "Çöl Fırtınası", "primary": Color(0.80, 0.66, 0.42), "secondary": Color(0.25, 0.22, 0.16), "accent": Color(0.45, 0.38, 0.25), "helmet": Color(0.25, 0.22, 0.16),
		"design": {"front_wing": 4, "nose": 1, "sidepod": 0, "rear_wing": 2, "engine_cover": 1, "wheel_cover": 3, "halo": 0, "pattern": 10}},
	{"name": "Okyanus Dalgası", "primary": Color(0.02, 0.28, 0.55), "secondary": Color(0.10, 0.85, 0.90), "accent": Color(0.10, 0.85, 0.90), "helmet": Color(0.96, 0.96, 0.97),
		"design": {"front_wing": 1, "nose": 0, "sidepod": 2, "rear_wing": 0, "engine_cover": 0, "wheel_cover": 1, "halo": 0, "pattern": 5}},
	{"name": "Damalı Bayrak", "primary": Color(0.96, 0.96, 0.97), "secondary": Color(0.05, 0.05, 0.06), "accent": Color(0.05, 0.05, 0.06), "helmet": Color(0.85, 0.04, 0.03),
		"design": {"front_wing": 0, "nose": 3, "sidepod": 0, "rear_wing": 1, "engine_cover": 2, "wheel_cover": 0, "halo": 0, "pattern": 12}},
	{"name": "Türk Yıldızı", "primary": Color(0.86, 0.04, 0.06), "secondary": Color(0.97, 0.97, 0.98), "accent": Color(0.97, 0.97, 0.98), "helmet": Color(0.97, 0.97, 0.98),
		"design": {"front_wing": 2, "nose": 0, "sidepod": 0, "rear_wing": 0, "engine_cover": 0, "wheel_cover": 2, "halo": 1, "pattern": 11}},
]


static func default_design() -> Dictionary:
	var design: Dictionary = {}
	for key: String in PART_KEYS:
		design[key] = 0
	return design


static func option_count(part_key: String) -> int:
	return (OPTIONS.get(part_key, []) as Array).size()


static func option_name(part_key: String, index: int) -> String:
	var list: Array = OPTIONS.get(part_key, [])
	return String((list[index] as Dictionary)["name"]) if index >= 0 and index < list.size() else ""


static func option_desc(part_key: String, index: int) -> String:
	var list: Array = OPTIONS.get(part_key, [])
	return String((list[index] as Dictionary)["desc"]) if index >= 0 and index < list.size() else ""


## Eksik / geçersiz alanlar varsayılana (0) döner.
static func sanitize(value: Variant) -> Dictionary:
	var design: Dictionary = default_design()
	if value is Dictionary:
		for key: String in PART_KEYS:
			var raw: Variant = (value as Dictionary).get(key, 0)
			if raw is int or raw is float:
				design[key] = clampi(int(raw), 0, option_count(key) - 1)
	return design


# ==============================================================================
# OYUNCU ARAÇ TASARIMI (kalıcı) — {"design": {...}, "primary"/"secondary"/"accent"/"helmet": "#rrggbb", "preset": int}
# Renkler kayıtta HTML onaltılık metin olarak tutulur (JSON uyumlu). preset: son seçilen hazır tasarım (-1 = özel).
# ==============================================================================
const DEFAULT_COLORS: Dictionary = {
	"primary": Color(0.88, 0.02, 0.0), "secondary": Color(0.96, 0.96, 0.97), "accent": Color(1.0, 0.82, 0.10), "helmet": Color(1.0, 0.84, 0.0)}
const COLOR_KEYS: Array[String] = ["primary", "secondary", "accent", "helmet"]


static func default_car_design() -> Dictionary:
	var result: Dictionary = {"design": default_design(), "preset": -1}
	for key: String in COLOR_KEYS:
		result[key] = (DEFAULT_COLORS[key] as Color).to_html(false)
	return result


static func sanitize_car_design(value: Variant) -> Dictionary:
	var result: Dictionary = default_car_design()
	if not (value is Dictionary):
		return result
	var source: Dictionary = value
	result["design"] = sanitize(source.get("design", {}))
	for key: String in COLOR_KEYS:
		var raw: Variant = source.get(key, "")
		if raw is String and Color.html_is_valid(raw as String):
			result[key] = Color.html(raw as String).to_html(false)
	var preset: Variant = source.get("preset", -1)
	result["preset"] = clampi(int(preset), -1, PRESETS.size() - 1) if (preset is int or preset is float) else -1
	return result


static func get_color(car_design: Dictionary, key: String) -> Color:
	var raw: String = String(car_design.get(key, ""))
	return Color.html(raw) if Color.html_is_valid(raw) else (DEFAULT_COLORS.get(key, Color.WHITE) as Color)


## Hazır tasarımı oyuncu tasarımı sözlüğüne çevirir.
static func preset_car_design(index: int) -> Dictionary:
	var preset: Dictionary = PRESETS[clampi(index, 0, PRESETS.size() - 1)]
	var result: Dictionary = {"design": sanitize(preset["design"]), "preset": clampi(index, 0, PRESETS.size() - 1)}
	for key: String in COLOR_KEYS:
		result[key] = (preset[key] as Color).to_html(false)
	return result


## Rastgele tasarım (Tasarım Stüdyosu "Rastgele" düğmesi). Renkler uyumlu: ana renk + zıt ikincil.
static func random_car_design(rng: RandomNumberGenerator) -> Dictionary:
	var design: Dictionary = {}
	for key: String in PART_KEYS:
		design[key] = rng.randi_range(0, option_count(key) - 1)
	var hue: float = rng.randf()
	var primary: Color = Color.from_hsv(hue, rng.randf_range(0.6, 0.95), rng.randf_range(0.55, 0.95))
	var secondary: Color = Color.from_hsv(fmod(hue + 0.5, 1.0), rng.randf_range(0.0, 0.5), rng.randf_range(0.85, 1.0))
	var accent: Color = Color.from_hsv(fmod(hue + rng.randf_range(0.08, 0.2), 1.0), 0.9, 1.0)
	return {"design": design, "preset": -1, "primary": primary.to_html(false), "secondary": secondary.to_html(false),
		"accent": accent.to_html(false), "helmet": accent.to_html(false)}


## AI takımları için sabit (takım adına göre) tasarım: grid görsel olarak çeşitlenir, her yarış aynı kalır.
static func ai_design_for(team_name: String) -> Dictionary:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash("design_" + team_name)
	var design: Dictionary = {}
	for key: String in PART_KEYS:
		design[key] = rng.randi_range(0, option_count(key) - 1)
	# AI'da gösterişli desenler seyrek: çoğu takım sade / şerit desenli.
	var calm_patterns: Array[int] = [0, 0, 1, 2, 4, 5, 8, 11, 14]
	design["pattern"] = calm_patterns[rng.randi_range(0, calm_patterns.size() - 1)]
	return design
