class_name ProgressGuide
extends RefCounted
## F1 AutoRace PC — "Sıradaki hedef" rehberi: oyuncunun şu anki durumuna göre en faydalı TEK adımı seçer.
##
## Öncelik: ücretsiz kutu → alınabilir görev ödülü → alınabilir lig ödülü → birleştirilebilir parça →
## araç gücü (PR) önerilenin çok altında → sıradaki kariyer yarışı.
## Dönüş: {icon, color, title, detail, button, screen ("" ise action), action ("career" / "league")}.

const PR_GAP_WARNING: int = 15


static func get_next_goal() -> Dictionary:
	# Öğretici: hiç yarışmamış ve öğreticiyi bitirmemiş oyuncu için ilk adım.
	if not GameState.tutorial_completed and int(GameState.career_stats.get("total_races", 0)) == 0:
		return {
			"icon": "race", "color": Color(0.2, 0.85, 0.45),
			"title": "ÖĞRETİCİ: SÜRÜŞÜ ÖĞREN",
			"detail": "Gerçek bir yarışın içinde kısa dersler — ilk kez bitirince +%d Para, +%d Elmas." % [GameState.TUTORIAL_REWARD_COINS, GameState.TUTORIAL_REWARD_DIAMONDS],
			"button": "Öğreticiye Başla", "screen": "", "action": "tutorial",
		}
	var crates: int = GameState.get_total_owned_crates()
	if crates > 0:
		return {
			"icon": "shop", "color": Color(1.0, 0.78, 0.2),
			"title": "%d ÜCRETSİZ KUTUN VAR" % crates,
			"detail": "Kutuları aç: yeni parça veya pilot kazanırsın, aracın güçlenir.",
			"button": "Kutuları Aç", "screen": "shop", "action": "",
		}
	var missions: int = GameState.get_claimable_mission_count()
	if missions > 0:
		return {
			"icon": "missions", "color": Color(0.2, 0.85, 0.45),
			"title": "%d GÖREV ÖDÜLÜ HAZIR" % missions,
			"detail": "Tamamladığın görevlerin para, elmas ve kutu ödüllerini topla.",
			"button": "Ödülleri Al", "screen": "missions", "action": "",
		}
	var league_rewards: int = GameState.get_claimable_league_reward_count()
	if league_rewards > 0:
		return {
			"icon": "leagues", "color": Color(0.2, 0.85, 0.45),
			"title": "LİG ÖDÜLÜN HAZIR",
			"detail": "Yeni lige yükseldin — yükselme ödülünü al.",
			"button": "Ligler", "screen": "leagues", "action": "",
		}
	var pairs: int = GameState.count_mergeable_pairs()
	if pairs > 0:
		return {
			"icon": "garage", "color": Color(0.35, 0.8, 1.0),
			"title": "%d PARÇA BİRLEŞTİRİLEBİLİR" % pairs,
			"detail": "Aynı tür ve seviyedeki 2 parçayı birleştir → 1 seviye yüksek parça. Araç gücün (PR) artar.",
			"button": "Garaja Git", "screen": "garage", "action": "",
		}
	var stage: Dictionary = CareerDatabase.get_stage(GameState.career_stage)
	var my_pr: int = get_player_pr()
	var recommended: int = int(stage.get("recommended_pr", 0))
	if my_pr + PR_GAP_WARNING < recommended:
		var can_buy: bool = GameState.coins >= 400
		return {
			"icon": "garage", "color": Color(1.0, 0.55, 0.15),
			"title": "ARACIN GÜÇLENMELİ",
			"detail": "Bu aşama için önerilen güç %d PR, seninki %d PR. %s" % [recommended, my_pr,
				"Mağazadan parça kutusu al ve birleştir." if can_buy else "Hızlı Lig yarışlarıyla para kazanıp parça al."],
			"button": "Mağaza" if can_buy else "Hızlı Lig Yarışı",
			"screen": "shop" if can_buy else "", "action": "" if can_buy else "league",
		}
	return {
		"icon": "race", "color": Color(0.88, 0.02, 0.0),
		"title": "KARİYER AŞAMA %d: %s" % [int(stage["stage"]), String(stage["title"]).to_upper()],
		"detail": "Hedef: %s bitir. İlk geçişte ödül kazanır ve sonraki aşamayı açarsın." % CareerDatabase.get_pass_text(stage).to_lower(),
		"button": "Yarışa Başla", "screen": "", "action": "career",
	}


## Toplam araç gücü (parçalar + pilot).
static func get_player_pr() -> int:
	return GameState.get_total_power_rating()


## Ana ekran kariyer kartı için özet.
static func get_career_card() -> Dictionary:
	var stage: Dictionary = CareerDatabase.get_stage(GameState.career_stage)
	var rewards: Dictionary = stage.get("first_clear_rewards", {})
	var first_clear: bool = int(stage["stage"]) > GameState.highest_career_stage_cleared
	return {
		"stage": int(stage["stage"]),
		"total": CareerDatabase.TOTAL_STAGES,
		"chapter": String(stage["chapter_name"]),
		"title": String(stage["title"]),
		"is_boss": bool(stage["is_boss"]),
		"boss_name": String(DriverDatabase.get_driver_by_id(String(stage["boss_driver_id"])).get("name", "")) if bool(stage["is_boss"]) else "",
		"target": CareerDatabase.get_pass_text(stage),
		"recommended_pr": int(stage["recommended_pr"]),
		"player_pr": get_player_pr(),
		"first_clear": first_clear,
		"coins": int(rewards.get("coins", 0)),
		"diamonds": int(rewards.get("diamonds", 0)),
		"crates": (rewards.get("crates", []) as Array).size(),
	}


## İlerleme döngüsü ("Nasıl İlerlerim" tanıtımı) — 4 adım.
static func get_intro_steps() -> Array[Dictionary]:
	return [
		{"icon": "race", "title": "YARIŞ", "text": "Kariyer, Lig veya Gerçek GP yarışlarına gir. Sen yalnızca yönü (A/D) seçersin; gaz ve fren otomatiktir. İyi bitirdikçe daha çok kazanırsın."},
		{"icon": "shop", "title": "KAZAN & AÇ", "text": "Yarışlardan para, elmas, kupa ve kutu gelir. Kutulardan rastgele araç parçaları ve F1 pilotları çıkar."},
		{"icon": "garage", "title": "BİRLEŞTİR", "text": "Garajda aynı tür ve seviyedeki 2 parçayı birleştirerek 1 seviye yüksek parça elde et. Parça seviyeleri aracının gücünü (PR) belirler."},
		{"icon": "leagues", "title": "YÜKSEL", "text": "PR arttıkça kariyerin zor aşamalarını geçer, kupa toplayıp üst liglere çıkarsın. Üstteki \"SIRADAKİ HEDEF\" şeridi her zaman bir sonraki adımı gösterir."},
	]
