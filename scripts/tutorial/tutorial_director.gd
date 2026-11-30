class_name TutorialDirector
extends Node
## F1 AutoRace PC — Etkileşimli öğretici (bir yarışın içinde, Red Bull Ring).
##
## Dersler sırayla: start → otomatik gaz/fren → A/D direksiyon → yarış çizgisi (dış-iç-dış) → kerb & çim →
## kayma / savrulma → S "Yavaşla" → hava koridoru → Overtake/DRS + sollama → yetenek kartı → L oto çizgi →
## Gerçek GP bilgisi → bitiş (ilk seferde +500 Para / +10 Elmas).
##
## Her dersin başında geri sarma noktası kaydedilir (oyuncu + yardımcı araç). Ders başarısız olursa
## (çime çıkma, spin, hedefi kaçırma, süre aşımı) ekran kararır, "GERİ SARILIYOR" yazar, araçlar o noktaya
## ışınlanır ve ders yeniden başlar. 3. denemeden sonra derse özel ipucu gösterilir.
## Pistteki yeşil şerit / yarış çizgisi noktaları / kerb hedefi 3B işaretlerle çizilir.

const GREEN: Color = Color(0.1, 1.0, 0.35)
const GOLD: Color = Color(1.0, 0.72, 0.05)
const RED: Color = Color(1.0, 0.3, 0.25)
const BLUE: Color = Color(0.15, 0.6, 1.0)
const CORNER_START_KAPPA: float = 0.009
const CORNER_END_KAPPA: float = 0.004
const STRAIGHT_KAPPA: float = 0.0035

## Ders tanımları: id, başlık, metin, tuşlar, ipucu (3. başarısızlıktan sonra).
const LESSONS: Array[Dictionary] = [
	{"id": "start", "title": "START", "keys": "W  /  ↑",
		"text": "5 kırmızı ışık yanar. Işıklar SÖNÜNCE W ya da ↑ tuşuna bas: ne kadar hızlı basarsan kalkış o kadar güçlü olur. Erken basarsan patinaj yaparsın; hiç basmazsan araç kısa süre sonra kendiliğinden kalkar."},
	{"id": "auto", "title": "OTOMATİK GAZ VE FREN", "keys": "",
		"text": "Hiçbir tuşa basma ve izle: araç virajdan önce kendiliğinden fren yapar, çıkışta yeniden gaz verir.",
		"hint": "ATAK: W / ↑ basılıyken araç daha geç fren yapar ve erken gaz verir — daha hızlı, ama arka kayabilir."},
	{"id": "steer", "title": "DİREKSİYON: DÖN VE HİZALAN", "keys": "A  /  D",
		"text": "A ile sola, D ile sağa DÖNERSİN: tuşu tuttukça araç döner ve yana gider. Bırakınca direksiyon yardımı aracı pist yönüne hizalar.",
		"hint": "Kısa basışlarla dön: uzun basarsan araç fazla döner — karşı tuşa kısa bas ya da bırak, araç hizalanır."},
	{"id": "line", "title": "YARIŞ ÇİZGİSİ: DIŞ – İÇ – DIŞ", "keys": "A  /  D",
		"text": "Virajdan önce dışa yönel, viraja erkenden içe dön ve apex'e (viraj ortasındaki iç nokta) değ, çıkışta tekrar dışa aç. Sarı noktaları izle.",
		"hint": "Dönüşe noktalardan biraz önce başla: araç dönmek için zaman ister, geç kalırsan apex'i kaçırırsın."},
	{"id": "kerb", "title": "KERB VE ÇİM", "keys": "A  /  D",
		"text": "Kırmızı-beyaz kerb biraz yavaşlatır; çim çok yavaşlatır ve pist dışı sayılır. Mavi işarette kerbe dokun — çime değersen hemen pist tarafına dön!",
		"hint": "Kerbe doğru kısa bir dönüş yap, sonra tuşu bırak: araç hizalanınca kerbin üstünde düz gider."},
	{"id": "slide", "title": "VİRAJDA KAYMA VE SAVRULMA", "keys": "A  /  D",
		"text": "Virajda tuşu uzun ve sert tutarsan araç lastiklerin taşıyabileceğinden fazla döner: önce dışa kayar (understeer), limitte arka kopar (savrulma, spin). Bu virajı yumuşak dönerek ve çime girmeden geç.",
		"hint": "Virajda tuşa kısa kısa bas, dönüşü bölerek yap; tek uzun basış aracı savurur."},
	{"id": "slow", "title": "YAVAŞLA", "keys": "S",
		"text": "Düzlükte S'ye basılı tut: araç yavaşlar (birinin arkasına geçmek için). Virajda S çalışmaz — virajda fren zaten otomatik.",
		"hint": "Düz bir yerde S'yi en az 1 saniye basılı tut."},
	{"id": "slip", "title": "HAVA KORİDORU", "keys": "A  /  D",
		"text": "Öndeki aracın tam arkasına, aynı şeride geç. Hava koridoru seni çeker: alttaki HAVA KORİDORU göstergesi yanar.",
		"hint": "Öndeki araçla aynı şeritte kal; yanına geçersen koridor kaybolur."},
	{"id": "overtake", "title": "OVERTAKE (DRS) VE SOLLAMA", "keys": "A  /  D",
		"text": "Arkasında kaldıkça Overtake modu kendiliğinden dolar ve DRS açılır. Sonra A/D ile yan şeride geç ve onu sol!",
		"hint": "Önce tam arkasına gir, OVERTAKE / DRS yanınca yana kay ve geç."},
	{"id": "card", "title": "YETENEK KARTLARI", "keys": "1  /  2  /  3",
		"text": "Yarışta kart kapısından geçince 3 karttan birini seçersin: hız, viraj, hava koridoru gibi süreli güçler. Şimdi bir kart seç!"},
	{"id": "autoline", "title": "OTOMATİK YARIŞ ÇİZGİSİ", "keys": "L",
		"text": "L'ye bas: araç yarış çizgisini kendisi izler (biraz temkinli, neredeyse hiç savrulmaz). Biraz izle, sonra tekrar L ile kapat.",
		"hint": "L tuşuna bir kez bas, 3 saniye bekle, sonra yine L."},
	{"id": "gp", "title": "GERÇEK GP", "keys": "P",
		"text": ""},
]

