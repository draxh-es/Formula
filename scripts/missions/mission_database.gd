class_name MissionDatabase
extends RefCounted
## F1 AutoRace PC — Görev şablonları: Günlük, Haftalık ve Sponsor Sözleşmeleri (Aşama 10).
##
## Hedefler 60–90 sn'lik gerçekçi F1 turlarına ve 5 turluk yarış temposuna göre ayarlanmıştır;
## hiçbir görev tek bir piste kilitlenmez (tüm yarışlar rastgele pistte sayılır).
##
## METRİKLER (RaceManager / GameState otomatik kaydeder):
##   races_completed, races_won, podium_finishes, overtakes, single_race_overtakes (tek yarıştaki en yüksek),
##   laps_completed, gp_laps_completed, cards_selected, fastest_laps, parts_merged, crates_opened
##
## Görev örneği (saf Dictionary — Aşama 15'te doğrudan JSON'a yazılır):
##   {uid, id, category, title, description, metric, target, progress, completed, claimed,
##    is_absolute, sponsor_name, sponsor_color: "#rrggbb", tier, rewards: {coins, diamonds, crates: [..]}}

const CATEGORY_DAILY: String = "daily"
const CATEGORY_WEEKLY: String = "weekly"
const CATEGORY_SPONSOR: String = "sponsor"

const DAILY_TEMPLATES: Array[Dictionary] = [
	{"id": "d_races_2", "title": "2 Yarış Tamamla", "description": "Herhangi bir modda 2 yarışı bitir.", "metric": "races_completed", "target": 2, "rewards": {"coins": 300, "diamonds": 5, "crates": []}},
	{"id": "d_races_3", "title": "3 Yarış Tamamla", "description": "Bugün 3 yarışı damalı bayrağa kadar götür.", "metric": "races_completed", "target": 3, "rewards": {"coins": 500, "diamonds": 9, "crates": ["part_standard"]}},
	{"id": "d_podium_1", "title": "1 Yarışta Podyuma Çık", "description": "Bir yarışı ilk 3 içinde bitir.", "metric": "podium_finishes", "target": 1, "rewards": {"coins": 450, "diamonds": 8, "crates": []}},
	{"id": "d_win_1", "title": "1 Yarış Kazan", "description": "Bir yarışı 1. sırada bitir.", "metric": "races_won", "target": 1, "rewards": {"coins": 650, "diamonds": 12, "crates": ["part_standard"]}},
	{"id": "d_overtakes_8", "title": "8 Başarılı Sollama Yap", "description": "Yarışlarda toplam 8 rakibi geç.", "metric": "overtakes", "target": 8, "rewards": {"coins": 400, "diamonds": 6, "crates": []}},
	{"id": "d_laps_10", "title": "10 Tur Tamamla", "description": "Toplam 10 yarış turu tamamla.", "metric": "laps_completed", "target": 10, "rewards": {"coins": 300, "diamonds": 5, "crates": []}},
	{"id": "d_cards_6", "title": "6 Yetenek Kartı Seç", "description": "Tur içi kart kapılarından 6 kart seç.", "metric": "cards_selected", "target": 6, "rewards": {"coins": 350, "diamonds": 6, "crates": []}},
	{"id": "d_fastest_1", "title": "1 Kez En Hızlı Turu At", "description": "Bir yarışta en hızlı turun sahibi ol.", "metric": "fastest_laps", "target": 1, "rewards": {"coins": 500, "diamonds": 10, "crates": []}},
	{"id": "d_merge_1", "title": "Garajda 1 Parça Birleştir", "description": "Aynı tür ve seviyedeki iki parçayı birleştir.", "metric": "parts_merged", "target": 1, "rewards": {"coins": 250, "diamonds": 4, "crates": []}},
	{"id": "d_crates_2", "title": "2 Kutu veya Sandık Aç", "description": "Mağazadan veya ücretsiz kutularından 2 tane aç.", "metric": "crates_opened", "target": 2, "rewards": {"coins": 300, "diamonds": 5, "crates": []}},
	{"id": "d_single_ot_4", "title": "Tek Yarışta 4 Sollama", "description": "Tek bir yarışta en az 4 sollama yap.", "metric": "single_race_overtakes", "target": 4, "is_absolute": true, "rewards": {"coins": 450, "diamonds": 8, "crates": ["part_standard"]}},
]

