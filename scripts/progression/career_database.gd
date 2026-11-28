class_name CareerDatabase
extends RefCounted
## F1 AutoRace PC — 30 Aşamalı Kariyer Yolu (Aşama 11).
##
## 6 bölüm × 5 aşama. Tüm kariyer yarışları 5 tur / 8 araç ve rastgele pistte (25 pist) koşulur.
## AI temposu gerçekçi F1 aralığında kademeli artar (rubber-banding yok):
##   Aşama 1: 0.955–0.980  •  Aşama 15: 0.988–1.012  •  Aşama 30: 1.008–1.032
## Boss aşamalarında (5, 10, 15, 20, 25, 30) boss pilot ai_pace_max + 0.005 ile Pole'den (P1) başlar
## ve geçiş hedefi 1. sıradır.

const TOTAL_STAGES: int = 30
const RECOMMENDED_PR_START: float = 175.0
const RECOMMENDED_PR_END: float = 850.0
const STAGES_PER_CHAPTER: int = 5

const CHAPTERS: Array[Dictionary] = [
	{"name": "Çaylak Serisi", "boss": "pierre_gasly",
		"titles": ["İlk Start", "Gridde Yer Edin", "Viraj Ustalığı", "Sollama Dersi", "Boss: Gasly'nin Meydan Okuması"]},
	{"name": "Avrupa Kupası", "boss": "carlos_sainz",
		"titles": ["Avrupa Turu", "Hızlı Düzlükler", "Yağmur Öncesi Tempo", "Takım Arkadaşı Düellosu", "Boss: Sainz Stratejisi"]},
	{"name": "Uluslararası Seri", "boss": "george_russell",
		"titles": ["Okyanus Ötesi", "Gece Yarışı Provası", "Yüksek Hız Testi", "Podyum Baskısı", "Boss: Russell'ın Hassas Çizgisi"]},
	{"name": "Grand Prix Elit", "boss": "lando_norris",
		"titles": ["Elit Grid", "Kusursuz Start", "DRS Savaşı", "Şampiyonluk Provası", "Boss: Norris'in Düzlük Temposu"]},
	{"name": "Dünya Şampiyonası", "boss": "lewis_hamilton",
		"titles": ["Şampiyona Açılışı", "Ferrari Fırtınası", "Leclerc'in Apeksi", "Son Viraj Baskısı", "Boss: Hamilton & Leclerc"]},
	{"name": "Efsaneler Zirvesi", "boss": "max_verstappen",
		"titles": ["Efsanelerin Gridi", "Kusursuz Hafta Sonu", "Son Tur Düellosu", "Zirveye Bir Adım", "FİNAL BOSS: Max Verstappen"]},
]

## Tempo çapaları: (aşama, ai_pace_min, ai_pace_max) — aradaki aşamalar doğrusal.
## 2026-11-29 kariyer dengesi: 30. aşama 1.016–1.042 → 1.008–1.032 (önerilen güçteki aracın temposuna hizalı).
const PACE_ANCHORS: Array[Vector3] = [Vector3(1, 0.955, 0.980), Vector3(15, 0.988, 1.012), Vector3(30, 1.008, 1.032)]


static func get_all_stages() -> Array[Dictionary]:
	var stages: Array[Dictionary] = []
	for stage_number: int in range(1, TOTAL_STAGES + 1):
		stages.append(get_stage(stage_number))
	return stages


static func get_chapter_names() -> Array[String]:
	var names: Array[String] = []
	for chapter: Dictionary in CHAPTERS:
		names.append(String(chapter["name"]))
	return names


static func get_chapter_index(stage_number: int) -> int:
	return clampi(floori(float(clampi(stage_number, 1, TOTAL_STAGES) - 1) / float(STAGES_PER_CHAPTER)), 0, CHAPTERS.size() - 1)


static func get_stage(stage_number: int) -> Dictionary:
	var stage: int = clampi(stage_number, 1, TOTAL_STAGES)
	var chapter_index: int = get_chapter_index(stage)
	var chapter: Dictionary = CHAPTERS[chapter_index]
	var local: int = (stage - 1) % STAGES_PER_CHAPTER
	var is_boss: bool = local == STAGES_PER_CHAPTER - 1
	var pace: Vector2 = _pace_for(stage)

	var pass_position: int = 4
	if is_boss:
		pass_position = 1
	elif stage > 20:
		pass_position = 2
	elif stage > 10:
		pass_position = 3

	var progress: float = float(stage - 1) / float(TOTAL_STAGES - 1)
	# Önerilen güç (2026-11-29 kariyer dengesi): başlangıç aracının gücünden (175) başlar, 850'de biter
	# (eski 125 → 880: ilk aşamalar aşırı kolay, son aşama parça birleştirme tavanının üstündeydi).
	var recommended_pr: int = roundi(RECOMMENDED_PR_START + (RECOMMENDED_PR_END - RECOMMENDED_PR_START) * pow(progress, 1.15))

	var crates: Array = ["part_standard"]
	var coins: int = 300 + 60 * stage
	var diamonds: int = 5 + floori(float(stage) / 2.0)
	if is_boss:
		diamonds += 20 + chapter_index * 5
		coins += 400 + chapter_index * 200
		if chapter_index <= 2:
			crates = ["part_premium", "driver_standard"]
		elif chapter_index <= 4:
			crates = ["part_premium", "driver_premium"]
		else:
			crates = ["part_elite", "driver_champion"]

	return {
		"stage": stage,
		"chapter_index": chapter_index,
		"chapter_name": String(chapter["name"]),
		"title": String((chapter["titles"] as Array)[local]),
		"is_boss": is_boss,
		"boss_driver_id": String(chapter["boss"]) if is_boss else "",
		"recommended_pr": recommended_pr,
		"ai_pace_min": snappedf(pace.x, 0.0001),
		"ai_pace_max": snappedf(pace.y, 0.0001),
		"pass_position": pass_position,
		"first_clear_rewards": {"coins": coins, "diamonds": diamonds, "crates": crates},
	}


static func get_pass_text(stage_data: Dictionary) -> String:
	var position: int = int(stage_data.get("pass_position", 4))
	return "1. SIRA" if position == 1 else "İLK %d" % position


static func _pace_for(stage: int) -> Vector2:
	for i: int in range(PACE_ANCHORS.size() - 1):
		var a: Vector3 = PACE_ANCHORS[i]
		var b: Vector3 = PACE_ANCHORS[i + 1]
		if float(stage) <= b.x:
			var t: float = (float(stage) - a.x) / maxf(b.x - a.x, 1.0)
			return Vector2(lerpf(a.y, b.y, t), lerpf(a.z, b.z, t))
	var last: Vector3 = PACE_ANCHORS[PACE_ANCHORS.size() - 1]
	return Vector2(last.y, last.z)