var _rm: RaceManager
var _player: F1Car
var _spline: TrackSpline
var _helper: F1Car = null

var _index: int = -1
var _lesson: Dictionary = {}
var _checkpoint: Dictionary = {}
var _fails: int = 0
var _state: String = "welcome"          # welcome / running / passed / rewinding / modal / done
var _t: float = 0.0
var _counter: float = 0.0
var _sub: int = 0
var _data: Dictionary = {}
var _original_auto_line: bool = false
var _passed_timer: float = 0.0

# Arayüz
var _layer: CanvasLayer
var _top_layer: CanvasLayer
var _panel: PanelContainer
var _step_label: Label
var _title_label: Label
var _text_label: Label
var _keys_box: HBoxContainer
var _status_label: Label
var _progress: ProgressBar
var _hint_label: Label
var _fade: ColorRect
var _modal: Control = null

# 3B işaretler
var _markers: Node3D
var _marker_mats: Dictionary = {}


func setup(race_manager: RaceManager) -> void:
	_rm = race_manager
	_player = race_manager.player
	_spline = race_manager.spline
	process_mode = Node.PROCESS_MODE_ALWAYS
	_original_auto_line = GameState.is_auto_racing_line_enabled()
	_player.set_auto_line(false)
	for car: F1Car in _rm.cars:
		if car != _player:
			_helper = car
			break
	_markers = Node3D.new()
	_markers.name = "TutorialMarkers"
	_rm.add_child(_markers)
	_build_ui()
	_rm.card_chosen.connect(_on_card_chosen)
	_player.overtake_completed.connect(_on_player_overtake)
	_show_welcome()


# ==============================================================================
# DÖNGÜ
# ==============================================================================
func _process(delta: float) -> void:
	if _state == "welcome" or _state == "done" or _state == "rewinding" or _state == "modal":
		return
	if get_tree().paused:
		return
	var dt: float = minf(delta, 0.05)
	_t += dt
	# Kasıtlı çizgi dışı derslerde (direksiyon şeritleri, kerb) otomatik pilot ideal yolu varsaymasın:
	# oyuncu bilerek başka yere gidiyor → temkinli (direksiyon) tahmini.
	if _player != null:
		var lesson_id: String = String(_lesson.get("id", ""))
		_player.conservative_prediction = lesson_id == "steer" or lesson_id == "kerb"
	if _state == "passed":
		_passed_timer -= dt
		if _passed_timer <= 0.0:
			_next_lesson()
		return
	_update_lesson(dt)
	_animate_markers()


func _next_lesson() -> void:
	_clear_markers()
	_index += 1
	_fails = 0
	if _index >= LESSONS.size():
		_finish()
		return
	_lesson = LESSONS[_index]
	_begin_lesson(true)


## Dersi başlat: geri sarma noktası kaydedilir (yeni derste) ve ders verileri kurulur.
func _begin_lesson(save_checkpoint: bool) -> void:
	_state = "running"
	_t = 0.0
	_counter = 0.0
	_sub = 0
	_data = {}
	if save_checkpoint:
		_checkpoint = {"player": _player.capture_state()}
		if _helper != null and not _helper.tutorial_parked:
			_checkpoint["helper"] = _helper.capture_state()
	_show_lesson_panel()
	_setup_lesson()


func _setup_lesson() -> void:
	var d: float = _player.distance_on_track
	match String(_lesson["id"]):
		"auto":
			var corner: Dictionary = _find_next_corner(d + 60.0)
			_data["end_total"] = _player.total_distance + _ahead(d, float(corner["end"])) + 40.0
		"steer":
			# Yön modeli: önce dönmeyi (D basılı → araç döner) ve hizalanmayı (bırak → düzelir) dene,
			# sonra yeşil şeritler o anki konumdan itibaren çizilir.
			_data["phase"] = 0
			# Dönüş yönü pistin geniş tarafına: araç sağ yarıdaysa A (sola), değilse D (sağa) — kenara sürmesin.
			_data["dir"] = -1.0 if _player.lateral_pos > 0.0 else 1.0
			_data["zones"] = []
			_data["deadline_total"] = _player.total_distance + 900.0
		"line":
			var corner: Dictionary = _find_next_corner(d + 120.0)
			_data["corner"] = corner
			_draw_racing_line(float(corner["start"]) - 160.0, float(corner["end"]) + 90.0)
		"kerb":
			# Kerb her yerde yok: ileride gerçekten kerb olan ≥ 25 m'lik bir bölüm bul (önce viraj dışı).
			var kerb: Dictionary = _find_kerb_segment(d + 120.0)
			_data["kerb"] = kerb
			_data["kerb_side"] = float(kerb["side"])
			_draw_zone(float(kerb["start"]), float(kerb["end"]), float(kerb["lat"]), BLUE, 0.12)
			_data["deadline_total"] = _player.total_distance + _ahead(d, float(kerb["end"])) + 120.0
		"slide":
			var corner: Dictionary = _find_next_corner(d + 120.0)
			_data["corner"] = corner
			_data["end_total"] = _player.total_distance + _ahead(d, float(corner["end"])) + 30.0
			_data["spins"] = _player.oversteer.spin_count
		"slow":
			_data["ref_speed"] = -1.0
			_data["deadline_total"] = _player.total_distance + 3500.0
		"slip", "overtake":
			_place_helper(48.0 if String(_lesson["id"]) == "slip" else 30.0)
			_data["deadline_total"] = _player.total_distance + 2600.0
			_data["overtakes"] = _player.overtakes_made
		"card":
			_rm.tutorial_open_card_selection()
		"autoline":
			_rm.tutorial_lock_auto_line = false
			_park_helper()
		"gp":
			_show_gp_modal()


