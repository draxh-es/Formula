class_name CarAnalysis
extends RefCounted
## F1 AutoRace PC — Araç Analizi (oyun tasarımı aracı): aracın FİZİKTE gerçekten kullanılan değerlerini
## kaynaklarına ayırır — Parça, Pilot (genel bonus + özel), Sınır kırpması, Kart (pasif + süreli), Lastik,
## Diğer (temiz hava, tempo, hava koridoru / DRS anlık bonusu).
##
## Değerler F1Car'ın fizik formüllerindeki çarpanlardan okunur (aynı değişkenler), yani panelde görünen
## "TOPLAM" aracın o an kullandığı değerdir. "SINIR" faktörü < 1 ise parça + pilot toplamı PART_LIMITS
## tavanına takılmış demektir (fazlası etkisiz).
##
## build(car) → {"rows": Array[Dictionary], "passives": Array[String], "cards": Array[Dictionary], "timed": Array[Dictionary]}
## Satır: {name, unit, base, total, higher_is_better, factors: [{source, value (çarpan), note}]}

## Parça + pilot ham çarpanını ayırmak için pilotsuz parça statları (oyuncu için GameState'ten).
static func _parts_only_stats(car: F1Car) -> Dictionary:
	if not car.is_player:
		return car.base_stats
	return PartManager.calculate_car_stats(GameState.equipped_parts, GameState.vip_level)