const WEEKLY_TEMPLATES: Array[Dictionary] = [
	{"id": "w_races_12", "title": "12 Yarış Tamamla", "description": "Bu hafta 12 yarışı bitir.", "metric": "races_completed", "target": 12, "rewards": {"coins": 1500, "diamonds": 25, "crates": ["part_standard"]}},
	{"id": "w_wins_5", "title": "5 Yarış Kazan", "description": "Bu hafta 5 galibiyet al.", "metric": "races_won", "target": 5, "rewards": {"coins": 2800, "diamonds": 45, "crates": ["driver_standard"]}},
	{"id": "w_podium_8", "title": "8 Kez Podyuma Çık", "description": "Bu hafta 8 kez ilk 3'te bitir.", "metric": "podium_finishes", "target": 8, "rewards": {"coins": 2200, "diamonds": 35, "crates": ["part_premium"]}},
	{"id": "w_overtakes_45", "title": "45 Başarılı Sollama Yap", "description": "Bu hafta toplam 45 rakibi geç.", "metric": "overtakes", "target": 45, "rewards": {"coins": 1800, "diamonds": 30, "crates": ["part_standard"]}},
	{"id": "w_laps_60", "title": "60 Tur Tamamla", "description": "Bu hafta toplam 60 tur tamamla.", "metric": "laps_completed", "target": 60, "rewards": {"coins": 1600, "diamonds": 25, "crates": ["part_standard"]}},
	{"id": "w_cards_30", "title": "30 Yetenek Kartı Seç", "description": "Bu hafta 30 yetenek kartı seç.", "metric": "cards_selected", "target": 30, "rewards": {"coins": 1400, "diamonds": 22, "crates": ["part_standard"]}},
	{"id": "w_fastest_5", "title": "5 Kez En Hızlı Turu At", "description": "Bu hafta 5 yarışta en hızlı turu at.", "metric": "fastest_laps", "target": 5, "rewards": {"coins": 2000, "diamonds": 30, "crates": ["driver_standard"]}},
	{"id": "w_merge_6", "title": "Garajda 6 Parça Birleştir", "description": "Bu hafta 6 birleştirme yap.", "metric": "parts_merged", "target": 6, "rewards": {"coins": 1200, "diamonds": 20, "crates": ["part_premium"]}},
	{"id": "w_crates_8", "title": "8 Kutu veya Sandık Aç", "description": "Bu hafta 8 kutu/sandık aç.", "metric": "crates_opened", "target": 8, "rewards": {"coins": 1300, "diamonds": 20, "crates": ["part_standard"]}},
	{"id": "w_gp_laps_15", "title": "GP Modunda 15 Tur Tamamla", "description": "Gerçek GP Mücadelesinde toplam 15 tur sür.", "metric": "gp_laps_completed", "target": 15, "rewards": {"coins": 2500, "diamonds": 40, "crates": ["part_premium"]}},
	{"id": "w_single_ot_8", "title": "Tek Yarışta 8 Sollama", "description": "Tek bir yarışta en az 8 sollama yap.", "metric": "single_race_overtakes", "target": 8, "is_absolute": true, "rewards": {"coins": 2000, "diamonds": 32, "crates": ["driver_standard"]}},
]