# ==============================================================================
# DERS KOŞULLARI
# ==============================================================================
func _update_lesson(dt: float) -> void:
	var id: String = String(_lesson["id"])
	match id:
		"start":
			if _rm.is_tutorial_racing() and _player.current_speed > 25.0:
				_pass("Harika bir start!")
		"auto":
			_set_progress(1.0 - (float(_data["end_total"]) - _player.total_distance) / 900.0)
			if _player.is_braking:
				_data["braked"] = true
			if _player.total_distance >= float(_data["end_total"]):
				_pass("Gördün mü? Fren ve gaz kendiliğinden.")
		"steer":
			var phase: int = int(_data.get("phase", 2))
			if phase < 2:
				if _player.is_on_grass:
					_fail("Çime çıktın — tuşu daha kısa tut")
					return
				if _player.total_distance > float(_data["deadline_total"]):
					_fail("Direksiyonu denemedin")
					return
				if phase == 0:
					var sdir: float = float(_data.get("dir", 1.0))
					_status("D'yi basılı tut: araç sağa dönsün" if sdir > 0.0 else "A'yı basılı tut: araç sola dönsün")
					_set_progress(_player.lateral_velocity * sdir / 3.5)
					if _player.lateral_velocity * sdir > 3.5:
						_data["phase"] = 1
						AudioManager.play_ui_tick()
						_rm.tutorial_flash("✓ DÖNÜYORSUN", GREEN, 0.7)
				else:
					var pressing: bool = absf(Input.get_axis("move_left", "move_right")) > 0.05
					_status("Şimdi tuşu BIRAK: araç pist yönüne hizalanır" if pressing or absf(_player.lateral_velocity) > 0.8 else "Hizalandı!")
					_set_progress(1.0 - absf(_player.lateral_velocity) / 4.0)
					if not pressing and absf(_player.lateral_velocity) < 0.8:
						_data["phase"] = 2
						AudioManager.play_ui_tick()
						_rm.tutorial_flash("✓ HİZALANDI", GREEN, 0.7)
						# Şeritler şimdiki konumdan itibaren: önce sol, sonra sağ.
						var here: float = _player.distance_on_track
						var straight: float = _find_straight(here + 40.0, 260.0)
						_data["origin_d"] = here
						_data["origin_total"] = _player.total_distance
						_data["zones"] = [
							{"start": straight + 50.0, "end": straight + 120.0, "lat": -0.62},
							{"start": straight + 160.0, "end": straight + 230.0, "lat": 0.62},
						]
						for zone_entry: Dictionary in _data["zones"]:
							_draw_zone(float(zone_entry["start"]), float(zone_entry["end"]), float(zone_entry["lat"]), GREEN)
				return
			var zones: Array = _data["zones"]
			if _sub >= zones.size():
				_pass("Direksiyon tamam!")
				return
			var zone: Dictionary = zones[_sub]
			var rel_start: float = _ahead(float(_data["origin_d"]), float(zone["start"]))
			var rel_end: float = _ahead(float(_data["origin_d"]), float(zone["end"]))
			var travelled: float = _player.total_distance - float(_data["origin_total"])
			_status("Hedef: %s şerit  (%d / %d)" % ["SOL" if float(zone["lat"]) < 0.0 else "SAĞ", _sub + 1, zones.size()])
			if travelled >= rel_start and travelled <= rel_end:
				if absf(_player.lateral_pos - float(zone["lat"])) <= 0.28:
					_counter += dt
				_set_progress(_counter / 0.6)
				if _counter >= 0.6:
					_sub += 1
					_counter = 0.0
					AudioManager.play_ui_tick()
					_rm.tutorial_flash("✓", GREEN, 0.6)
			elif travelled > rel_end:
				_fail("Yeşil şeridi kaçırdın")
		"line":
			var corner: Dictionary = _data["corner"]
			if _player.is_on_grass:
				_fail("Çime çıktın")
				return
			var apex_rel: float = _ahead_from_checkpoint(float(corner["apex"]))
			var end_rel: float = _ahead_from_checkpoint(float(corner["end"])) + 30.0
			var travelled: float = _player.total_distance - float(_checkpoint["player"]["total_distance"])
			var line: RacingLine = RacingLine.get_for(_spline)
			if absf(travelled - apex_rel) < 25.0:
				var target_lat: float = line.get_lat_at(_player.distance_on_track)
				if absf(_player.lateral_pos - target_lat) <= 0.38:
					_data["apex_ok"] = true
			_status("Apex: %s" % ("✓ içeriden geçtin" if bool(_data.get("apex_ok", false)) else "viraj ortasında içe kay"))
			if travelled > end_rel:
				if bool(_data.get("apex_ok", false)):
					_pass("Kusursuz çizgi!")
				else:
					_fail("Apex'i kaçırdın — viraj ortasında içeride olmalısın")
		"kerb":
			# Kerb bandı dar (~0.7 m): çime kısa değmek hemen başarısızlık değil; 0.6 sn'den uzun çim → geri sar.
			if _player.is_on_grass:
				_data["grass_t"] = float(_data.get("grass_t", 0.0)) + dt
				_data["touched_grass"] = true
				_status("Çimdesin! Hemen pist tarafına dön")
				if float(_data["grass_t"]) > 0.6:
					_fail("Çimde kaldın — kerbe dokun ama çimden uzak dur")
				return
			_data["grass_t"] = 0.0
			if _player.is_on_kerb:
				_pass("Kerbe dokundun!" if not bool(_data.get("touched_grass", false)) else "Kerbe dokundun — ama çime de değdin, çim seni yavaşlatır")
				return
			if _player.total_distance > float(_data["deadline_total"]):
				_fail("Kerbe dokunmadın")
		"slide":
			if _player.oversteer.spin_count > int(_data["spins"]):
				_fail("Spin attın!")
				return
			if _player.is_on_grass:
				_fail("Çime çıktın")
				return
			_set_progress(1.0 - (float(_data["end_total"]) - _player.total_distance) / 800.0)
			if _player.total_distance >= float(_data["end_total"]):
				_pass("Kontrollü viraj!")
		"slow":
			var on_straight: bool = _player.physics.is_straight(_spline, _player.distance_on_track)
			var pressing: bool = _player.controls.manual_slow and on_straight
			if pressing:
				if float(_data["ref_speed"]) < 0.0:
					_data["ref_speed"] = _player.current_speed
				var drop_kmh: float = (float(_data["ref_speed"]) - _player.current_speed) * 3.6
				_set_progress(drop_kmh / 40.0)
				_status("Yavaşlama: %d / 40 km/s" % maxi(roundi(drop_kmh), 0))
				if drop_kmh >= 40.0:
					_pass("Yavaşlamayı öğrendin!")
			else:
				_data["ref_speed"] = -1.0
				_status("Düzlükte S'yi basılı tut" if on_straight else "Düzlüğü bekle — virajda S çalışmaz")
			if _player.total_distance > float(_data["deadline_total"]):
				_fail("S'yi düzlükte basılı tutmadın")
		"slip":
			if _helper == null:
				_pass("")
				return
			if _player.is_in_slipstream:
				_counter += dt
			_set_progress(_counter / 1.5)
			var gap: float = _spline.distance_delta(_player.distance_on_track, _helper.distance_on_track)
			_status("Öndeki araç: %d m  •  koridor %.1f / 1.5 sn" % [roundi(gap), _counter])
			if _counter >= 1.5:
				_pass("Hava koridoru seni çekti!")
			elif gap < -8.0:
				_fail("Önce arkasına girmeliydin")
			elif _player.total_distance > float(_data["deadline_total"]) or gap > 260.0:
				_fail("Arkasına giremedin")
		"overtake":
			if _helper == null:
				_pass("")
				return
			var gap2: float = _spline.distance_delta(_player.distance_on_track, _helper.distance_on_track)
			if _player.is_overtake_mode:
				_data["drs_seen"] = true
			_status("OVERTAKE: %s  •  fark %d m" % ["AÇIK ✓" if bool(_data.get("drs_seen", false)) else "doluyor %d%%" % roundi(_player.overtake_charge * 100.0), roundi(gap2)])
			_set_progress(_player.overtake_charge if not bool(_data.get("drs_seen", false)) else 1.0)
			if _player.overtakes_made > int(_data["overtakes"]) or gap2 < -12.0:
				_pass("Sollama tamam!")
			elif _player.total_distance > float(_data["deadline_total"]):
				_fail("Sollayamadın")
		"card":
			_status("Bir kart seç")
		"autoline":
			if _sub == 0:
				_status("L'ye bas: otomatik yarış çizgisini aç")
				if _player.auto_line_enabled:
					_sub = 1
					_counter = 0.0
			elif _sub == 1:
				_counter += dt
				_set_progress(_counter / 3.0)
				_status("Araç kendi sürüyor… %.0f sn" % maxf(3.0 - _counter, 0.0))
				if _counter >= 3.0:
					_sub = 2
			else:
				_status("Şimdi L ile kapat")
				if not _player.auto_line_enabled:
					_pass("Otomatik çizgiyi istediğin zaman L ile açıp kapatabilirsin.")


