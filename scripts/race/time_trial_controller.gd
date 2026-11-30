class_name TimeTrialController
extends Node
## F1 AutoRace PC — Zamana karşı modu (race_type "time_trial"), RaceManager'ın çocuğu.
##
## • Pistte tek araç (oyuncu), sınırsız tur; oyuncu duraklatma menüsünden çıkar. Ödül / görev / kart yok.
## • Her tur kaydedilir (GhostData, 30 Hz). Geçerli tur pistteki rekoru kırarsa rekor (GameState.time_trial_records)
##   ve hayalet dosyası (user://ghosts/<pist>.json) güncellenir; sonraki turdan itibaren yeni hayalet oynar.
## • Tur 1 ÇIKIŞ TURU (duran kalkış): süre sayılmaz, hayalet / fark gösterilmez; zamanlı turlar çizgiden
##   hızlı geçişle başlar (hayaletle adil karşılaştırma). Çime çıkılan tur GEÇERSİZ (rekor sayılmaz).
## • HUD: REKOR / SON TUR / canlı FARK (hayaletle aynı mesafede zaman farkı; yeşil önde, kırmızı geride).
## Fizik sırası: RaceManager._physics_process araçları adımlar, bu düğüm (çocuk) sonra örnek alır.

const DELTA_UPDATE_INTERVAL: float = 0.1
const COLOR_AHEAD: Color = Color(0.3, 0.95, 0.45)
const COLOR_BEHIND: Color = Color(1.0, 0.35, 0.3)
const COLOR_RECORD: Color = Color(0.75, 0.35, 1.0)

var race: Node = null
var player: F1Car = null
var spline: TrackSpline = null
var track_id: String = ""

var ghost: GhostData = null
var ghost_car: GhostCar = null
var laps_done: int = 0
var last_lap_time: float = 0.0
var session_best: float = 0.0

var _recording: GhostData = GhostData.new()
var _lap_invalid: bool = false
var _tick: int = 0
var _delta_timer: float = 0.0

var _layer: CanvasLayer
var _record_label: Label
var _last_label: Label
var _delta_label: Label
var _status_label: Label


func setup(race_manager: Node, player_car: F1Car, track_spline: TrackSpline, id: String) -> void:
	race = race_manager
	player = player_car
	spline = track_spline
	track_id = id


func _ready() -> void:
	process_physics_priority = 10
	ghost = GhostData.load_for_track(track_id, spline.get_total_length())
	ghost_car = GhostCar.new()
	ghost_car.name = "GhostCar"
	race.add_child(ghost_car)
	ghost_car.set_ghost(ghost)
	ghost_car.visible = false
	_start_recording()
	player.lap_completed.connect(_on_lap_completed)
	player.track_limits_exceeded.connect(_on_track_limits)
	_build_hud()
	_refresh_labels()
	# Kart paneli bu modda anlamsız (kart yok).
	var skills: Control = race.get("_skills_panel")
	if skills != null:
		skills.visible = false


# ==============================================================================
# KAYIT
# ==============================================================================
func _start_recording() -> void:
	_recording = GhostData.new()
	_recording.track_id = track_id
	_recording.track_length = spline.get_total_length()
	_recording.driver_id = String(GameState.get_active_driver_data().get("id", ""))
	_lap_invalid = false
	_tick = 0


func _lap_distance() -> float:
	return player.total_distance - float(player.current_lap - 1) * spline.get_total_length()


func _physics_process(_delta: float) -> void:
	if player == null or not player.race_started or player.has_finished or get_tree().paused:
		return
	_tick += 1
	if _tick % GhostData.SAMPLE_EVERY != 1 and _recording.sample_count() > 0:
		return
	var xf: Transform3D = player.get_physics_transform()
	var euler: Vector3 = xf.basis.get_euler()
	var body: float = player.visual_attitude_yaw + player.oversteer.slip
	_recording.add_sample(player.current_lap_time, _lap_distance(), xf.origin, euler.y, euler.x, body)


func _on_track_limits(_car: F1Car, _distance: float, _side: int) -> void:
	if _lap_invalid or _is_out_lap():
		return
	_lap_invalid = true
	_status_label.text = "TUR GEÇERSİZ  •  PİST DIŞI"
	_status_label.add_theme_color_override("font_color", COLOR_BEHIND)
	AudioManager.play_ui_click()


func _is_out_lap() -> bool:
	return player.current_lap <= 1