const SPONSOR_TEMPLATES: Array[Dictionary] = [
	{"id": "s_pirelli", "sponsor_name": "Pirelli", "sponsor_color": "#ffd600", "tier": "Standart", "title": "Pirelli Dayanıklılık", "description": "Lastikleri zorla: toplam 25 tur tamamla.", "metric": "laps_completed", "target": 25, "rewards": {"coins": 1100, "diamonds": 18, "crates": ["part_premium"]}},
	{"id": "s_rolex", "sponsor_name": "Rolex", "sponsor_color": "#00703c", "tier": "Prestij", "title": "Rolex Şampiyonluk", "description": "Zamanın ustası ol: 3 yarış kazan.", "metric": "races_won", "target": 3, "rewards": {"coins": 3200, "diamonds": 50, "crates": ["driver_premium"]}},
	{"id": "s_dhl", "sponsor_name": "DHL", "sponsor_color": "#ffcc00", "tier": "Önemli", "title": "DHL Hız Ödülü", "description": "En hızlı turu 3 kez at.", "metric": "fastest_laps", "target": 3, "rewards": {"coins": 2000, "diamonds": 30, "crates": ["driver_standard"]}},
	{"id": "s_aramco", "sponsor_name": "Aramco", "sponsor_color": "#00a3a0", "tier": "Prestij", "title": "Aramco GP Dayanıklılığı", "description": "Gerçek GP modunda 20 tur tamamla.", "metric": "gp_laps_completed", "target": 20, "rewards": {"coins": 3000, "diamonds": 45, "crates": ["part_premium"]}},
	{"id": "s_aws", "sponsor_name": "AWS", "sponsor_color": "#ff9900", "tier": "Önemli", "title": "AWS Geçiş Analizi", "description": "Veriye göre atak: 20 başarılı sollama yap.", "metric": "overtakes", "target": 20, "rewards": {"coins": 1800, "diamonds": 28, "crates": ["part_premium"]}},
	{"id": "s_shell", "sponsor_name": "Shell", "sponsor_color": "#dd1d21", "tier": "Standart", "title": "Shell Teknik Gelişim", "description": "Garajda 4 parça birleştir.", "metric": "parts_merged", "target": 4, "rewards": {"coins": 1200, "diamonds": 20, "crates": ["part_premium"]}},
	{"id": "s_shell_vpower", "sponsor_name": "Shell", "sponsor_color": "#fbce07", "tier": "Prestij", "title": "Shell V-Power Sollama Şovu", "description": "Tek bir yarışta en az 6 sollama yap.", "metric": "single_race_overtakes", "target": 6, "is_absolute": true, "rewards": {"coins": 2600, "diamonds": 40, "crates": ["driver_premium"]}},
	{"id": "s_petronas", "sponsor_name": "Petronas", "sponsor_color": "#00a19c", "tier": "Standart", "title": "Petronas Takım Ruhu", "description": "6 yarışı tamamla.", "metric": "races_completed", "target": 6, "rewards": {"coins": 1000, "diamonds": 15, "crates": ["driver_standard"]}},
	{"id": "s_tag", "sponsor_name": "TAG Heuer", "sponsor_color": "#e4002b", "tier": "Standart", "title": "TAG Heuer Zaman Ustası", "description": "2 kez en hızlı turu at.", "metric": "fastest_laps", "target": 2, "rewards": {"coins": 1100, "diamonds": 18, "crates": ["part_premium"]}},
	{"id": "s_brembo", "sponsor_name": "Brembo", "sponsor_color": "#a6192e", "tier": "Önemli", "title": "Brembo Podyum Serisi", "description": "4 kez podyuma çık.", "metric": "podium_finishes", "target": 4, "rewards": {"coins": 2200, "diamonds": 32, "crates": ["driver_standard"]}},
	{"id": "s_oracle", "sponsor_name": "Oracle", "sponsor_color": "#c74634", "tier": "Standart", "title": "Oracle Strateji Analizi", "description": "15 yetenek kartı seç.", "metric": "cards_selected", "target": 15, "rewards": {"coins": 900, "diamonds": 15, "crates": ["part_premium"]}},
	{"id": "s_santander", "sponsor_name": "Santander", "sponsor_color": "#ec0000", "tier": "Önemli", "title": "Santander Kazanan Ruh", "description": "2 yarış kazan.", "metric": "races_won", "target": 2, "rewards": {"coins": 2400, "diamonds": 35, "crates": ["driver_premium"]}},
	{"id": "s_heineken", "sponsor_name": "Heineken 0.0", "sponsor_color": "#0065b3", "tier": "Standart", "title": "Heineken 0.0 Sorumlu Sürüş", "description": "Temiz yarış temposu: 8 yarışı tamamla.", "metric": "races_completed", "target": 8, "rewards": {"coins": 1300, "diamonds": 20, "crates": ["driver_standard"]}},
	{"id": "s_dhl_logistics", "sponsor_name": "DHL", "sponsor_color": "#d40511", "tier": "Standart", "title": "DHL Lojistik Teslimatı", "description": "5 kutu veya sandık aç.", "metric": "crates_opened", "target": 5, "rewards": {"coins": 900, "diamonds": 15, "crates": ["part_premium"]}},
]