func _on_card_chosen(_card: Dictionary) -> void:
	if _state == "running" and String(_lesson.get("id", "")) == "card":
		_pass("Kartın aktif! Süresi bitene kadar güç verir.")


func _on_player_overtake(_car: F1Car, _target: F1Car) -> void:
	pass


# ==============================================================================
# BAŞARI / BAŞARISIZLIK / GERİ SARMA
# ==============================================================================
func _pass(message: String) -> void:
	if _state != "running":
		return
	_state = "passed"
	_passed_timer = 1.6
	_clear_markers()
	_set_progress(1.0)
	_status("✓ TAMAMLANDI")
	AudioManager.play_ui_reward()
	_rm.tutorial_flash("✓ " + (message if not message.is_empty() else "TAMAM"), GREEN, 1.4)
	UiFx.pulse(_panel, 1.04, 0.3)


func _fail(reason: String) -> void:
	if _state != "running":
		return
	_state = "rewinding"
	print("[Öğretici] %s başarısız: %s — geri sarılıyor" % [String(_lesson.get("id", "")), reason])
	_fails += 1
	AudioManager.play_contact_thud()
	_rm.tutorial_flash(reason.to_upper(), RED, 1.4)
	get_tree().paused = true
	_fade.visible = true
	_fade.color.a = 0.0
	var rewind_label: Label = _fade.get_child(0) as Label
	rewind_label.text = "⟲  GERİ SARILIYOR\n%s" % reason
	var tween: Tween = create_tween()
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_interval(0.5)
	tween.tween_property(_fade, "color:a", 0.88, 0.35)
	tween.tween_callback(_do_rewind)
	tween.tween_interval(0.55)
	tween.tween_property(_fade, "color:a", 0.0, 0.35)
	tween.tween_callback(func() -> void:
		_fade.visible = false
		get_tree().paused = false
		_rm.tutorial_flash("TEKRAR DENE", GOLD, 1.0))