static func build(car: F1Car) -> Dictionary:
	var rows: Array[Dictionary] = []
	var stats: Dictionary = car.base_stats
	var parts_only: Dictionary = _parts_only_stats(car)

	# 1) Azami hız (düzlük, km/s)
	var base_top: float = float(car._calibration.get("top_speed", F1Car.BASE_TOP_SPEED_KMH / 3.6)) * 3.6
	var dyn_bonus: float = 0.0
	if car.is_in_slipstream:
		dyn_bonus += F1Car.SLIP_TOP_BONUS * car.slipstream_intensity * car._card_slip_mult * car._part_slip_mult * car._drv_slip_mult
	if car.is_overtake_mode:
		dyn_bonus += F1Car.OVERTAKE_TOP_BONUS * car._part_ers_power_mult * car.get_modifier_multiplier("ers_power") * car._card_drs_power_mult
	var dyn_raw: float = car._card_top_mult * (1.0 + dyn_bonus)
	var dyn_capped: float = minf(dyn_raw, F1Car.MAX_DYNAMIC_SPEED_MULT)
	rows.append(_row("Azami hız (düzlük)", "km/s", base_top, car.get_effective_top_speed() * 3.6, true, [
		_split_parts_driver(parts_only, stats, "top_speed_mult", car._part_top_mult),
		_f("Pilot: temiz hava", car._get_clean_air_mult(), "önde araç yokken" if car._drv_clean_air_add > 0.0 else ""),
		_f("Kart", car._card_top_mult, ""),
		_f("Süreli etki", car.get_modifier_multiplier("top_speed"), ""),
		_f("Hava koridoru / DRS", 1.0 + dyn_bonus, "anlık"),
		_f("Yumuşak sınır (360+ km/s)", _soft_cap_factor(car, dyn_capped), "360 üstü azalan getiri"),
		_f("Lastik", car._tire_top_mult, ""),
		_f("Tempo (AI / oyuncu)", car.pace_multiplier, ""),
	]))

	# 2) Viraj tutuşu (limit hız ∝ √tutuş)
	var corner_raw: float = car._part_corner_mult * car._card_corner_mult * car._get_clean_air_mult()
	var corner_capped: float = minf(corner_raw, F1Car.MAX_TOTAL_CORNER_MULT)
	rows.append(_row("Viraj tutuşu", "x", 1.0, car.get_corner_scale(), true, [
		_split_parts_driver(parts_only, stats, "corner_grip_mult", car._part_corner_mult),
		_f("Kart", car._card_corner_mult, ""),
		_f("Pilot: temiz hava", car._get_clean_air_mult(), ""),
		_f("Toplam tavan 1.18x", corner_capped / maxf(corner_raw, 0.0001), "parça × kart × temiz hava"),
		_f("Süreli etki", car.get_modifier_multiplier("cornering"), ""),
		_f("Lastik", car._tire_corner_mult, ""),
		_f("Tempo / viraj becerisi", car.pace_multiplier * car.cornering_multiplier, ""),
	]))

	# 3) Hızlanma
	var launch: float = F1Car.BASE_LAUNCH_ACCEL * car._part_accel_mult * car.get_modifier_multiplier("acceleration") \
		* car._card_accel_mult * car._get_driver_accel_mult() * car._tire_accel_mult
	rows.append(_row("Hızlanma (kalkış ivmesi)", "m/sn²", F1Car.BASE_LAUNCH_ACCEL, launch, true, [
		_split_parts_driver(parts_only, stats, "accel_mult", car._part_accel_mult),
		_f("Pilot: start / viraj çıkışı / sollama", car._get_driver_accel_mult(), "anlık"),
		_f("Kart", car._card_accel_mult, ""),
		_f("Süreli etki", car.get_modifier_multiplier("acceleration"), ""),
		_f("Lastik", car._tire_accel_mult, ""),
	]))

	# 4) Fren (otomatik pilotun kullandığı yavaşlama)
	var late_parts: float = float(parts_only.get("late_braking_bonus", 0.0))
	var late_total_raw: float = float(stats.get("late_braking_bonus", 0.0))
	var decel: float = car.physics.brake_decel * car.get_modifier_multiplier("braking") * (1.0 + car._part_late_braking + car._card_late_braking) * car._tire_brake_mult
	rows.append(_row("Fren gücü", "m/sn²", car.physics.brake_decel, decel, true, [
		_f("Parça (geç fren)", 1.0 + late_parts, ""),
		_f("Pilot (geç fren)", (1.0 + late_total_raw) / maxf(1.0 + late_parts, 0.0001), ""),
		_f("SINIR", (1.0 + car._part_late_braking) / maxf(1.0 + late_total_raw, 0.0001), "tavan +%40"),
		_f("Kart (geç fren)", (1.0 + car._part_late_braking + car._card_late_braking) / maxf(1.0 + car._part_late_braking, 0.0001), ""),
		_f("Süreli etki", car.get_modifier_multiplier("braking"), ""),
		_f("Lastik", car._tire_brake_mult, ""),
	]))

	# 5) Direksiyon çevikliği (yanal hız)
	rows.append(_row("Direksiyon çevikliği", "x", 1.0, car.get_agility_mult(), true, [
		_split_parts_driver(parts_only, stats, "lateral_agility_mult", car._part_agility_mult),
		_f("Kart", car._card_agility_mult, ""),
	]))

	# 6) Hava koridoru gücü
	rows.append(_row("Hava koridoru gücü", "x", 1.0, car._card_slip_mult * car._part_slip_mult * car._drv_slip_mult, true, [
		_f("Parça", car._part_slip_mult, ""),
		_f("Pilot", car._drv_slip_mult, ""),
		_f("Kart", car._card_slip_mult, ""),
	]))

	# 7) Overtake (DRS + ERS) gücü ve süresi
	rows.append(_row("Overtake / DRS gücü", "x", 1.0, car._part_ers_power_mult * car.get_modifier_multiplier("ers_power") * car._card_drs_power_mult, true, [
		_split_parts_driver(parts_only, stats, "ers_power_mult", car._part_ers_power_mult),
		_f("Kart", car._card_drs_power_mult, ""),
		_f("Süreli etki", car.get_modifier_multiplier("ers_power"), ""),
	]))
	var duration: float = F1Car.OVERTAKE_DURATION * car._part_ers_duration_mult * car.get_modifier_multiplier("ers_power") \
		+ car._card_overtake_duration_add + car._drv_overtake_duration_add
	rows.append(_row("Overtake süresi", "sn", F1Car.OVERTAKE_DURATION, duration, true, [
		_split_parts_driver(parts_only, stats, "ers_duration_mult", car._part_ers_duration_mult),
		_f("Pilot (+sn)", (F1Car.OVERTAKE_DURATION + car._drv_overtake_duration_add) / F1Car.OVERTAKE_DURATION, "+%.1f sn" % car._drv_overtake_duration_add),
		_f("Kart (+sn)", (F1Car.OVERTAKE_DURATION + car._card_overtake_duration_add) / F1Car.OVERTAKE_DURATION, "+%.1f sn" % car._card_overtake_duration_add),
	]))
	rows.append(_row("Overtake şarj hızı", "x", 1.0, car._card_charge_mult, true, [
		_f("Kart", car._card_charge_mult, ""),
	]))
	rows.append(_row("Overtake bekleme süresi", "x", 1.0, car._card_cooldown_mult * car._part_ers_cooldown_mult * car._drv_cooldown_mult, false, [
		_f("Parça", car._part_ers_cooldown_mult, ""),
		_f("Pilot", car._drv_cooldown_mult, ""),
		_f("Kart", car._card_cooldown_mult, ""),
	]))

	# 8) Kayıplar
	rows.append(_row("Kerb hız kaybı", "x", 1.0, car._card_kerb_loss_mult * car._part_kerb_loss_mult * car._drv_kerb_loss_mult, false, [
		_f("Parça", car._part_kerb_loss_mult, ""),
		_f("Pilot", car._drv_kerb_loss_mult, ""),
		_f("Kart", car._card_kerb_loss_mult, ""),
	]))
	rows.append(_row("Temas hız kaybı", "x", 1.0, car._part_contact_loss_mult * car._card_contact_loss_mult * car._drv_contact_loss_mult, false, [
		_f("Parça", car._part_contact_loss_mult, ""),
		_f("Pilot", car._drv_contact_loss_mult, ""),
		_f("Kart", car._card_contact_loss_mult, ""),
	]))
	rows.append(_row("Lastik aşınması (GP)", "x", 1.0, car.get_tire_wear_multiplier(), false, [
		_f("Parça", car._part_tire_wear_mult, ""),
		_f("Pilot", car._drv_tire_wear_mult, ""),
		_f("Kart", car._card_tire_wear_mult, ""),
	]))

	return {
		"rows": rows,
		"passives": _driver_passive_lines(car),
		"cards": car.card_manager.get_collected_cards() if car.card_manager != null else [],
		"timed": car.active_modifiers.duplicate(true),
		"driver_id": String(stats.get("driver_id", "")),
		"driver_all": float(stats.get("driver_all_stat_bonus", 0.0)),
	}