func _on_lap_completed(_car: F1Car, completed_lap: int, lap_time: float) -> void:
	laps_done += 1
	var flash_box: Control = race.get("_flash_box")
	if completed_lap <= 1:
		# Çıkış turu bitti: zamanlı turlar başlıyor.
		UiKit.flash_message(flash_box, "ZAMANLI TUR BAŞLADI", COLOR_RECORD, 1.2)
		_start_recording()
		_refresh_labels()
		return
	last_lap_time = lap_time
	if _lap_invalid:
		UiKit.flash_message(flash_box, "GEÇERSİZ TUR  %s" % UiKit.format_lap_time(lap_time), COLOR_BEHIND, 1.4)
	else:
		if session_best <= 0.0 or lap_time < session_best:
			session_best = lap_time
		var previous: float = GameState.get_time_trial_best(track_id)
		# Son örnek: tam tur bitişi (hayaletin sonu boşta kalmasın).
		_recording.lap_time = lap_time
		if GameState.submit_time_trial_lap(track_id, lap_time):
			if _recording.save_to_file():
				ghost = _recording
				ghost_car.set_ghost(ghost)
			var gain: String = "" if previous <= 0.0 else "  (-%.3f)" % (previous - lap_time)
			UiKit.flash_message(flash_box, "YENİ REKOR!  %s%s" % [UiKit.format_lap_time(lap_time), gain], COLOR_RECORD, 2.0)
			AudioManager.play_ui_reward()
		elif previous > 0.0:
			UiKit.flash_message(flash_box, "%s  •  REKORA +%.3f" % [UiKit.format_lap_time(lap_time), lap_time - previous], UiKit.COLOR_TEXT, 1.4)
	_start_recording()
	_refresh_labels()


# ==============================================================================
# HAYALET + HUD
# ==============================================================================
func _process(delta: float) -> void:
	if player == null:
		return
	var show_ghost: bool = player.race_started and ghost != null and not _is_out_lap()
	if show_ghost:
		ghost_car.show_at(player.current_lap_time, delta, player.global_position)
	else:
		ghost_car.visible = false
	_delta_timer -= delta
	if _delta_timer > 0.0:
		return
	_delta_timer = DELTA_UPDATE_INTERVAL
	_update_delta()


func _update_delta() -> void:
	if ghost == null or not player.race_started or _is_out_lap():
		_delta_label.text = "FARK  —"
		_delta_label.add_theme_color_override("font_color", UiKit.COLOR_TEXT_DIM)
		return
	var ghost_time: float = ghost.time_at_distance(_lap_distance())
	if ghost_time < 0.0:
		_delta_label.text = "FARK  —"
		_delta_label.add_theme_color_override("font_color", UiKit.COLOR_TEXT_DIM)
		return
	var diff: float = player.current_lap_time - ghost_time
	_delta_label.text = "FARK  %s%.2f" % ["+" if diff >= 0.0 else "−", absf(diff)]
	_delta_label.add_theme_color_override("font_color", COLOR_BEHIND if diff > 0.0 else COLOR_AHEAD)


func _refresh_labels() -> void:
	if _is_out_lap():
		_status_label.text = "ÇIKIŞ TURU  •  SÜRE TUTULMUYOR"
		_status_label.add_theme_color_override("font_color", UiKit.COLOR_TEXT_DIM)
	var best: float = GameState.get_time_trial_best(track_id)
	_record_label.text = "REKOR  %s" % (UiKit.format_lap_time(best) if best > 0.0 else "—")
	_last_label.text = "SON TUR  %s" % (UiKit.format_lap_time(last_lap_time) if last_lap_time > 0.0 else "—")
	if _is_out_lap():
		pass
	elif ghost != null:
		_status_label.text = "HAYALET: REKOR TURUN"
		_status_label.add_theme_color_override("font_color", GhostCar.GHOST_COLOR)
	else:
		_status_label.text = "İLK GEÇERLİ TURUN HAYALET OLUR"
		_status_label.add_theme_color_override("font_color", UiKit.COLOR_TEXT_DIM)


func _build_hud() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 5
	add_child(_layer)
	var panel: PanelContainer = UiKit.make_panel(UiKit.COLOR_PANEL, 8, 14, 10)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.set_anchor(SIDE_TOP, 0.40)
	panel.set_anchor(SIDE_BOTTOM, 0.40)
	panel.offset_left = 14.0
	panel.custom_minimum_size = Vector2(230.0, 0.0)
	_layer.add_child(panel)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)
	box.add_child(UiKit.make_label("ZAMANA KARŞI", 13, COLOR_RECORD, true))
	_record_label = UiKit.make_label("", 16, UiKit.COLOR_TEXT, true)
	box.add_child(_record_label)
	_last_label = UiKit.make_label("", 14, UiKit.COLOR_TEXT_DIM, true)
	box.add_child(_last_label)
	_delta_label = UiKit.make_label("FARK  —", 22, UiKit.COLOR_TEXT_DIM, true)
	box.add_child(_delta_label)
	_status_label = UiKit.make_label("", 11, UiKit.COLOR_TEXT_DIM, true)
	box.add_child(_status_label)