func _do_rewind() -> void:
	_clear_markers()
	_player.restore_state(_checkpoint["player"])
	if _checkpoint.has("helper") and _helper != null:
		_helper.set_tutorial_parked(false)
		_helper.restore_state(_checkpoint["helper"])
	_rm.camera.snap()
	_begin_lesson(false)
	if _fails >= 3 and not String(_lesson.get("hint", "")).is_empty():
		_hint_label.text = "İPUCU: " + String(_lesson["hint"])
		_hint_label.visible = true


# ==============================================================================
# YARDIMCI ARAÇ (trafik dersleri)
# ==============================================================================
func _place_helper(gap: float) -> void:
	if _helper == null:
		return
	var track_length: float = _spline.get_total_length()
	var total: float = _player.total_distance + gap
	_helper.set_tutorial_parked(false)
	_helper.race_started = true
	_helper.restore_state({
		"distance_on_track": _spline.wrap_distance(_player.distance_on_track + gap),
		"total_distance": total,
		"current_lap": int(floor(total / track_length)) + 1,
		"current_lap_time": _player.current_lap_time,
		"lateral_pos": clampf(_player.lateral_pos, -0.6, 0.6),
		"current_speed": _player.current_speed * 0.9,
		"race_clock": _player.race_clock,
		"overtakes_made": 0,
	})
	if _helper.ai_driver != null:
		_helper.ai_driver.follow_line_only = true
		_helper.ai_driver.defend_tendency = 0.0
		_helper.ai_driver.aggression = 0.25
	# Yardımcı araç belirgin şekilde yavaş: oyuncu yetişebilsin.
	_helper.pace_multiplier = 0.88
	_checkpoint["helper"] = _helper.capture_state()


func _park_helper() -> void:
	if _helper != null and not _helper.tutorial_parked:
		_helper.set_tutorial_parked(true)


# ==============================================================================
# PİST ANALİZİ
# ==============================================================================
## İleri mesafe (0..pist uzunluğu): from → to.
func _ahead(from_d: float, to_d: float) -> float:
	return _spline.wrap_distance(to_d - from_d)


## Ders başlangıç noktasından hedef mesafeye ileri mesafe.
func _ahead_from_checkpoint(to_d: float) -> float:
	return _ahead(float(_checkpoint["player"]["distance_on_track"]), to_d)


## d'den sonraki ilk viraj: {start, apex, end} (pist mesafesi, sarılmış).
func _find_next_corner(from_d: float) -> Dictionary:
	var step: float = 5.0
	var d: float = from_d
	var limit: float = _spline.get_total_length()
	var travelled: float = 0.0
	while travelled < limit and absf(_spline.get_signed_kappa_at(d)) < CORNER_START_KAPPA:
		d = _spline.wrap_distance(d + step)
		travelled += step
	var start: float = d
	var apex: float = d
	var best: float = 0.0
	var calm: float = 0.0
	var span: float = 0.0
	while span < 700.0:
		var k: float = absf(_spline.get_signed_kappa_at(d))
		if k > best:
			best = k
			apex = d
		if k < CORNER_END_KAPPA:
			calm += step
			if calm >= 30.0:
				break
		else:
			calm = 0.0
		d = _spline.wrap_distance(d + step)
		span += step
	return {"start": start, "apex": apex, "end": _spline.wrap_distance(d - calm)}