## Parça çarpanını "Parça × Pilot × SINIR" olarak ayırır (pilot genel bonusu GameState'te parça çarpanına katılır).
static func _split_parts_driver(parts_only: Dictionary, stats: Dictionary, key: String, used: float) -> Dictionary:
	var parts_value: float = float(parts_only.get(key, 1.0))
	var with_driver: float = float(stats.get(key, parts_value))
	return {"source": "Parça + Pilot", "value": used, "parts": parts_value, "driver": with_driver / maxf(parts_value, 0.0001),
		"clamp": used / maxf(with_driver, 0.0001), "note": ""}


static func _f(source: String, value: float, note: String) -> Dictionary:
	return {"source": source, "value": value, "note": note}


static func _row(name: String, unit: String, base: float, total: float, higher_is_better: bool, factors: Array) -> Dictionary:
	return {"name": name, "unit": unit, "base": base, "total": total, "higher_is_better": higher_is_better, "factors": factors}


static func _driver_passive_lines(car: F1Car) -> Array[String]:
	var lines: Array[String] = []
	if car.late_braking_bonus > 0.0:
		lines.append("Geç frenleme +%d%% → viraj çıkışında ek ivme (%s)" % [roundi(car.late_braking_bonus * 100.0), "ŞU AN AKTİF" if car._corner_exit_timer > 0.0 else "fren bölgesi bitince"])
	if car._drv_clean_air_add > 0.0:
		lines.append("Temiz hava +%.1f%% hız/viraj (%s)" % [car._drv_clean_air_add * 100.0, "ŞU AN AKTİF" if car.is_clean_air else "önünde araç var"])
	if car._drv_launch_mult > 1.0:
		lines.append("Start kalkışı ×%.2f ilk %.0f sn (%s)" % [car._drv_launch_mult, car._drv_launch_time, "AKTİF" if car._get_launch_mult() > 1.0 else "bitti"])
	if car._drv_overtake_boost_pct > 0.0:
		lines.append("Sollama sonrası +%.1f%% ivme" % (car._drv_overtake_boost_pct * 100.0))
	if car._drv_slip_mult > 1.0:
		lines.append("Hava koridoru ×%.2f" % car._drv_slip_mult)
	if car._drv_overtake_duration_add > 0.0:
		lines.append("Overtake süresi +%.1f sn" % car._drv_overtake_duration_add)
	if car._drv_cooldown_mult < 1.0:
		lines.append("Overtake bekleme ×%.2f" % car._drv_cooldown_mult)
	if car._drv_kerb_loss_mult < 1.0:
		lines.append("Kerb kaybı ×%.2f" % car._drv_kerb_loss_mult)
	if car._drv_contact_loss_mult < 1.0:
		lines.append("Temas kaybı ×%.2f" % car._drv_contact_loss_mult)
	if car._drv_tire_wear_mult < 1.0:
		lines.append("Lastik aşınması ×%.2f (yalnız GP)" % car._drv_tire_wear_mult)
	if lines.is_empty():
		lines.append("Özel pasif yok")
	return lines


## Yumuşak hız sınırının bu araçta hıza uyguladığı oran (1.0 = etkisiz).
static func _soft_cap_factor(car: F1Car, dyn_mult: float) -> float:
	var raw: float = car.get_effective_top_speed()
	var top0: float = float(car._calibration.get("top_speed", F1Car.BASE_TOP_SPEED_KMH / 3.6))
	var uncapped: float = top0 * car._part_top_mult * car._tire_top_mult * car._get_clean_air_mult() * car.pace_multiplier \
			* car.get_modifier_multiplier("top_speed") * dyn_mult
	return clampf(F1Car.soft_speed_cap(uncapped) / maxf(uncapped, 0.001), 0.0, 1.0) if raw > 0.0 else 1.0