const MILESTONES: Dictionary = {
	"daily": {"required": 3, "title": "Günlük Bonus Sandığı", "rewards": {"coins": 500, "diamonds": 10, "crates": ["part_standard"]}},
	"weekly": {"required": 4, "title": "Haftalık Bonus Sandığı", "rewards": {"coins": 2000, "diamonds": 35, "crates": ["part_premium", "driver_standard"]}},
}

const CATEGORY_COLORS: Dictionary = {
	"daily": Color(0.25, 0.6, 1.0),
	"weekly": Color(0.7, 0.4, 1.0),
	"sponsor": Color(1.0, 0.78, 0.2),
}

static var _uid_counter: int = 0


static func get_daily_templates() -> Array[Dictionary]:
	return _copy(DAILY_TEMPLATES)


static func get_weekly_templates() -> Array[Dictionary]:
	return _copy(WEEKLY_TEMPLATES)


static func get_sponsor_templates() -> Array[Dictionary]:
	return _copy(SPONSOR_TEMPLATES)


static func get_templates_for(category: String) -> Array[Dictionary]:
	match category:
		CATEGORY_DAILY:
			return get_daily_templates()
		CATEGORY_WEEKLY:
			return get_weekly_templates()
	return get_sponsor_templates()


static func get_milestone_config(category: String) -> Dictionary:
	return (MILESTONES.get(category, {}) as Dictionary).duplicate(true)


## Şablondan oynanabilir görev örneği (saf Dictionary / Array; JSON uyumlu).
static func create_mission_instance(template: Dictionary, category: String) -> Dictionary:
	_uid_counter += 1
	var rewards: Dictionary = template.get("rewards", {})
	var crates: Array = []
	for crate_id: Variant in rewards.get("crates", []):
		crates.append(String(crate_id))
	return {
		"uid": "m_%s_%d_%d" % [String(template.get("id", "x")), Time.get_ticks_usec() % 1000000, _uid_counter],
		"id": String(template.get("id", "")),
		"category": category,
		"title": String(template.get("title", "")),
		"description": String(template.get("description", "")),
		"metric": String(template.get("metric", "")),
		"target": maxi(int(template.get("target", 1)), 1),
		"progress": 0,
		"completed": false,
		"claimed": false,
		"is_absolute": bool(template.get("is_absolute", false)),
		"sponsor_name": String(template.get("sponsor_name", "")),
		"sponsor_color": String(template.get("sponsor_color", "")),
		"tier": String(template.get("tier", "")),
		"rewards": {"coins": int(rewards.get("coins", 0)), "diamonds": int(rewards.get("diamonds", 0)), "crates": crates},
	}


## Görev rengi: sponsor markası veya kategori rengi.
static func get_mission_color(mission: Dictionary) -> Color:
	var hex: String = String(mission.get("sponsor_color", ""))
	if not hex.is_empty() and Color.html_is_valid(hex):
		return Color.html(hex)
	return CATEGORY_COLORS.get(String(mission.get("category", "daily")), Color.WHITE)


## Ödül metni: "+500 Para • +10 Elmas • 1x Standart Parça Kutusu"
static func format_rewards(rewards: Dictionary) -> String:
	var parts: PackedStringArray = PackedStringArray()
	if int(rewards.get("coins", 0)) > 0:
		parts.append("+%s Para" % UiKit.format_number(int(rewards["coins"])))
	if int(rewards.get("diamonds", 0)) > 0:
		parts.append("+%d Elmas" % int(rewards["diamonds"]))
	for crate_id: Variant in rewards.get("crates", []):
		parts.append("1x %s" % String(CrateManager.get_crate_by_id(String(crate_id)).get("name", crate_id)))
	return "  •  ".join(parts)


static func _copy(source: Array[Dictionary]) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for template: Dictionary in source:
		result.append(template.duplicate(true))
	return result