## d'den sonra kerb bulunan ilk ≥ 35 m'lik bölüm: {start, end, side, lat}. Viraj içinde önce dış, sonra iç kenar.
## lat: kerb bandının ortası (asfalt sınırı 1.0 + kerb genişliğinin yarısı).
func _find_kerb_segment(from_d: float) -> Dictionary:
	var corner_from: float = from_d
	for _attempt: int in range(4):
		var corner: Dictionary = _find_next_corner(corner_from)
		var outside: float = -signf(_spline.get_signed_kappa_at(float(corner["apex"])))
		if outside == 0.0:
			outside = 1.0
		for side: float in [outside, -outside]:
			var run_start: float = -1.0
			var run: float = 0.0
			var s: float = -40.0
			var span: float = _ahead(float(corner["start"]), float(corner["end"])) + 80.0
			while s <= span:
				var d: float = _spline.wrap_distance(float(corner["start"]) + s)
				var width: float = _spline.get_kerb_width_at(d, side)
				if width > 0.02:
					if run_start < 0.0:
						run_start = d
					run += 5.0
					if run >= 35.0:
						return {"start": run_start, "end": _spline.wrap_distance(run_start + minf(run + 15.0, 60.0)),
							"side": side, "lat": side * (1.0 + width * 0.3)}
				else:
					run_start = -1.0
					run = 0.0
				s += 5.0
		corner_from = _spline.wrap_distance(float(corner["end"]) + 30.0)
	# Kerb bulunamadı (çok nadir): son virajın dış kenarı.
	var fallback: Dictionary = _find_next_corner(from_d)
	return {"start": fallback["apex"], "end": _spline.wrap_distance(float(fallback["apex"]) + 50.0), "side": 1.0, "lat": 1.05}


## d'den sonraki en az length uzunluğundaki düzlüğün başı (bulunamazsa d).
func _find_straight(from_d: float, length: float) -> float:
	var step: float = 5.0
	var d: float = from_d
	var run_start: float = d
	var run: float = 0.0
	var travelled: float = 0.0
	while travelled < _spline.get_total_length():
		if absf(_spline.get_signed_kappa_at(d)) < STRAIGHT_KAPPA:
			if run <= 0.0:
				run_start = d
			run += step
			if run >= length:
				return run_start
		else:
			run = 0.0
		d = _spline.wrap_distance(d + step)
		travelled += step
	return from_d


# ==============================================================================
# 3B İŞARETLER
# ==============================================================================
func _marker_material(color: Color) -> StandardMaterial3D:
	var key: String = color.to_html()
	if _marker_mats.has(key):
		return _marker_mats[key]
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(color.r, color.g, color.b, 0.9)
	mat.emission_enabled = true
	mat.emission = color
	mat.no_depth_test = false
	_marker_mats[key] = mat
	return mat


## Yeşil / mavi şerit: start→end arasında lateral konumda yere yakın parlak bloklar.
func _draw_zone(start: float, end: float, lat: float, color: Color, width_norm: float = 0.26) -> void:
	var length: float = _ahead(start, end)
	var mat: StandardMaterial3D = _marker_material(color)
	var usable: float = _player.get_usable_half_width()
	var s: float = 0.0
	while s <= length:
		var d: float = _spline.wrap_distance(start + s)
		var block: MeshInstance3D = MeshInstance3D.new()
		var mesh: BoxMesh = BoxMesh.new()
		mesh.size = Vector3(maxf(width_norm * usable * 2.0, 1.2), 0.14, 4.6)
		block.mesh = mesh
		block.material_override = mat
		block.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var pos: Vector3 = _spline.get_world_position_free(d, lat, TrackSpline.CAR_TRACK_MARGIN)
		var forward: Vector3 = _spline.get_forward_at(d)
		_markers.add_child(block)
		block.global_transform = Transform3D(Basis.looking_at(forward, Vector3.UP), pos + Vector3(0, 0.09, 0))
		s += 7.0
	# Başlangıçta dikey ok direği (uzaktan görünsün).
	var post: MeshInstance3D = MeshInstance3D.new()
	var post_mesh: BoxMesh = BoxMesh.new()
	post_mesh.size = Vector3(0.35, 3.2, 0.35)
	post.mesh = post_mesh
	post.material_override = mat
	_markers.add_child(post)
	post.global_position = _spline.get_world_position_free(start, lat, TrackSpline.CAR_TRACK_MARGIN) + Vector3(0, 1.6, 0)


## Yarış çizgisi: sarı noktalar (RacingLine, tam genişlik).
func _draw_racing_line(start: float, end: float) -> void:
	var line: RacingLine = RacingLine.get_for(_spline)
	var mat: StandardMaterial3D = _marker_material(GOLD)
	var sphere: SphereMesh = SphereMesh.new()
	sphere.radius = 0.42
	sphere.height = 0.84
	var length: float = _ahead(start, end)
	var s: float = 0.0
	while s <= length:
		var d: float = _spline.wrap_distance(start + s)
		var dot: MeshInstance3D = MeshInstance3D.new()
		dot.mesh = sphere
		dot.material_override = mat
		dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_markers.add_child(dot)
		dot.global_position = _spline.get_world_position_free(d, line.get_lat_at(d), TrackSpline.CAR_TRACK_MARGIN) + Vector3(0, 0.35, 0)
		s += 6.0


func _animate_markers() -> void:
	if _marker_mats.is_empty():
		return
	var pulse: float = 0.82 + sin(_t * 5.0) * 0.16
	for mat: Variant in _marker_mats.values():
		(mat as StandardMaterial3D).albedo_color.a = pulse


func _clear_markers() -> void:
	if _markers == null:
		return
	for child: Node in _markers.get_children():
		child.queue_free()


# ==============================================================================
# ARAYÜZ
# ==============================================================================
func _build_ui() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 9
	_rm.add_child(_layer)
	_panel = PanelContainer.new()
	var style: StyleBoxFlat = GameTheme.make_style(Color(0.06, 0.07, 0.09, 0.92), 6, GameTheme.COLOR_ACCENT, 0, 20, 12)
	style.border_width_left = 5
	style.shadow_color = Color(0, 0, 0, 0.5)
	style.shadow_size = 12
	_panel.add_theme_stylebox_override("panel", style)
	_panel.set_anchor(SIDE_LEFT, 0.5)
	_panel.set_anchor(SIDE_RIGHT, 0.5)
	_panel.offset_left = -300.0
	_panel.offset_right = 300.0
	_panel.offset_top = 108.0
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.visible = false
	_layer.add_child(_panel)
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	_panel.add_child(vbox)
	var head: HBoxContainer = HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	_step_label = UiKit.make_label("", 12, GameTheme.COLOR_ACCENT, true)
	_step_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_step_label)
	_title_label = UiKit.make_label("", 22, Color.WHITE, true)
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title_label)
	_keys_box = HBoxContainer.new()
	_keys_box.add_theme_constant_override("separation", 4)
	head.add_child(_keys_box)
	vbox.add_child(head)
	_text_label = UiKit.make_label("", 15, GameTheme.COLOR_TEXT)
	_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text_label.custom_minimum_size = Vector2(560, 0)
	vbox.add_child(_text_label)
	var status_row: HBoxContainer = HBoxContainer.new()
	status_row.add_theme_constant_override("separation", 10)
	_status_label = UiKit.make_label("", 13, GOLD, true)
	_status_label.custom_minimum_size = Vector2(300, 0)
	status_row.add_child(_status_label)
	_progress = ProgressBar.new()
	_progress.show_percentage = false
	_progress.max_value = 1.0
	_progress.custom_minimum_size = Vector2(0, 8)
	_progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_progress.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_progress.add_theme_stylebox_override("background", GameTheme.make_style(Color(1, 1, 1, 0.08), 3, Color(0, 0, 0, 0), 0, 0, 0))
	_progress.add_theme_stylebox_override("fill", GameTheme.make_style(GREEN, 3, Color(0, 0, 0, 0), 0, 0, 0))
	status_row.add_child(_progress)
	vbox.add_child(status_row)
	_hint_label = UiKit.make_label("", 13, BLUE, true)
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_label.custom_minimum_size = Vector2(560, 0)
	_hint_label.visible = false
	vbox.add_child(_hint_label)

	_top_layer = CanvasLayer.new()
	_top_layer.layer = 14
	_rm.add_child(_top_layer)
	_fade = ColorRect.new()
	_fade.color = Color(0.02, 0.02, 0.03, 0.0)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_STOP
	_fade.visible = false
	_top_layer.add_child(_fade)
	var rewind: Label = UiKit.make_label("", 34, Color.WHITE, true)
	rewind.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rewind.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	rewind.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.add_child(rewind)


func _show_lesson_panel() -> void:
	_panel.visible = String(_lesson["id"]) != "gp"
	_step_label.text = "DERS %d / %d" % [_index + 1, LESSONS.size()]
	_title_label.text = String(_lesson["title"])
	_text_label.text = String(_lesson["text"])
	_hint_label.visible = false
	_status_label.text = ""
	_progress.value = 0.0
	for child: Node in _keys_box.get_children():
		child.queue_free()
	var keys: String = String(_lesson.get("keys", ""))
	if not keys.is_empty():
		for key: String in keys.split("/"):
			_keys_box.add_child(_make_keycap(key.strip_edges()))
	UiFx.enter(_panel, 0.0, 0.25)


func _make_keycap(text: String) -> Control:
	var cap: PanelContainer = PanelContainer.new()
	var style: StyleBoxFlat = GameTheme.make_style(Color(0.2, 0.22, 0.28), 4, Color(0.5, 0.53, 0.6), 1, 10, 3)
	style.border_width_bottom = 3
	cap.add_theme_stylebox_override("panel", style)
	cap.add_child(UiKit.make_label(text, 16, Color.WHITE, true))
	return cap


func _status(text: String) -> void:
	_status_label.text = text


func _set_progress(value: float) -> void:
	_progress.value = clampf(value, 0.0, 1.0)


## Ortada büyük kart (karşılama / GP bilgisi / bitiş). Oyun duraklatılır.
func _open_modal(title: String, subtitle: String, lines: Array, buttons: Array) -> void:
	_close_modal()
	get_tree().paused = true
	var root: Control = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.process_mode = Node.PROCESS_MODE_ALWAYS
	_top_layer.add_child(root)
	_modal = root
	var shade: ColorRect = ColorRect.new()
	shade.color = Color(0, 0, 0, 0.6)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(shade)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var card: PanelContainer = PanelContainer.new()
	card.custom_minimum_size = Vector2(640, 0)
	var style: StyleBoxFlat = GameTheme.make_style(Color(0.07, 0.08, 0.10, 0.98), 6, GameTheme.COLOR_ACCENT, 0, 32, 24)
	style.border_width_top = 5
	style.shadow_color = Color(0, 0, 0, 0.6)
	style.shadow_size = 24
	card.add_theme_stylebox_override("panel", style)
	center.add_child(card)
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	card.add_child(vbox)
	vbox.add_child(UiKit.make_label(subtitle, 14, GameTheme.COLOR_ACCENT, true))
	vbox.add_child(UiKit.make_label(title, 36, Color.WHITE, true))
	for line: Variant in lines:
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var entry: Array = line
		var glyph: IconGlyph = IconGlyph.new(String(entry[0]), GOLD, 26.0)
		glyph.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(glyph)
		var text: Label = UiKit.make_label(String(entry[1]), 16, GameTheme.COLOR_TEXT)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		vbox.add_child(row)
	var button_row: HBoxContainer = HBoxContainer.new()
	button_row.alignment = BoxContainer.ALIGNMENT_END
	button_row.add_theme_constant_override("separation", 10)
	for entry: Variant in buttons:
		var spec: Array = entry
		var button: Button = UiKit.make_button(String(spec[0]), spec[1], bool(spec[2]), 17 if bool(spec[2]) else 15, 50.0 if bool(spec[2]) else 44.0)
		button.custom_minimum_size.x = 200.0 if bool(spec[2]) else 150.0
		button_row.add_child(button)
	vbox.add_child(button_row)
	UiFx.enter(card, 0.0, 0.3)


func _close_modal() -> void:
	if _modal != null and is_instance_valid(_modal):
		_modal.queue_free()
	_modal = null


func _unhandled_input(event: InputEvent) -> void:
	if _modal == null or not is_instance_valid(_modal):
		return
	var pad_accept: bool = event is InputEventJoypadButton and event.is_action_pressed("ui_accept") and not event.is_echo()
	if pad_accept or (event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo):
		var key: int = KEY_ENTER if pad_accept else (event as InputEventKey).keycode
		if key == KEY_ENTER or key == KEY_KP_ENTER or key == KEY_SPACE:
			get_viewport().set_input_as_handled()
			if _state == "welcome":
				_start_from_welcome()
			elif _state == "modal":
				_continue_from_gp()


func _show_welcome() -> void:
	_state = "welcome"
	_open_modal("SÜRÜŞÜ ÖĞREN", "ÖĞRETİCİ  •  RED BULL RING", [
		["race", "Gerçek bir yarışın içinde %d kısa ders: direksiyon, yarış çizgisi, kerb, savrulma, hava koridoru, sollama, kartlar." % LESSONS.size()],
		["target", "Her dersin görevi üstteki panelde yazar. Başaramazsan araç dersin başına GERİ SARILIR, tekrar denersin."],
		["coin", "İlk kez bitirince ödül: +%d Para, +%d Elmas." % [GameState.TUTORIAL_REWARD_COINS, GameState.TUTORIAL_REWARD_DIAMONDS]],
	], [
		["Çık", func() -> void: _exit_to_menu(), false],
		["BAŞLA  ▶", func() -> void: _start_from_welcome(), true],
	])


func _start_from_welcome() -> void:
	if _state != "welcome":
		return
	_close_modal()
	get_tree().paused = false
	_rm.tutorial_begin_lights()
	_next_lesson()


func _show_gp_modal() -> void:
	_state = "modal"
	_panel.visible = false
	_open_modal("GERÇEK GP", "DERS %d / %d  •  BİLGİ" % [_index + 1, LESSONS.size()], [
		["race", "Gerçek GP 40–60 tur ve 22 araçtır; ödülleri normal yarışların 4–6 katıdır."],
		["garage", "Lastikler aşınır: Yumuşak hızlı ama çabuk biter, Sert yavaş ama uzun dayanır. En az iki farklı hamur kullanmalısın."],
		["settings", "P tuşuyla pit stop iste: araç pit yoluna girer, lastik değişir (birkaç saniye kaybettirir)."],
		["leagues", "Bayraklar: SARI → o sektörde yavaşla; GÜVENLİK ARACI → konvoyda bekle; KIRMIZI → yarış durur."],
	], [
		["DEVAM  ▶", func() -> void: _continue_from_gp(), true],
	])


func _continue_from_gp() -> void:
	if _state != "modal":
		return
	_close_modal()
	get_tree().paused = false
	_state = "running"
	_pass("Hazırsın!")


func _finish() -> void:
	_state = "done"
	_panel.visible = false
	_park_helper()
	GameState.set_auto_racing_line(_original_auto_line)
	_rm.tutorial_lock_auto_line = false
	var rewarded: bool = GameState.complete_tutorial()
	var lines: Array = [
		["star", "Tüm dersleri tamamladın: direksiyon, yarış çizgisi, kerb, savrulma, yavaşlama, hava koridoru, sollama, kartlar ve otomatik çizgi."],
	]
	if rewarded:
		lines.append(["coin", "Ödül hesabına eklendi: +%d Para, +%d Elmas." % [GameState.TUTORIAL_REWARD_COINS, GameState.TUTORIAL_REWARD_DIAMONDS]])
	lines.append(["race", "Sıradaki adım: Kariyer Aşama 1 — İlk Start. Hedef: ilk 4'te bitir."])
	_open_modal("ÖĞRETİCİ TAMAMLANDI!", "TEBRİKLER", lines, [
		["Ana Menü", func() -> void: _exit_to_menu(), false],
		["İLK KARİYER YARIŞI  ▶", func() -> void:
			get_tree().paused = false
			GameState.launch_race(GameState.make_career_race_config(GameState.career_stage)), true],
	])


func _exit_to_menu() -> void:
	GameState.set_auto_racing_line(_original_auto_line)
	GameState.mission_progress_enabled = true
	get_tree().paused = false
	get_tree().change_scene_to_file(RaceManager.MAIN_MENU_SCENE)


## Test / geliştirici: mevcut dersi başarılı say.
func debug_pass_current() -> void:
	_pass("")


func get_lesson_id() -> String:
	return String(_lesson.get("id", _state))


func get_state() -> String:
	return _state


## Öğretici kartı açıkken / geri sarılırken ESC duraklatma menüsü açılmaz.
func is_blocking_pause() -> bool:
	return (_modal != null and is_instance_valid(_modal)) or _state == "rewinding"
