class_name RaceManager
extends Node3D
## F1 AutoRace PC — Ana yarış sahnesi yöneticisi (Aşama 4 + Aşama 5 yetenek kartları).
##
## Akış: KURULUM -> 5 IŞIK START -> YARIŞ -> BİTİŞ (sonuç ekranı).
## Aşama 5 kart akışı:
##   • Normal yarış: her turda pistin her kart kapısında (card_gate_ratios) bir kez seçim açılır.
##   • Gerçek GP: yalnızca 5., 10., 15. ... turlarda ilk kapıda açılır; diğer turlarda
##     3D kapı kemerleri gizlidir.
##   • kart-surerken: seçim sırasında yarış DURMAZ (online'a hazırlık). Altta kompakt şerit açılır,
##     CARD_DECISION_SECONDS içinde seçilmezse en yüksek nadirlik otomatik alınır. Seçim / yenileme /
##     otomatik seçim bir "kart kararı" olayıdır (submit_card_decision) ve bir sonraki fizik tick'inde
##     uygulanır. Teklif tohumludur (race_seed + araç + tur + kapı + yenileme). Yalnız öğretici dondurur.
## Sonraki aşamaların bağlanma noktaları:
##   • Aşama 12–13 pit / bayraklar: race_state ve _process içindeki güncelleme sırası.
##   • Görevler / ödüller: race_finished sinyali (sonuç tablosu ile).
##
## Duraklatma: get_tree().paused = true. Yönetici PROCESS_MODE_ALWAYS'tir ve simülasyonu
## duraklatılmışken kendisi durdurur; böylece duraklatma, kart ve sonuç panelleri çalışmaya devam eder.

signal race_started_signal()
signal race_lap_completed(car: F1Car, completed_lap: int, lap_time: float)
signal race_finished(results: Array[Dictionary])
signal card_gate_reached(gate_index: int, lap: int)
signal card_chosen(card: Dictionary)

enum RaceState { SETUP, LIGHTS, RACING, FINISHED }

const MAIN_MENU_SCENE: String = "res://scenes/main.tscn"
const DEFAULT_CAR_COUNT: int = 8
const DEFAULT_LAPS: int = 5
const LIGHTS_INITIAL_DELAY: float = 1.2
const LIGHT_INTERVAL: float = 0.7
const LIGHTS_OUT_MIN: float = 0.4
const LIGHTS_OUT_MAX: float = 1.0
const TOWER_UPDATE_INTERVAL: float = 0.1
const MINIMAP_UPDATE_INTERVAL: float = 1.0 / 30.0
const TOWER_COMPACT_TOP: int = 3
const TOWER_COMPACT_WINDOW: int = 6
const RESULTS_DELAY: float = 2.0
const DEFAULT_GP_CARD_INTERVAL: int = 5
const CARD_CHOICE_COUNT: int = 3
## Sürerken kart seçimi süresi (sn); dolunca en yüksek nadirlik otomatik alınır.
const CARD_DECISION_SECONDS: float = 8.0
const SKILL_BADGE_LIMIT: int = 8
const TIMED_ROW_POOL: int = 4

const PODIUM_COLORS: Array[Color] = [Color(1.0, 0.82, 0.2), Color(0.80, 0.82, 0.86), Color(0.80, 0.52, 0.28)]

var race_state: int = RaceState.SETUP
var race_config: Dictionary = {}
var track_data: Dictionary = {}
var spline: TrackSpline = null
var builder: TrackBuilder3D = null
var cars: Array[F1Car] = []
var standings: Array[F1Car] = []
var player: F1Car = null
var camera: ChaseCamera = null
var total_laps: int = DEFAULT_LAPS
var race_time: float = 0.0

var _original_config: Dictionary = {}
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _lights_timer: float = 0.0
var _lights_lit: int = 0
var _lights_out_delay: float = 0.7
var _fastest_lap: float = 0.0
var _fastest_lap_car: F1Car = null
var _results: Array[Dictionary] = []
var _tower_timer: float = 0.0
var _minimap_timer: float = 0.0

# Yetenek kartları (Aşama 5)
var card_manager: CardEffectManager = null
var remaining_rerolls: int = 0
var triggered_gates_this_lap: Array[int] = []
var _is_gp: bool = false
var _gp_card_interval: int = DEFAULT_GP_CARD_INTERVAL
var _gate_ratios: Array[float] = []
var _prev_player_ratio: float = 0.0
var _card_selection_open: bool = false
var _current_choices: Array[Dictionary] = []
## Açık oyuncu teklifi: {lap, gate, rerolls, deadline_tick, freeze}. Boşsa teklif yok.
var _card_offer: Dictionary = {}
## Kuyruktaki kart kararları (bir sonraki fizik tick'inde uygulanır). Online'da ağdan gelenler de buraya.
var _pending_card_decisions: Array[Dictionary] = []
## Yarış tohumu (kart teklifleri). race_config["race_seed"] verilirse o kullanılır (online: sunucu belirler).
var race_seed: int = 0
## Fizik tick sayacı (duraklatma / kırmızı bayrakta artmaz).
var sim_tick: int = 0

# --- ONLINE (NetSession, race_type "online") ---
var online_mode: bool = false
var _online_grid: Array = []
## Durum paketi her NET_SEND_EVERY fizik tick'inde (60 Hz / 2 = 30 Hz).
const NET_SEND_EVERY: int = 2
var _net_lights_out_received: bool = false
var _current_lap_info: String = ""
var _card_overlay: CardSelectionOverlay
var _skills_panel: PanelContainer
var _gp_card_label: Label
var _card_count_label: Label
var _card_badges_row: HBoxContainer
var _card_empty_hint: Label
var _timed_rows: Array[Dictionary] = []
var _shown_card_count: int = -1

# HUD
var _hud_root: Control
var _position_label: Label
var _position_total_label: Label
var _lap_label: Label
var _lap_timer_label: Label
var _tower_rows: Array[Dictionary] = []
var _tower_separator: Control
var _track_info_label: Label
# Pilot (Aşama 7)
var _driver_data: Dictionary = {}
# Yarış sonu ödülleri (Aşama 8) — yalnızca 1 kez hesaplanır.
var rewards_claimed: bool = false
var _rewards: Dictionary = {}
# Aşama 10: bu yarışta tamamlanan görevler.
var completed_missions_this_race: Array[Dictionary] = []
# Aşama 11: kariyer / lig seçenekleri ve yarış sonu ilerleme özeti.
var _grid_options: Dictionary = {}
var _career_stage_data: Dictionary = {}
var _progression: Dictionary = {}
# Aşama 12: GP lastik / pit arayüzü.
var _gp_layer: CanvasLayer
var _gp_overlay: GPPreRaceOverlay
## Oyun arayüzü: GP dışı yarışlarda start öncesi tanıtım kartı. skip_intro (testler / aynı pistte yeniden başlat).
var skip_intro: bool = false
var _intro_overlay: RaceIntroOverlay = null
## Öğretici modu (race_type "tutorial"): kart kapıları / ödül / görev ilerlemesi kapalı, TutorialDirector yönetir.
var tutorial_mode: bool = false
## Zamana karşı modu (race_type "time_trial"): tek araç, sınırsız tur, hayalet; TimeTrialController yönetir.
var time_trial_mode: bool = false
var time_trial: TimeTrialController = null
var _hint_label: Label = null
## Rakip kart kapıları: araç → önceki pist oranı / alınan "tur_kapı" anahtarları.
## Rakipler kart alsın mı (test / ayar için).
static var ai_cards_enabled: bool = true
var _ai_gate_prev: Dictionary = {}
var _ai_gates_taken: Dictionary = {}
## Aktif Yetenekler panelinde oyuncunun anlık kart etkileri (canlı değerler).
var _card_effect_label: Label = null
## Saklanan ERS şarjı göstergesi ("ERS HAZIR [Q] ×2").
var _ers_label: Label = null
## Öğretici: L (oto çizgi) ilgili derse kadar kilitli.
var tutorial_lock_auto_line: bool = false
var tutorial_director: Node = null
## Oyun tasarımı aracı: Araç Analizi paneli (F3).
var _analysis_panel: CarAnalysisPanel = null
## Oyun tasarımı aracı: otomatik pilotun tahmini yolu (F4).
var _path_view: PredictedPathView = null
var _gp_box: PanelContainer
var _tire_ring: PanelContainer
var _tire_ring_label: Label
var _tire_name_label: Label
var _tire_health_bar: ProgressBar
var _tire_health_fill: StyleBoxFlat
var _tire_info_label: Label
var _next_compound_buttons: Dictionary = {}
var _pit_button: Button
var _pit_plan_label: Label
var _pit_strip: PanelContainer
var _pit_strip_label: Label
var _pit_strip_bar: ProgressBar
var _pit_message_text: String = ""
var _pit_message_until: float = 0.0
# Aşama 13: yarış kontrol / bayraklar / kırmızı bayrak / kayıt / sezon.
var _race_control: RaceControlManager
var _safety_car: SafetyCar3D
var _red_flag_layer: CanvasLayer
var _red_flag_overlay: RedFlagOverlay
var _red_flag_active: bool = false
var _restart_lights: bool = false
var _flag_banner: PanelContainer
var _flag_banner_label: Label
var _flag_banner_style: StyleBoxFlat
var _flag_banner_until: float = 0.0
var _race_control_label: Label
var _resume_snapshot: Dictionary = {}
var _resume_countdown: float = -1.0
var _resume_label: Label
var _season_summary: Dictionary = {}
var _grid_entries: Array[Dictionary] = []
var _pause_save_button: Button
var _gp_box_signature: String = ""
# Aşama 14: HUD bileşeni + ses durumu.
var _race_hud: RaceHUD
var _was_in_contact: bool = false
var _contact_sound_cooldown: float = 0.0
## ses-efekt: görsel hız efekti, yarış sesi katmanları, pist kenarı referansları (fizikten ayrı düğümler).
var speed_fx: SpeedFX = null
var engine_audio: EngineAudio = null
var trackside_markers: TracksideMarkers = null
var _was_at_barrier: bool = false
var _barrier_sound_cooldown: float = 0.0
var _driver_passive_label: Label
var _driver_passive_tween: Tween
var _telemetry: CarTelemetryPanel
var _flash_box: VBoxContainer
## Otomatik yarış çizgisi durum etiketi (sağ alt; yalnızca L ile değişince güncellenir).
var _auto_line_label: Label
var _lights_panel: PanelContainer
var _light_bulbs: Array[Panel] = []
var _pause_panel: Control
var _results_panel: Control
var _style_row_normal: StyleBoxFlat
var _style_row_player: StyleBoxFlat
var _style_bulb_off: StyleBoxFlat
var _style_bulb_on: StyleBoxFlat


# ==============================================================================
# YAŞAM DÖNGÜSÜ
# ==============================================================================
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	_read_config()
	race_seed = int(race_config["race_seed"])
	# Savrulma (Adım 2): Ayarlar → Savrulma (Kapalı / Hafif / Gerçekçi), tüm araçlar için.
	CarOversteer.mode = int(GameState.display_settings.get("spin_mode", CarOversteer.Mode.LIGHT))

	builder = TrackBuilder3D.new()
	builder.name = "TrackBuilder"
	add_child(builder)
	spline = builder.build_track(track_data)
	if spline == null:
		push_error("RaceManager: pist oluşturulamadı.")
		return
	_gate_ratios = spline.get_card_gate_ratios()

	camera = ChaseCamera.new()
	add_child(camera)
	camera.make_current()

	# Yetenek kartı motoru ve VIP yenileme hakları (yarış başına).
	card_manager = CardEffectManager.new()
	remaining_rerolls = int(GameState.get_vip_bonuses().get("card_rerolls", 0))

	_create_grid()
	camera.set_target(player)
	_setup_effects()
	_build_hud()
	if time_trial_mode:
		time_trial = TimeTrialController.new()
		time_trial.name = "TimeTrial"
		time_trial.setup(self, player, spline, String(track_data.get("id", "")))
		add_child(time_trial)
	# Gamepad: yarış sürerken menü odağı kapalı; tuş ipuçları cihaza göre.
	PadInput.focus_blocker = self
	PadInput.device_changed.connect(_on_input_device_changed)
	EventBus.mission_completed.connect(_on_mission_completed)
	_update_card_gate_visibility()
	_update_standings()
	_refresh_tower()
	EventBus.dev_race_command_issued.connect(_on_dev_race_command)
	# Aşama 13: yarış kontrol + güvenlik aracı (yalnızca GP).
	if _is_gp:
		_setup_race_control()
	# Aşama 12: GP'de önce brifing + başlangıç lastiği seçimi, sonra 5 kırmızı ışık.
	# Aşama 13: kayıtlı yarışa devam ediliyorsa brifing yok; 3 sn geri sayım.
	if _is_gp and not _resume_snapshot.is_empty():
		_apply_resume_snapshot()
	elif _is_gp:
		_open_gp_briefing()
	elif tutorial_mode:
		_start_tutorial()
	elif online_mode:
		# Online: ışıkları host başlatır (herkes sahneyi yükleyince).
		NetSession.race_handler = self
		UiKit.flash_message(_flash_box, "DİĞER OYUNCULAR BEKLENİYOR…", UiKit.COLOR_TEXT, 3.0)
		NetSession.report_race_ready()
	elif skip_intro or bool(_original_config.get("skip_intro", false)):
		_begin_lights()
	else:
		_open_race_intro()
	print("[Yarış] %s • %d araç • %d tur • mod: %s • kart kapısı: %d • yenileme: %d" % [
		String(track_data.get("name", "")), cars.size(), total_laps, String(race_config.get("mode", "")), _gate_ratios.size(), remaining_rerolls])


func _process(delta: float) -> void:
	if spline == null or get_tree().paused or _red_flag_active:
		return
	var dt: float = minf(delta, 0.05)

	if race_state == RaceState.LIGHTS:
		_update_lights(dt)
	elif race_state == RaceState.RACING or race_state == RaceState.FINISHED:
		race_time += dt
	if _resume_countdown >= 0.0:
		_update_resume_countdown(dt)

	# Aşama 13: yarış kontrol (bayraklar / kazalar / güvenlik aracı).
	if _race_control != null and race_state == RaceState.RACING and not _red_flag_active:
		_handle_race_control_events(_race_control.update(dt, cars, player, total_laps, spline))
		if _red_flag_active:
			return

	# turn-physics: araç fiziği _physics_process'te (sabit tick); burada yalnızca interpolasyonlu görsel.
	for car: F1Car in cars:
		car.update_visual(dt)
	camera.update_camera(dt)
	# Savrulma: oyuncu tam spin attıysa kısa uyarı.
	if player != null and player.oversteer.spin_started_flag:
		player.oversteer.spin_started_flag = false
		if _flash_box != null:
			UiKit.flash_message(_flash_box, "SPİN!", Color(1.0, 0.45, 0.25), 1.2)

	# Aşama 12: AI pit kararları (yalnızca GP).
	if _is_gp and race_state == RaceState.RACING:
		for car: F1Car in cars:
			if car.ai_driver != null and not car.is_player:
				car.ai_driver.evaluate_gp_pit_decision(car, total_laps, _get_current_flag())
		_update_gp_hud(dt)

	_update_standings()
	_update_hud(dt)
	_check_card_gates()
	_update_card_window()
	_check_ai_card_gates()
	_update_ai_ers()


## turn-physics: tüm araç fiziği sabit tick'te (Project Settings → Physics → Ticks Per Second, 60).
## Deterministik sıra: önce tüm etkileşimler, sonra tüm fizik adımları (cars dizisi sırasıyla).
func _physics_process(delta: float) -> void:
	if spline == null or get_tree().paused or _red_flag_active:
		return
	sim_tick += 1
	_process_card_decisions()
	var now: float = float(Time.get_ticks_usec()) / 1000000.0
	for car: F1Car in cars:
		if car.net_proxy:
			car.net_proxy_step(now)
	for car: F1Car in cars:
		if not car.net_proxy:
			car.process_car_interactions(cars, delta)
	for car: F1Car in cars:
		if not car.net_proxy:
			car.physics_step(delta, cars)
	if online_mode and sim_tick % NET_SEND_EVERY == 0:
		_net_send_states()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause_race"):
		get_viewport().set_input_as_handled()
		if _results_panel != null and _results_panel.visible:
			return
		# Kart seçimi veya GP brifingi açıkken duraklatma menüsü açılmaz.
		if _is_card_freeze_open() or (_gp_overlay != null and _gp_overlay.visible) or is_instance_valid(_intro_overlay) \
				or (tutorial_director != null and tutorial_director.call("is_blocking_pause")):
			return
		_set_paused(not (_pause_panel.visible if online_mode else get_tree().paused))
	elif event.is_action_pressed("attack") and not event.is_echo() and race_state == RaceState.LIGHTS and not _restart_lights \
			and _lights_lit >= 1 and player != null and player.launch_reaction_enabled and not player.jump_start:
		# Işıklar sönmeden Atak: erken kalkış (patinaj, geç ve zayıf kalkış).
		player.jump_start = true
		UiKit.flash_message(_flash_box, "ERKEN BASTIN!", UiKit.COLOR_BRAKE, 1.0)
	elif event.is_action_pressed("ers_boost") and not event.is_echo() and race_state == RaceState.RACING \
			and not get_tree().paused and player != null and not player.has_finished and card_manager != null:
		get_viewport().set_input_as_handled()
		_use_player_ers()
	elif event.is_action_pressed("pilot_path") and not event.is_echo():
		get_viewport().set_input_as_handled()
		_toggle_path_view()
	elif event.is_action_pressed("car_analysis") and not event.is_echo():
		get_viewport().set_input_as_handled()
		_toggle_analysis_panel()
	elif event.is_action_pressed("pit_request") and _is_gp and race_state == RaceState.RACING and not get_tree().paused:
		get_viewport().set_input_as_handled()
		_toggle_player_pit()
	elif event.is_action_pressed("auto_racing_line") and not event.is_echo() and not get_tree().paused \
			and player != null and not player.has_finished and not tutorial_lock_auto_line:
		get_viewport().set_input_as_handled()
		_toggle_auto_line()


## L tuşu: otomatik yarış çizgisini aç / kapat (ayar kayda yazılır, sonraki yarışlarda da geçerli).
func _toggle_auto_line() -> void:
	var enabled: bool = not player.auto_line_enabled
	player.set_auto_line(enabled)
	GameState.set_auto_racing_line(enabled)
	_refresh_auto_line_label()
	if _flash_box != null:
		if enabled:
			UiKit.flash_message(_flash_box, "OTOMATİK YARIŞ ÇİZGİSİ AÇIK", UiKit.COLOR_SUCCESS, 1.0)
		else:
			UiKit.flash_message(_flash_box, "OTOMATİK YARIŞ ÇİZGİSİ KAPALI", UiKit.COLOR_TEXT_DIM, 1.0)


func _refresh_auto_line_label() -> void:
	if _auto_line_label == null:
		return
	var enabled: bool = player != null and player.auto_line_enabled
	_auto_line_label.text = "OTO ÇİZGİ: %s  [%s]" % ["AÇIK" if enabled else "KAPALI", PadInput.hint("auto_racing_line")]
	_auto_line_label.add_theme_color_override("font_color", UiKit.COLOR_SUCCESS if enabled else UiKit.COLOR_TEXT_DIM)


## Gamepad: yarış akarken (duraklatma / kart / brifing / sonuç ekranı açık değilken) menü odağı kapalı.
func pad_focus_blocked() -> bool:
	if get_tree().paused or _is_card_freeze_open() or _red_flag_active:
		return false
	if (_gp_overlay != null and _gp_overlay.visible) or (_results_panel != null and _results_panel.visible):
		return false
	if is_instance_valid(_intro_overlay):
		return false
	if tutorial_director != null and tutorial_director.call("is_blocking_pause"):
		return false
	return race_state == RaceState.LIGHTS or race_state == RaceState.RACING or race_state == RaceState.FINISHED


func _on_input_device_changed(_using_gamepad: bool) -> void:
	_refresh_hint_label()
	_refresh_auto_line_label()


func _refresh_hint_label() -> void:
	if _hint_label == null:
		return
	var parts: PackedStringArray = PackedStringArray([
		"%s: Sür" % PadInput.hint("steer"),
		"%s: Atak" % PadInput.hint("attack"),
		"%s: ERS" % PadInput.hint("ers_boost"),
		"%s: Yavaşla" % PadInput.hint("slow_down"),
	])
	if not PadInput.using_gamepad:
		parts.append("TAB: Sıralama")
	if _is_gp:
		parts.append("%s: Pit" % PadInput.hint("pit_request"))
	parts.append("%s: Araç Analizi" % PadInput.hint("car_analysis"))
	parts.append("%s: Pilot Yolu" % PadInput.hint("pilot_path"))
	parts.append("%s: Duraklat" % PadInput.hint("pause_race"))
	_hint_label.text = "  •  ".join(parts)


# ==============================================================================
# KURULUM
# ==============================================================================
func _read_config() -> void:
	var config: Dictionary = GameState.get_pending_race()
	# Aşama 13: kayıtlı GP yarışına devam.
	if bool(config.get("resume_mid_race", false)) and GameState.has_saved_mid_race_gp():
		_resume_snapshot = GameState.get_saved_mid_race_gp()
		config = (_resume_snapshot.get("race_config", config) as Dictionary).duplicate(true)
		config["origin_track_id"] = String(_resume_snapshot.get("origin_track_id", config.get("track_id", "random")))
	config.erase("resume_mid_race")
	_original_config = config.duplicate(true)
	var mode: String = String(config.get("mode", "normal"))
	var mode_enum: int = GameConstants.RaceMode.GRAND_PRIX if mode == "grand_prix" else GameConstants.RaceMode.NORMAL
	var mode_config: Dictionary = GameConstants.get_race_mode_config(mode_enum)

	var car_count: int = int(config.get("car_count", int(mode_config.get("car_count", DEFAULT_CAR_COUNT))))
	car_count = clampi(car_count, 2, 22)
	var race_type_early: String = String(config.get("race_type", ""))
	time_trial_mode = race_type_early == "time_trial"

	# Aşama 11: rastgele pist (25 pist), üst üste aynı pist gelmez.
	var track_id: String = String(config.get("track_id", "random"))
	if track_id.is_empty() or track_id == "random" or not TrackDatabase.has_track(track_id):
		track_data = TrackDatabase.get_random_track(GameState.last_track_id)
	else:
		track_data = TrackDatabase.get_track_by_id(track_id)
	GameState.last_track_id = String(track_data.get("id", ""))

	var laps: int = int(config.get("total_laps", DEFAULT_LAPS if mode == "normal" else -1))
	if laps <= 0:
		laps = int(track_data.get("gp_laps", 50))
	total_laps = maxi(laps, 1)

	_is_gp = mode_enum == GameConstants.RaceMode.GRAND_PRIX
	_gp_card_interval = maxi(int(mode_config.get("card_interval_laps", DEFAULT_GP_CARD_INTERVAL)), 1) if _is_gp else 1

	# Aşama 11: yarış türü (career / league / gp) ve AI tempo / boss seçenekleri.
	var race_type: String = String(config.get("race_type", "gp" if _is_gp else "league"))
	tutorial_mode = race_type == "tutorial"
	online_mode = race_type == "online" and NetSession.is_online
	if online_mode:
		_online_grid = (config.get("online_grid", []) as Array).duplicate(true)
	race_config = {
		"mode": mode,
		"race_type": race_type,
		"career_stage": int(config.get("career_stage", 0)),
		"season_round": int(config.get("season_round", -1)),
		"track_id": String(track_data.get("id", "")),
		"car_count": car_count,
		"total_laps": total_laps,
		# kart-surerken: kart teklif tohumu (online'da sunucu verir; yoksa yarış başına rastgele).
		"race_seed": int(config.get("race_seed", _rng.randi())),
	}
	_grid_options = {}
	if race_type == "career":
		_career_stage_data = CareerDatabase.get_stage(int(race_config["career_stage"]))
		_grid_options = {
			"ai_pace_min": float(_career_stage_data["ai_pace_min"]),
			"ai_pace_max": float(_career_stage_data["ai_pace_max"]),
			"boss_driver_id": String(_career_stage_data["boss_driver_id"]),
			"ai_skill": F1AIDriver.skill_for_career_stage(int(_career_stage_data["stage"])),
		}
	elif race_type == "league":
		_grid_options = LeagueManager.get_league_ai_pace_range(GameState.get_current_league_index())
		_grid_options["ai_skill"] = F1AIDriver.skill_for_league(GameState.get_current_league_index())
	else:
		# Gerçek GP (ve diğerleri): tempo gerçek F1 değerleri, sürüş becerisi oyuncunun ligine göre.
		_grid_options["ai_skill"] = F1AIDriver.skill_for_league(GameState.get_current_league_index())


func _create_grid() -> void:
	# Aşama 7: oyuncu aktif pilotun kimliği ve (ayar açıksa) takım renkleriyle; aynı pilot AI gridinde olmaz.
	_driver_data = GameState.get_active_driver_data()
	var grid: Array[Dictionary] = RaceGridData.build_grid(int(race_config["car_count"]), GameState.player_name, _driver_data, _grid_options)
	if not _resume_snapshot.is_empty():
		var decoded: Array[Dictionary] = _decode_grid(_resume_snapshot.get("grid", []))
		if decoded.size() == grid.size():
			grid = decoded
	if online_mode:
		# Online: grid'i host kurdu (insanlar + AI). Yerel peer'in girdisi oyuncu aracıdır.
		var online: Array[Dictionary] = []
		var me: int = NetSession.local_id()
		for raw: Variant in _online_grid:
			if not (raw is Dictionary):
				continue
			var entry_net: Dictionary = (raw as Dictionary).duplicate()
			entry_net["is_player"] = int(entry_net.get("peer_id", 0)) == me
			online.append(entry_net)
		grid = online
	if time_trial_mode:
		# Zamana karşı: pistte yalnızca oyuncu, pole pozisyonundan.
		var solo: Array[Dictionary] = []
		for entry: Dictionary in grid:
			if bool(entry.get("is_player", false)):
				entry["grid_position"] = 1
				solo.append(entry)
		grid = solo
	_grid_entries = grid
	for entry: Dictionary in grid:
		var car: F1Car = F1Car.new()
		add_child(car)
		var is_player_entry: bool = bool(entry.get("is_player", false))
		var entry_peer: int = int(entry.get("peer_id", 0)) if online_mode else 0
		# Online: başka makinede simüle edilen araç (diğer insanlar; istemcide AI'lar da) → proxy.
		var is_proxy: bool = online_mode and not is_player_entry and (entry_peer > 0 or not NetSession.is_host())
		car.configure_identity(String(entry["id"]), String(entry["name"]), String(entry["short_name"]), String(entry["team_name"]),
			entry["primary_color"], entry["secondary_color"], entry["helmet_color"])
		# Görsel paket 3: oyuncu Tasarım Stüdyosu tasarımıyla, AI takımları takım adına göre sabit tasarımla (saf görsel).
		var design_value: Variant = entry.get("design", null) if (is_player_entry or entry_peer > 0) else CarDesignDatabase.ai_design_for(String(entry["team_name"]))
		car.visual.set_design(design_value if design_value is Dictionary else CarDesignDatabase.default_design())
		var accent: Variant = entry.get("accent_color", entry["secondary_color"])
		car.visual.mat_accent.albedo_color = accent if accent is Color else entry["secondary_color"]
		car.grid_position = int(entry["grid_position"])
		car.net_peer_id = entry_peer
		if is_proxy:
			car.setup(spline, track_data, false)
			car.net_proxy = true
			var slot_proxy: Vector2 = TrackBuilder3D.get_grid_slot(car.grid_position)
			car.set_grid_start(slot_proxy.x, slot_proxy.y)
			cars.append(car)
			continue
		if not is_player_entry:
			# Rakip pilotun özel pasifleri (geç fren, temiz hava, start, sollama sonrası ivme...); parçalar nötr.
			car.base_stats = _ai_driver_stats(entry)
		car.setup(spline, track_data, is_player_entry)
		if not is_player_entry:
			car.set_ai_driver(F1AIDriver.from_grid_entry(entry))
		var slot: Vector2 = TrackBuilder3D.get_grid_slot(car.grid_position)
		car.set_grid_start(slot.x, slot.y)
		car.lap_completed.connect(_on_car_lap_completed)
		# Aşama 12: GP lastik/pit (yalnızca Gerçek GP). AI'a çeşitli strateji, oyuncuya brifingde seçilen hamur.
		if _is_gp:
			if is_player_entry:
				car.configure_gp_tires(true, GameConstants.TireCompound.MEDIUM, float(GameState.get_vip_bonuses().get("pit_speed_bonus", 0.0)))
			else:
				var strategy: Dictionary = TireStrategyManager.generate_ai_strategy(total_laps, car.grid_position)
				car.ai_driver.set_gp_strategy(strategy)
				car.configure_gp_tires(true, int(strategy["start_compound"]), 0.0)
		if is_player_entry:
			player = car
			card_manager.tire_wear_active = _is_gp
			car.set_card_manager(card_manager)
			car.set_auto_line(GameState.is_auto_racing_line_enabled())
			car.pit_entry_started.connect(func(_c: F1Car) -> void: _pit_message_until = 0.0)
			car.pit_stop_completed.connect(_on_player_pit_completed)
			car.pit_box_started.connect(func(_c: F1Car, _d: float, _n: int) -> void: AudioManager.play_pit_wheelgun())
			car.overtake_completed.connect(_on_player_overtake)
			car.overtake_mode_triggered.connect(_on_player_overtake_mode)
			car.driver_passive_triggered.connect(_on_driver_passive_triggered)
			car.launch_result.connect(_on_player_launch)
		elif not tutorial_mode and ai_cards_enabled:
			# Rakipler de kart kapısında RASTGELE 1 kart alır (seçim yok); kendi kart yöneticileri.
			var ai_cards: CardEffectManager = CardEffectManager.new()
			ai_cards.tire_wear_active = _is_gp
			car.set_card_manager(ai_cards)
			car.overtake_completed.connect(_on_ai_overtake)
		cars.append(car)


# ==============================================================================
# 5 IŞIKLI START
# ==============================================================================
func _begin_lights() -> void:
	race_state = RaceState.LIGHTS
	_lights_timer = 0.0
	_lights_lit = 0
	_lights_out_delay = _rng.randf_range(LIGHTS_OUT_MIN, LIGHTS_OUT_MAX)
	_set_lights(0)


func _update_lights(dt: float) -> void:
	_lights_timer += dt
	var should_be_lit: int = clampi(int(floor((_lights_timer - LIGHTS_INITIAL_DELAY) / LIGHT_INTERVAL)) + 1, 0, 5)
	if should_be_lit != _lights_lit:
		_lights_lit = should_be_lit
		_set_lights(_lights_lit)
	var all_lit_time: float = LIGHTS_INITIAL_DELAY + LIGHT_INTERVAL * 4.0
	if _lights_lit == 5 and _lights_timer >= all_lit_time + LIGHT_INTERVAL + _lights_out_delay:
		# Online istemci: sönme anını host bildirir (net_lights_out); burada 5 ışıkta bekler.
		if online_mode and not NetSession.is_host() and not _net_lights_out_received:
			return
		_lights_out()


func _lights_out() -> void:
	if race_state != RaceState.LIGHTS:
		return
	if online_mode and NetSession.is_host():
		NetSession.send_lights_out()
	AudioManager.play_start_light_beep(true)
	AudioManager.start_engine_audio()
	_set_lights(0)
	race_state = RaceState.RACING
	triggered_gates_this_lap.clear()
	_prev_player_ratio = _get_player_ratio()
	if _restart_lights:
		# Aşama 13: kırmızı bayrak sonrası yeniden start — yarış süresi, turlar ve kartlar korunur.
		_restart_lights = false
		for car: F1Car in cars:
			if not car.is_retired:
				car.race_started = true
		UiKit.flash_message(_flash_box, "YENİDEN START!", UiKit.COLOR_SUCCESS, 1.2)
	else:
		race_time = 0.0
		for car: F1Car in cars:
			car.start_race()
		UiKit.flash_message(_flash_box, "IŞIKLAR SÖNDÜ!", UiKit.COLOR_SUCCESS, 1.2)
	var tween: Tween = _lights_panel.create_tween()
	tween.tween_interval(1.2)
	tween.tween_property(_lights_panel, "modulate:a", 0.0, 0.5)
	tween.tween_callback(func() -> void: _lights_panel.visible = false)
	race_started_signal.emit()


func _set_lights(count: int) -> void:
	if count > 0 and race_state == RaceState.LIGHTS:
		AudioManager.play_start_light_beep(false)
	builder.set_start_lights(count)
	for i: int in range(_light_bulbs.size()):
		_light_bulbs[i].add_theme_stylebox_override("panel", _style_bulb_on if i < count else _style_bulb_off)


# ==============================================================================
# YARIŞ OLAYLARI
# ==============================================================================
func _on_car_lap_completed(car: F1Car, completed_lap: int, lap_time: float) -> void:
	# Rakip "Yarış Ritmi" kartı: tur başına kademe.
	if car != player and car.card_manager != null:
		car.card_manager.on_player_lap_completed(car)
	race_lap_completed.emit(car, completed_lap, lap_time)
	# Zamana karşı: tur mesajlarını / rekoru TimeTrialController verir; görev ilerlemesi yok.
	if time_trial_mode:
		return
	if car == player and race_state == RaceState.RACING:
		GameState.record_mission_progress("laps_completed", 1)
		if _is_gp:
			GameState.record_mission_progress("gp_laps_completed", 1)
	if race_state == RaceState.SETUP or race_state == RaceState.LIGHTS:
		return

	var new_fastest: bool = _fastest_lap <= 0.0 or lap_time < _fastest_lap
	if new_fastest:
		_fastest_lap = lap_time
		_fastest_lap_car = car

	if completed_lap >= total_laps and not car.has_finished:
		car.mark_finished(race_time)
		if car == player:
			_on_player_finished()
			return

	if car == player:
		if new_fastest:
			UiKit.flash_message(_flash_box, "EN HIZLI TUR  %s" % UiKit.format_lap_time(lap_time), Color(0.75, 0.35, 1.0))
		AudioManager.play_lap_complete(new_fastest or is_equal_approx(lap_time, player.best_lap_time))
		if new_fastest:
			pass
		elif completed_lap + 1 == total_laps:
			UiKit.flash_message(_flash_box, "SON TUR", UiKit.COLOR_PLAYER)
		else:
			UiKit.flash_message(_flash_box, "YENİ TUR  %d/%d" % [completed_lap + 1, total_laps], UiKit.COLOR_TEXT)
		_on_player_new_lap()


## Oyuncu yeni bir tura başladı: kapı listesi sıfırlanır, Yarış Ritmi kademesi artar,
## GP modunda kapı kemerlerinin görünürlüğü yeni tura göre güncellenir.
func _on_player_new_lap() -> void:
	triggered_gates_this_lap.clear()
	if card_manager != null and card_manager.on_player_lap_completed(player):
		UiKit.flash_message(_flash_box, "YARIŞ RİTMİ  x%d" % card_manager.get_rhythm_stacks(), SkillCardDatabase.get_category_color(SkillCardDatabase.CATEGORY_CUMULATIVE), 0.8)
	_update_card_gate_visibility()


func _on_player_overtake(_car: F1Car, _target: F1Car) -> void:
	UiKit.flash_message(_flash_box, "+1 SOLLAMA", UiKit.COLOR_SUCCESS)
	AudioManager.play_overtake_success()
	if card_manager != null and card_manager.on_player_overtake(player):
		UiKit.flash_message(_flash_box, "SOLLAMA İVMESİ!", SkillCardDatabase.get_category_color(SkillCardDatabase.CATEGORY_TRIGGER), 0.7)
	# Aşama 10: sollama görevleri (toplam + tek yarıştaki en yüksek).
	GameState.record_mission_progress("overtakes", 1)
	GameState.record_mission_progress("single_race_overtakes", player.overtakes_made, true)


## Aşama 10: görev tamamlandığında oyunu bozmayan kısa HUD bildirimi.
func _on_mission_completed(mission: Dictionary) -> void:
	completed_missions_this_race.append(mission.duplicate(true))
	if _flash_box != null:
		UiKit.flash_message(_flash_box, "★ GÖREV TAMAMLANDI: %s" % String(mission.get("title", "")), MissionDatabase.get_mission_color(mission), 1.1)


## Sonuç ekranı: TAMAMLANAN GÖREVLER (X) + Görevlere Git.
func _build_completed_missions_row() -> Control:
	var panel: PanelContainer = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.make_style(Color(0.05, 0.14, 0.08), 8, UiKit.COLOR_SUCCESS, 1, 12, 6))
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	panel.add_child(row)
	var titles: PackedStringArray = PackedStringArray()
	for mission: Dictionary in completed_missions_this_race:
		titles.append(String(mission.get("title", "")))
	var label: Label = UiKit.make_label("TAMAMLANAN GÖREVLER (%d):  %s" % [completed_missions_this_race.size(), "  •  ".join(titles)], 13, UiKit.COLOR_SUCCESS, true)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.clip_text = true
	row.add_child(label)
	var button: Button = UiKit.make_button("Görevlere Git", _go_to_missions, false, 13, 32.0)
	button.custom_minimum_size.x = 150.0
	row.add_child(button)
	return panel


func _go_to_missions() -> void:
	GameState.requested_menu_tab = "missions"
	_go_to_menu()


## Pilot özel pasifi tetiklendi: hız göstergesinin üstünde kısa telemetri etiketi.
func _on_driver_passive_triggered(_car: F1Car, passive_id: String) -> void:
	var texts: Dictionary = {
		"late_braking": "GEÇ FRENLEME",
		"overtake_boost": "SOĞUKKANLI GEÇİŞ  +İVME",
		"start_launch": "START KALKIŞI",
		"clean_air": "TEMİZ HAVA TEMPOSU",
	}
	var text: String = String(texts.get(passive_id, "PİLOT YETENEĞİ"))
	var special: String = String(_driver_data.get("special_name", ""))
	if not special.is_empty() and passive_id == "late_braking":
		text = "%s  •  %s" % [text, special]
	_driver_passive_label.text = "▸ " + text
	var color: Color = GameConstants.get_rarity_color(int(_driver_data.get("rarity", 0)))
	_driver_passive_label.add_theme_color_override("font_color", color)
	_driver_passive_label.add_theme_color_override("font_outline_color", color)
	if _driver_passive_tween != null and _driver_passive_tween.is_valid():
		_driver_passive_tween.kill()
	_driver_passive_label.modulate = Color(1.0, 1.0, 1.0, 1.0)
	_driver_passive_tween = _driver_passive_label.create_tween()
	_driver_passive_tween.tween_interval(1.1)
	_driver_passive_tween.tween_property(_driver_passive_label, "modulate:a", 0.0, 0.4)


func _on_player_overtake_mode(_car: F1Car) -> void:
	UiKit.flash_message(_flash_box, "OVERTAKE / DRS", UiKit.COLOR_OVERTAKE, 0.7)
	AudioManager.play_overtake_drs()


func _on_player_finished() -> void:
	race_state = RaceState.FINISHED
	_update_card_gate_visibility()
	# Oyuncu aracı soğuma turunda AI kontrolüne geçer.
	player.input_enabled = false
	player.set_ai_driver(F1AIDriver.new(1.0, 1.0, 0.3, 0.2, 0.0, 1))
	if online_mode:
		NetSession.send_finished(player.car_id, player.finish_time)
	_results = _compute_results()
	var player_position: int = 0
	for result: Dictionary in _results:
		if result["car"] == player:
			player_position = int(result["position"])
	# Kariyer istatistikleri (total_races, wins, podiums, total_overtakes) + Aşama 8 ödülleri (1 kez).
	if not rewards_claimed:
		GameState.record_race_result(player_position, player.overtakes_made)
	_claim_race_rewards(player_position)
	# Aşama 13: yarış bitti — kayıtlı yarış ortası GP silinir; sezon yarışıysa puanlar işlenir.
	if _is_gp:
		GameState.clear_saved_mid_race_gp()
		_record_season_round()
	UiKit.flash_message(_flash_box, "YARIŞ BİTTİ  •  P%d" % player_position, UiKit.COLOR_PLAYER, 1.6)
	AudioManager.play_race_finish(player_position >= 1 and player_position <= 3)
	race_finished.emit(_results)
	var tween: Tween = create_tween()
	tween.tween_interval(RESULTS_DELAY)
	tween.tween_callback(_show_results)


## Bitirenler gerçek süreleriyle, bitirmeyenler kalan mesafe / mevcut ortalama hızla tahmin edilir.
func _compute_results() -> Array[Dictionary]:
	var track_length: float = spline.get_total_length()
	var race_distance: float = float(total_laps) * track_length
	var results: Array[Dictionary] = []
	for car: F1Car in cars:
		var time: float = car.finish_time
		var estimated: bool = false
		if not car.has_finished:
			var remaining: float = maxf(race_distance - car.total_distance, 0.0)
			var average_speed: float = 0.0
			if car.last_lap_time > 0.0:
				average_speed = track_length / car.last_lap_time
			elif race_time > 0.0:
				average_speed = maxf(car.total_distance, 1.0) / race_time
			average_speed = maxf(average_speed, 20.0)
			time = race_time + remaining / average_speed
			estimated = true
		# Aşama 12: GP'de tek hamurla bitiren +20 sn ceza alır (2 hamur kuralı).
		var penalty: float = 0.0
		if _is_gp and car.tire_wear_enabled and not car.has_satisfied_two_compound_rule():
			penalty = TireStrategyManager.TWO_COMPOUND_PENALTY_SEC
		results.append({
			"car": car,
			"time": time + penalty,
			"penalty": penalty,
			"estimated": estimated,
			"best_lap": car.best_lap_time,
			"overtakes": car.overtakes_made,
			"dnf": car.is_retired,
		})
	# Aşama 13: DNF araçlar (yarış dışı) en sonda, kat ettikleri mesafeye göre sıralanır.
	results.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if bool(a["dnf"]) != bool(b["dnf"]):
			return bool(b["dnf"])
		if bool(a["dnf"]):
			return (a["car"] as F1Car).total_distance > (b["car"] as F1Car).total_distance
		return float(a["time"]) < float(b["time"]))
	for i: int in range(results.size()):
		results[i]["position"] = i + 1
	return results


# ==============================================================================
# YETENEK KARTLARI (Aşama 5)
# ==============================================================================
func _get_player_ratio() -> float:
	if player == null or spline == null:
		return 0.0
	return clampf(player.distance_on_track / maxf(spline.get_total_length(), 1.0), 0.0, 1.0)


## Bu turda kart kapısı açılır mı? Normal: her tur. GP: yalnızca 5'in katı turlar.
func _is_card_lap(lap: int) -> bool:
	if not _is_gp:
		return true
	return lap > 0 and lap % _gp_card_interval == 0


## Bu tur ve bu kapı için seçim açılabilir mi?
func _is_gate_active(gate_index: int, lap: int) -> bool:
	if gate_index < 0 or gate_index >= _gate_ratios.size():
		return false
	if triggered_gates_this_lap.has(gate_index):
		return false
	if lap > total_laps:
		return false
	if _is_gp:
		return gate_index == 0 and _is_card_lap(lap)
	return true


func _update_card_gate_visibility() -> void:
	if builder == null:
		return
	var lap: int = player.current_lap if player != null else 1
	var show_gates: bool = not _gate_ratios.is_empty() and _is_card_lap(lap) and lap <= total_laps
	if (player != null and player.has_finished) or time_trial_mode:
		show_gates = false
	builder.set_card_gates_visible(show_gates)


## Her karede: oyuncunun pist oranı önceki kareyle karşılaştırılır; kapı çizgisi geçildiyse seçim açılır.
func _check_card_gates() -> void:
	var curr_ratio: float = _get_player_ratio()
	var prev_ratio: float = _prev_player_ratio
	_prev_player_ratio = curr_ratio
	# Öğretici: kart kapısını TutorialDirector açar. Zamana karşı: kart yok.
	if tutorial_mode or time_trial_mode:
		return
	if race_state != RaceState.RACING or player == null:
		return
	if player.has_finished or not player.race_started or player.total_distance < 0.0:
		return
	if _gate_ratios.is_empty() or is_equal_approx(prev_ratio, curr_ratio):
		return

	var lap: int = player.current_lap
	for gate_index: int in range(_gate_ratios.size()):
		if not _is_gate_active(gate_index, lap):
			continue
		var gate_ratio: float = _gate_ratios[gate_index]
		var crossed: bool = false
		if curr_ratio >= prev_ratio:
			crossed = prev_ratio < gate_ratio and gate_ratio <= curr_ratio
		else:
			# Start/bitiş çizgisinden sarma (aynı karede): kapı oranı ya eski tur sonunda ya yeni tur başında.
			crossed = gate_ratio > prev_ratio or gate_ratio <= curr_ratio
		if crossed:
			triggered_gates_this_lap.append(gate_index)
			card_gate_reached.emit(gate_index, lap)
			_open_card_selection(gate_index, lap)
			return


func _open_card_selection(gate_index: int, lap: int, freeze: bool = false) -> void:
	# Önceki teklif hâlâ açıksa (ör. iki kapı arası kısa) otomatik seçimle kapanır.
	if _card_selection_open:
		_apply_card_decision(_make_card_decision("auto"))
	_card_selection_open = true
	_card_offer = {
		"lap": lap, "gate": gate_index, "rerolls": 0, "freeze": freeze,
		"deadline_tick": sim_tick + roundi(CARD_DECISION_SECONDS * float(Engine.physics_ticks_per_second)),
	}
	_current_choices = _build_card_offer(player, lap, gate_index, 0)
	if _is_gp:
		_current_lap_info = "TUR %d • GP KART TURU • 3 KARTTAN 1'İNİ SEÇ" % lap
	elif _gate_ratios.size() > 1:
		_current_lap_info = "TUR %d • KAPI %d/%d • 3 KARTTAN 1'İNİ SEÇ" % [lap, gate_index + 1, _gate_ratios.size()]
	else:
		_current_lap_info = "TUR %d • 3 KARTTAN 1'İNİ SEÇ" % lap
	if freeze:
		get_tree().paused = true
		AudioManager.set_engine_paused(true)
	else:
		_set_flash_box_below_cards(true)
	_card_overlay.open_choices(_current_choices, remaining_rerolls, _current_lap_info, not freeze)
	AudioManager.play_card_open()


## Sürüş modu şeridi aynanın altını kaplar → anlık mesajlar şerit açıkken aşağı kayar.
func _set_flash_box_below_cards(below: bool) -> void:
	if _flash_box == null:
		return
	_flash_box.offset_top = 370.0 if below else 214.0
	_flash_box.offset_bottom = 556.0 if below else 400.0


func _is_card_freeze_open() -> bool:
	return _card_selection_open and bool(_card_offer.get("freeze", false))


## Bir aracın (lap, gate) teklifini yeniden üretir. Yenilemeler zincirlenir: her yenileme bir öncekinin
## kartlarını dışlar. Aynı tohum + aynı girdi = aynı kartlar (sunucu doğrulaması için).
func _build_card_offer(car: F1Car, lap: int, gate: int, rerolls: int) -> Array[Dictionary]:
	var is_human: bool = car == player
	var count: int = CARD_CHOICE_COUNT if is_human else 1
	var vip: int = GameState.vip_level if is_human else 0
	var offer: Array[Dictionary] = []
	for r: int in range(rerolls + 1):
		var exclude: Array[String] = []
		for card: Dictionary in offer:
			exclude.append(String(card.get("id", "")))
		var rng: RandomNumberGenerator = SkillCardDatabase.make_offer_rng(race_seed, car.car_id, lap, gate, r)
		offer = SkillCardDatabase.roll_card_choices(count, vip, exclude, rng)
	return offer


## Oyuncunun açık teklifi için karar olayı. kind: "pick" (index) / "auto" / "reroll".
func _make_card_decision(kind: String, index: int = -1) -> Dictionary:
	return {
		"car_id": player.car_id if player != null else "",
		"tick": sim_tick,
		"lap": int(_card_offer.get("lap", -1)),
		"gate": int(_card_offer.get("gate", -1)),
		"rerolls": int(_card_offer.get("rerolls", 0)),
		"kind": kind,
		"index": index,
	}


## TEK GİRİŞ NOKTASI: yerel arayüz, AI ve (ileride) ağ kart kararlarını buradan verir.
## Yarış akarken bir sonraki fizik tick'inde uygulanır; donmuş seçimde (öğretici) hemen.
func submit_card_decision(decision: Dictionary) -> void:
	if get_tree().paused:
		_apply_card_decision(decision)
	else:
		_pending_card_decisions.append(decision)


func _process_card_decisions() -> void:
	if not _pending_card_decisions.is_empty():
		var queue: Array[Dictionary] = _pending_card_decisions.duplicate()
		_pending_card_decisions.clear()
		for decision: Dictionary in queue:
			_apply_card_decision(decision)
	# Süre doldu → otomatik seçim.
	if _card_selection_open and not bool(_card_offer.get("freeze", false)) \
			and sim_tick >= int(_card_offer.get("deadline_tick", 0)):
		_apply_card_decision(_make_card_decision("auto"))


func _find_car(car_id: String) -> F1Car:
	for car: F1Car in cars:
		if car.car_id == car_id:
			return car
	return null


## Kararı doğrular ve uygular. Teklif kartları tohumdan yeniden üretilir; eski / uyumsuz kararlar yok sayılır.
func _apply_card_decision(decision: Dictionary) -> void:
	var car: F1Car = _find_car(String(decision.get("car_id", "")))
	if car == null or car.card_manager == null:
		return
	var lap: int = int(decision.get("lap", -1))
	var gate: int = int(decision.get("gate", -1))
	var rerolls: int = int(decision.get("rerolls", 0))
	var kind: String = String(decision.get("kind", ""))
	if car != player:
		# Rakip: tek kartlık teklif, seçim yok.
		var ai_offer: Array[Dictionary] = _build_card_offer(car, lap, gate, 0)
		if not ai_offer.is_empty():
			car.card_manager.apply_card(ai_offer[0], car)
			_announce_ai_card(car, ai_offer[0])
		return
	# Oyuncu: açık teklifle eşleşmeli.
	if not _card_selection_open or lap != int(_card_offer.get("lap", -2)) or gate != int(_card_offer.get("gate", -2)) \
			or rerolls != int(_card_offer.get("rerolls", -1)):
		return
	match kind:
		"reroll":
			if remaining_rerolls <= 0:
				return
			remaining_rerolls -= 1
			_card_offer["rerolls"] = rerolls + 1
			_current_choices = _build_card_offer(player, lap, gate, rerolls + 1)
			_card_overlay.open_choices(_current_choices, remaining_rerolls, _current_lap_info, not bool(_card_offer.get("freeze", false)))
			AudioManager.play_card_open()
		"pick", "auto":
			var index: int = int(decision.get("index", -1)) if kind == "pick" else _best_card_index(_current_choices)
			if index < 0 or index >= _current_choices.size():
				return
			_finish_card_selection(_current_choices[index], kind == "auto")


## Otomatik seçim: en yüksek nadirlik, eşitlikte ilk kart.
func _best_card_index(choices: Array[Dictionary]) -> int:
	var best: int = -1
	var best_rarity: int = -1
	for i: int in range(choices.size()):
		var rarity: int = int(choices[i].get("rarity", 0))
		if rarity > best_rarity:
			best_rarity = rarity
			best = i
	return best


func _finish_card_selection(card: Dictionary, automatic: bool) -> void:
	var was_frozen: bool = bool(_card_offer.get("freeze", false))
	_card_selection_open = false
	_card_offer = {}
	card_manager.apply_card(card, player)
	_card_overlay.close()
	_current_choices.clear()
	_set_flash_box_below_cards(false)
	if was_frozen:
		get_tree().paused = false
		AudioManager.set_engine_paused(false)
	var color: Color = card.get("rarity_color", UiKit.COLOR_TEXT)
	var prefix: String = "OTOMATİK • " if automatic else ""
	UiKit.flash_message(_flash_box, "%s%s: %s Aktif!" % [prefix, String(card.get("rarity_label", "")), String(card.get("name", ""))], color, 1.3)
	card_chosen.emit(card)
	if online_mode:
		NetSession.send_card_taken(player.car_id, String(card.get("id", "")), int(card.get("rarity", 0)))
	AudioManager.play_card_select()
	GameState.record_mission_progress("cards_selected", 1)
	_refresh_card_badges()


## Arayüz: kart tıklandı / 1-2-3 / kol X-A-B.
func _on_card_selected(card: Dictionary) -> void:
	if not _card_selection_open:
		return
	var index: int = -1
	for i: int in range(_current_choices.size()):
		if _current_choices[i].get("uid", null) == card.get("uid", null) and String(_current_choices[i].get("id", "")) == String(card.get("id", "")):
			index = i
			break
	if index >= 0:
		submit_card_decision(_make_card_decision("pick", index))


func _on_reroll_requested() -> void:
	if not _card_selection_open or remaining_rerolls <= 0:
		return
	submit_card_decision(_make_card_decision("reroll"))


## Kart penceresi geri sayımı + yarış bitti / sürüş bitti ise otomatik kapanış (her kare).
func _update_card_window() -> void:
	if not _card_selection_open or bool(_card_offer.get("freeze", false)):
		return
	if player == null or player.has_finished or race_state != RaceState.RACING:
		_apply_card_decision(_make_card_decision("auto"))
		return
	var total: float = CARD_DECISION_SECONDS * float(Engine.physics_ticks_per_second)
	var left: float = maxf(float(int(_card_offer.get("deadline_tick", 0)) - sim_tick), 0.0)
	_card_overlay.set_countdown(left / maxf(total, 1.0), left / float(Engine.physics_ticks_per_second))


## GP modu sayaç metni: "Sonraki Kart: Tur 5" veya "BU TUR KART KAPISI AKTİF!".
func _get_gp_card_text() -> String:
	if player == null or _gate_ratios.is_empty():
		return ""
	var lap: int = player.current_lap
	if player.has_finished:
		return "Yarış tamamlandı"
	if _is_gate_active(0, lap):
		return "BU TUR KART KAPISI AKTİF!"
	var next_lap: int = (floori(float(lap) / float(_gp_card_interval)) + 1) * _gp_card_interval
	if next_lap > total_laps:
		return "Kart kapısı kalmadı"
	return "Sonraki Kart: Tur %d" % next_lap


# ==============================================================================
# SIRALAMA VE FARKLAR
# ==============================================================================
func _update_standings() -> void:
	standings = cars.duplicate()
	# Öğretici: park edilmiş (pistte olmayan) yardımcı araçlar sıralamada görünmez.
	if tutorial_mode:
		var visible_cars: Array[F1Car] = []
		for car: F1Car in standings:
			if not car.tutorial_parked:
				visible_cars.append(car)
		standings = visible_cars
	standings.sort_custom(_compare_standing)


func _compare_standing(a: F1Car, b: F1Car) -> bool:
	if a.is_retired != b.is_retired:
		return b.is_retired
	if a.has_finished and b.has_finished:
		return a.finish_time < b.finish_time
	if a.has_finished != b.has_finished:
		return a.has_finished
	if is_equal_approx(a.total_distance, b.total_distance):
		return a.grid_position < b.grid_position
	return a.total_distance > b.total_distance


func get_player_position() -> int:
	return standings.find(player) + 1


## Liderle zaman farkı: "LİDER", "+0.4", "+1 TUR".
func _gap_text(car: F1Car, index: int) -> String:
	if car.is_retired:
		return "DNF"
	if index == 0:
		return "LİDER"
	if race_state == RaceState.SETUP or race_state == RaceState.LIGHTS:
		return "GRID %d" % car.grid_position
	var leader: F1Car = standings[0]
	if car.has_finished and leader.has_finished:
		return "+%.1f" % maxf(car.finish_time - leader.finish_time, 0.0)
	var track_length: float = spline.get_total_length()
	var leader_distance: float = leader.total_distance
	if leader.has_finished:
		leader_distance = minf(leader_distance, float(total_laps) * track_length)
	var laps_down: int = int(floor((leader_distance - car.total_distance) / track_length))
	if laps_down >= 1:
		return "+%d TUR" % laps_down
	var leader_time: float = leader.get_time_at_distance(car.total_distance)
	if leader_time < 0.0:
		return "+0.0"
	return "+%.1f" % maxf(car.race_clock - leader_time, 0.0)


# ==============================================================================
# DURAKLATMA
# ==============================================================================
func _set_paused(paused: bool) -> void:
	if online_mode:
		# Online: yarış durmaz; yalnızca menü açılır (araç otomatik pilotla devam eder).
		_pause_panel.visible = paused
		return
	get_tree().paused = paused
	_pause_panel.visible = paused
	AudioManager.set_engine_paused(paused)


func _restart_race() -> void:
	# Aynı pistte yeniden başlat (rastgele seçimin kökenini koru). Kartlar/yenilemeler sıfırlanır.
	var config: Dictionary = _original_config.duplicate(true)
	config["origin_track_id"] = String(_original_config.get("origin_track_id", _original_config.get("track_id", "random")))
	config["track_id"] = String(track_data.get("id", "random"))
	# Aynı pistte yeniden başlat: tanıtım kartı atlanır.
	config["skip_intro"] = true
	GameState.set_pending_race(config)
	get_tree().paused = false
	get_tree().reload_current_scene()


func _race_again() -> void:
	# Yeni yarış: ilk seçim (rastgele ise yeni rastgele pist).
	var config: Dictionary = _original_config.duplicate(true)
	if config.has("origin_track_id"):
		config["track_id"] = config["origin_track_id"]
		config.erase("origin_track_id")
	config.erase("skip_intro")
	GameState.set_pending_race(config)
	get_tree().paused = false
	get_tree().reload_current_scene()


func _go_to_menu() -> void:
	get_tree().paused = false
	if online_mode:
		if race_state == RaceState.FINISHED and NetSession.is_online:
			# Bitirdi: bağlantı kalır, menüde lobi açılır (_exit_tree lobiye döndüğünü bildirir).
			GameState.requested_menu_tab = "race_modes"
		else:
			NetSession.leave()
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)


# ==============================================================================
# HUD
# ==============================================================================
func _build_hud() -> void:
	_style_row_normal = UiKit.make_style(Color(0.08, 0.09, 0.12, 0.88), 4, UiKit.COLOR_TRANSPARENT, 0, 6, 2)
	_style_row_player = UiKit.make_style(UiKit.COLOR_PLAYER, 4, UiKit.COLOR_TRANSPARENT, 0, 6, 2)
	_style_bulb_off = UiKit.make_style(Color(0.18, 0.02, 0.02), 20, Color(0.05, 0.05, 0.05), 2, 0, 0)
	_style_bulb_on = UiKit.make_style(Color(1.0, 0.06, 0.03), 20, Color(1.0, 0.5, 0.4), 2, 0, 0)
	_style_bulb_on.shadow_color = Color(1.0, 0.1, 0.05, 0.7)
	_style_bulb_on.shadow_size = 10

	var layer: CanvasLayer = CanvasLayer.new()
	layer.name = "HUD"
	add_child(layer)
	_hud_root = UiKit.make_full_rect_root()
	layer.add_child(_hud_root)

	_build_left_panel()
	# Aşama 14: kokpit (vites + 15 LED), yakınlık radarı ve gelişmiş mini harita.
	_race_hud = RaceHUD.new()
	_hud_root.add_child(_race_hud)
	_race_hud.setup(spline, track_data, _is_gp)
	if bool(GameState.display_settings.get("rear_mirror", true)) and player != null:
		_race_hud.setup_rear_mirror(get_viewport().world_3d, player)
	_build_lights_panel()

	_telemetry = CarTelemetryPanel.new(true)
	_hud_root.add_child(_telemetry)
	_telemetry.anchor_top_right(326.0, 14.0, 394.0)
	# Görsel paket: hız artık alt ortadaki kompakt göstergede (RaceHUD); eski panel gizli.
	_telemetry.visible = false

	# Pilot pasifi telemetri etiketi (hız göstergesinin hemen üstünde, kısa ve sade).
	_driver_passive_label = UiKit.make_label("", 13, UiKit.COLOR_TEXT, true)
	_driver_passive_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_driver_passive_label.set_anchor(SIDE_LEFT, 0.5)
	_driver_passive_label.set_anchor(SIDE_RIGHT, 0.5)
	_driver_passive_label.set_anchor(SIDE_TOP, 1.0)
	_driver_passive_label.set_anchor(SIDE_BOTTOM, 1.0)
	_driver_passive_label.offset_left = -200.0
	_driver_passive_label.offset_right = 200.0
	_driver_passive_label.offset_top = -(RaceHUD.COCKPIT_BOTTOM_MARGIN + RaceHUD.COCKPIT_HEIGHT + 30.0)
	_driver_passive_label.offset_bottom = -(RaceHUD.COCKPIT_BOTTOM_MARGIN + RaceHUD.COCKPIT_HEIGHT + 6.0)
	_driver_passive_label.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_hud_root.add_child(_driver_passive_label)

	# Tuş ipucu koyu panelde (çim / asfalt üstünde okunur); alt kenara yaslı, içeriğe göre genişler.
	var hint_panel: PanelContainer = UiKit.make_panel(UiKit.COLOR_PANEL, 8, 10, 4)
	hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_panel.set_anchor(SIDE_TOP, 1.0)
	hint_panel.set_anchor(SIDE_BOTTOM, 1.0)
	hint_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hint_panel.offset_left = 14.0
	hint_panel.offset_top = -12.0
	hint_panel.offset_bottom = -12.0
	_hint_label = UiKit.make_label("", 12, UiKit.COLOR_TEXT_DIM, true)
	hint_panel.add_child(_hint_label)
	_refresh_hint_label()
	_hud_root.add_child(hint_panel)

	# Otomatik yarış çizgisi durumu (sağ alt köşe boş: mini harita / yetenekler sağ üstte).
	# Koyu panel içinde: yeşil çim / gri asfalt üstünde de okunur.
	var auto_line_panel: PanelContainer = UiKit.make_panel(UiKit.COLOR_PANEL, 8, 10, 4)
	auto_line_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	auto_line_panel.set_anchor(SIDE_LEFT, 1.0)
	auto_line_panel.set_anchor(SIDE_RIGHT, 1.0)
	auto_line_panel.set_anchor(SIDE_TOP, 1.0)
	auto_line_panel.set_anchor(SIDE_BOTTOM, 1.0)
	auto_line_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	auto_line_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	auto_line_panel.offset_left = -14.0
	auto_line_panel.offset_right = -14.0
	auto_line_panel.offset_top = -12.0
	auto_line_panel.offset_bottom = -12.0
	_hud_root.add_child(auto_line_panel)
	_auto_line_label = UiKit.make_label("", 13, UiKit.COLOR_TEXT_DIM, true)
	auto_line_panel.add_child(_auto_line_label)
	_refresh_auto_line_label()

	_build_skills_panel()
	# Araç Analizi paneli bu oturumda açık bırakıldıysa yeni yarışta da açık gelsin.
	if CarAnalysisPanel.remember_visible:
		_toggle_analysis_panel.call_deferred()

	# Aşama 12: GP lastik & pit strateji kutusu (sol alt) + pit durum şeridi (üst orta).
	if _is_gp:
		_build_gp_hud()
	_flash_box = UiKit.make_flash_container()
	# Görsel paket: üst ortada arka ayna var; anlık mesajlar biraz aşağıda.
	_flash_box.offset_top = 214.0
	_flash_box.offset_bottom = 400.0
	_hud_root.add_child(_flash_box)

	_pause_panel = _build_pause_panel()
	_hud_root.add_child(_pause_panel)
	_results_panel = Control.new()
	_results_panel.visible = false
	_hud_root.add_child(_results_panel)

	# Kart seçim ekranı HUD'un üstündeki ayrı katmanda (duraklatılmışken de çalışır).
	var card_layer: CanvasLayer = CanvasLayer.new()
	card_layer.name = "CardSelectionLayer"
	card_layer.layer = 10
	add_child(card_layer)
	_card_overlay = CardSelectionOverlay.new()
	_card_overlay.name = "CardSelectionOverlay"
	card_layer.add_child(_card_overlay)
	_card_overlay.card_selected.connect(_on_card_selected)
	_card_overlay.reroll_requested.connect(_on_reroll_requested)


func _build_left_panel() -> void:
	var panel: PanelContainer = UiKit.make_panel(UiKit.COLOR_PANEL, 10, 10, 10)
	panel.position = Vector2(14.0, 14.0)
	panel.custom_minimum_size = Vector2(286.0, 0.0)
	_hud_root.add_child(panel)
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	panel.add_child(vbox)

	# Büyük sıralama: "5 / 8"
	var position_row: HBoxContainer = HBoxContainer.new()
	position_row.add_theme_constant_override("separation", 6)
	var p_label: Label = UiKit.make_label("P", 22, UiKit.COLOR_TEXT_DIM, true)
	p_label.size_flags_vertical = Control.SIZE_SHRINK_END
	position_row.add_child(p_label)
	_position_label = UiKit.make_label("-", 44, UiKit.COLOR_PLAYER, true)
	position_row.add_child(_position_label)
	_position_total_label = UiKit.make_label("/ %d" % cars.size(), 22, UiKit.COLOR_TEXT_DIM, true)
	_position_total_label.size_flags_vertical = Control.SIZE_SHRINK_END
	position_row.add_child(_position_total_label)
	vbox.add_child(position_row)

	# Tur | süre barı
	var lap_bar: PanelContainer = PanelContainer.new()
	lap_bar.add_theme_stylebox_override("panel", UiKit.make_style(Color(0.04, 0.05, 0.07, 0.9), 5, UiKit.COLOR_ACCENT, 0, 10, 4))
	var lap_row: HBoxContainer = HBoxContainer.new()
	lap_row.add_theme_constant_override("separation", 10)
	_lap_label = UiKit.make_label("TUR 1/%d" % total_laps, 16, UiKit.COLOR_TEXT, true)
	_lap_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lap_row.add_child(_lap_label)
	lap_row.add_child(UiKit.make_label("|", 16, UiKit.COLOR_TEXT_DIM))
	_lap_timer_label = UiKit.make_label("0:00.00", 16, UiKit.COLOR_PLAYER, true)
	lap_row.add_child(_lap_timer_label)
	lap_bar.add_child(lap_row)
	vbox.add_child(lap_bar)

	# Canlı sıralama kulesi (tüm satırlar önceden oluşturulur, yalnızca içerik güncellenir).
	var tower: VBoxContainer = VBoxContainer.new()
	tower.add_theme_constant_override("separation", 2)
	vbox.add_child(tower)
	for i: int in range(cars.size()):
		if i == TOWER_COMPACT_TOP:
			_tower_separator = UiKit.make_label("· · ·", 11, UiKit.COLOR_TEXT_DIM, true)
			_tower_separator.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			tower.add_child(_tower_separator)
		tower.add_child(_create_tower_row())

	# Pist bilgisi + aktif pilot rozeti (ör. "EFSANEVİ • M. Verstappen")
	var info_row: HBoxContainer = HBoxContainer.new()
	info_row.add_theme_constant_override("separation", 6)
	_track_info_label = UiKit.make_label("%s  •  %s" % [String(track_data.get("name", "")), String(track_data.get("country", ""))], 12, UiKit.COLOR_TEXT_DIM, true)
	_track_info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_track_info_label.clip_text = true
	info_row.add_child(_track_info_label)
	if not _driver_data.is_empty():
		var rarity: int = int(_driver_data.get("rarity", 0))
		var badge: PanelContainer = PanelContainer.new()
		badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		badge.add_theme_stylebox_override("panel", UiKit.make_style(GameConstants.get_rarity_color(rarity), 4, UiKit.COLOR_TRANSPARENT, 0, 6, 1))
		badge.add_child(UiKit.make_label("%s • %s" % [SkillCardDatabase.get_rarity_label(rarity), DriverDatabase.get_short_display_name(_driver_data)], 10, Color(0.05, 0.05, 0.07), true))
		info_row.add_child(badge)
	vbox.add_child(info_row)
	var mode_label: Label = _make_mode_badge_label()
	if mode_label != null:
		vbox.add_child(mode_label)


func _create_tower_row() -> PanelContainer:
	var row: PanelContainer = PanelContainer.new()
	row.add_theme_stylebox_override("panel", _style_row_normal)
	row.custom_minimum_size = Vector2(0.0, 22.0)
	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 6)
	row.add_child(hbox)
	var position_label: Label = UiKit.make_label("1", 13, UiKit.COLOR_TEXT, true)
	position_label.custom_minimum_size = Vector2(22.0, 0.0)
	position_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hbox.add_child(position_label)
	var strip: ColorRect = ColorRect.new()
	strip.custom_minimum_size = Vector2(4.0, 16.0)
	strip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hbox.add_child(strip)
	var name_label: Label = UiKit.make_label("", 13, UiKit.COLOR_TEXT, true)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.clip_text = true
	hbox.add_child(name_label)
	# Aşama 12: GP lastik harfi [S]/[M]/[H] veya PİT etiketi.
	var tire_label: Label = UiKit.make_label("", 11, UiKit.COLOR_TEXT_DIM, true)
	tire_label.custom_minimum_size = Vector2(30.0 if _is_gp else 0.0, 0.0)
	tire_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hbox.add_child(tire_label)
	var gap_label: Label = UiKit.make_label("", 12, UiKit.COLOR_TEXT_DIM, true)
	gap_label.custom_minimum_size = Vector2(66.0, 0.0)
	gap_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hbox.add_child(gap_label)
	_tower_rows.append({
		"row": row, "position": position_label, "strip": strip, "name": name_label, "tire": tire_label, "gap": gap_label, "player_style": false,
	})
	return row


func _build_lights_panel() -> void:
	_lights_panel = PanelContainer.new()
	_lights_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lights_panel.set_anchor(SIDE_LEFT, 0.5)
	_lights_panel.set_anchor(SIDE_RIGHT, 0.5)
	_lights_panel.offset_left = -150.0
	_lights_panel.offset_right = 150.0
	_lights_panel.offset_top = 18.0
	_lights_panel.offset_bottom = 112.0
	_lights_panel.add_theme_stylebox_override("panel", UiKit.make_style(Color(0.03, 0.03, 0.04, 0.92), 10, UiKit.COLOR_BORDER, 1, 14, 12))
	var row: HBoxContainer = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	var lights_box: VBoxContainer = VBoxContainer.new()
	lights_box.add_theme_constant_override("separation", 6)
	lights_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lights_panel.add_child(lights_box)
	lights_box.add_child(row)
	# Kalkış tepkisi: ışıklar sönünce Atak (erken basma = patinaj).
	var launch_hint: Label = UiKit.make_label("IŞIKLAR SÖNÜNCE  W / ↑", 12, UiKit.COLOR_TEXT_DIM, true)
	launch_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lights_box.add_child(launch_hint)
	for i: int in range(5):
		var bulb: Panel = Panel.new()
		bulb.custom_minimum_size = Vector2(40.0, 40.0)
		bulb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bulb.add_theme_stylebox_override("panel", _style_bulb_off)
		row.add_child(bulb)
		_light_bulbs.append(bulb)
	_hud_root.add_child(_lights_panel)


## Alt sağ: Aktif Yetenekler Paneli (GP sayacı, kart sayısı, nadirlik rozetleri, süreli buff barları).
func _build_skills_panel() -> void:
	_skills_panel = PanelContainer.new()
	_skills_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skills_panel.set_anchor(SIDE_LEFT, 1.0)
	_skills_panel.set_anchor(SIDE_RIGHT, 1.0)
	_skills_panel.set_anchor(SIDE_TOP, 0.0)
	_skills_panel.set_anchor(SIDE_BOTTOM, 0.0)
	_skills_panel.offset_left = -266.0
	_skills_panel.offset_right = -14.0
	_skills_panel.offset_top = 276.0
	_skills_panel.offset_bottom = 322.0
	_skills_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_skills_panel.grow_vertical = Control.GROW_DIRECTION_END
	_skills_panel.add_theme_stylebox_override("panel", UiKit.make_style(Color(0.06, 0.07, 0.09, 0.84), 10, UiKit.COLOR_BORDER, 1, 10, 8))
	_hud_root.add_child(_skills_panel)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 5)
	_skills_panel.add_child(vbox)

	_gp_card_label = UiKit.make_label("", 12, UiKit.COLOR_PLAYER, true)
	_gp_card_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gp_card_label.visible = _is_gp
	vbox.add_child(_gp_card_label)

	var header: HBoxContainer = HBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(header)
	var title: Label = UiKit.make_label("AKTİF YETENEKLER", 11, UiKit.COLOR_TEXT_DIM, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_card_count_label = UiKit.make_label("KARTLAR: 0", 12, UiKit.COLOR_TEXT, true)
	header.add_child(_card_count_label)

	_card_badges_row = HBoxContainer.new()
	_card_badges_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_badges_row.add_theme_constant_override("separation", 3)
	vbox.add_child(_card_badges_row)
	_card_empty_hint = UiKit.make_label("Kart kapısından geç, yetenek seç", 11, UiKit.COLOR_TEXT_DIM)
	_card_effect_label = UiKit.make_label("", 11, UiKit.COLOR_OVERTAKE, true)
	_card_effect_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card_effect_label.custom_minimum_size = Vector2(220.0, 0.0)
	_card_effect_label.visible = false
	vbox.add_child(_card_empty_hint)
	vbox.add_child(_card_effect_label)
	_ers_label = UiKit.make_label("", 13, UiKit.COLOR_SLIPSTREAM, true)
	_ers_label.visible = false
	vbox.add_child(_ers_label)

	# Süreli buff satır havuzu (her karede yeniden oluşturulmaz).
	for i: int in range(TIMED_ROW_POOL):
		var row: VBoxContainer = VBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 1)
		row.visible = false
		var label: Label = UiKit.make_label("", 11, UiKit.COLOR_TEXT, true)
		row.add_child(label)
		var fill: StyleBoxFlat = UiKit.make_style(UiKit.COLOR_OVERTAKE, 2, UiKit.COLOR_TRANSPARENT, 0, 0, 0)
		var bar: ProgressBar = ProgressBar.new()
		bar.min_value = 0.0
		bar.max_value = 1.0
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0.0, 4.0)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.add_theme_stylebox_override("background", UiKit.make_style(Color(0.0, 0.0, 0.0, 0.55), 2, UiKit.COLOR_TRANSPARENT, 0, 0, 0))
		bar.add_theme_stylebox_override("fill", fill)
		row.add_child(bar)
		vbox.add_child(row)
		_timed_rows.append({"row": row, "label": label, "bar": bar, "fill": fill, "text": ""})
	_refresh_card_badges()


## Kart sayısı ve son seçilen kartların nadirlik renkli küçük rozetleri (yalnızca kart eklenince yenilenir).
func _refresh_card_badges() -> void:
	if card_manager == null or _card_badges_row == null:
		return
	if card_manager.get_card_count() == _shown_card_count:
		return
	var cards_collected: Array[Dictionary] = card_manager.get_collected_cards()
	_shown_card_count = cards_collected.size()
	_card_count_label.text = "KARTLAR: %d" % _shown_card_count
	_card_empty_hint.visible = _shown_card_count == 0
	_card_badges_row.visible = _shown_card_count > 0
	for child: Node in _card_badges_row.get_children():
		_card_badges_row.remove_child(child)
		child.queue_free()
	var start: int = maxi(cards_collected.size() - SKILL_BADGE_LIMIT, 0)
	for i: int in range(start, cards_collected.size()):
		var card: Dictionary = cards_collected[i]
		var color: Color = card.get("rarity_color", UiKit.COLOR_TEXT_DIM)
		var badge: PanelContainer = PanelContainer.new()
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.add_theme_stylebox_override("panel", UiKit.make_style(color, 4, UiKit.COLOR_TRANSPARENT, 0, 4, 1))
		badge.add_child(UiKit.make_label(String(card.get("short", "?")), 10, Color(0.05, 0.05, 0.07), true))
		_card_badges_row.add_child(badge)


func _update_skills_panel() -> void:
	if card_manager == null or _skills_panel == null:
		return
	_refresh_card_badges()   # yalnızca kart sayısı değiştiyse yeniden çizer
	if _is_gp:
		var gp_text: String = _get_gp_card_text()
		if _gp_card_label.text != gp_text:
			_gp_card_label.text = gp_text
			_gp_card_label.add_theme_color_override("font_color", UiKit.COLOR_SUCCESS if gp_text.begins_with("BU TUR") else UiKit.COLOR_PLAYER)

	_update_card_effect_label()
	_update_ers_label()
	var effects: Array[Dictionary] = card_manager.timed_effects
	for i: int in range(_timed_rows.size()):
		var row_data: Dictionary = _timed_rows[i]
		var row: VBoxContainer = row_data["row"]
		if i >= effects.size():
			if row.visible:
				row.visible = false
			continue
		var effect: Dictionary = effects[i]
		row.visible = true
		var remaining: float = maxf(float(effect["remaining"]), 0.0)
		var text: String = "%s • %.1fs" % [String(effect["label"]), remaining]
		if String(row_data["text"]) != text:
			row_data["text"] = text
			(row_data["label"] as Label).text = text
		var color: Color = effect.get("color", UiKit.COLOR_OVERTAKE)
		(row_data["fill"] as StyleBoxFlat).bg_color = color
		(row_data["bar"] as ProgressBar).value = remaining / maxf(float(effect["duration"]), 0.01)


func _build_pause_panel() -> Control:
	var overlay: ColorRect = ColorRect.new()
	overlay.color = Color(0.0, 0.0, 0.0, 0.55)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.visible = false

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	var panel: PanelContainer = UiKit.make_panel(UiKit.COLOR_PANEL_SOLID, 14, 28, 22)
	panel.custom_minimum_size = Vector2(340.0, 0.0)
	center.add_child(panel)
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)
	var title: Label = UiKit.make_label("DURAKLATILDI", 24, UiKit.COLOR_TEXT, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)
	var info: Label = UiKit.make_label("%s  •  %d tur" % [String(track_data.get("name", "")), total_laps], 12, UiKit.COLOR_TEXT_DIM)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(info)
	vbox.add_child(UiKit.make_button("Devam Et", func() -> void: _set_paused(false), true, 15, 42.0))
	if online_mode:
		var online_info: Label = UiKit.make_label("Online yarış durmaz — aracın sürmeye devam eder.", 12, UiKit.COLOR_TEXT_DIM)
		online_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vbox.add_child(online_info)
	else:
		vbox.add_child(UiKit.make_button("Yarışı Yeniden Başlat", _restart_race, false, 15, 42.0))
	if _is_gp:
		_pause_save_button = UiKit.make_button("Yarışı Kaydet ve Ana Menüye Dön", _save_and_exit_gp, false, 15, 42.0)
		vbox.add_child(_pause_save_button)
	vbox.add_child(UiKit.make_button("Yarıştan Çık (Lobiden Ayrıl)" if online_mode else "Ana Menüye Dön", _go_to_menu, false, 15, 42.0))
	return overlay


func _show_results() -> void:
	if _results_panel != null:
		_results_panel.queue_free()
	var overlay: ColorRect = ColorRect.new()
	overlay.color = Color(0.0, 0.0, 0.0, 0.6)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_results_panel = overlay
	_hud_root.add_child(overlay)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	var panel: PanelContainer = PanelContainer.new()
	var panel_style: StyleBoxFlat = GameTheme.make_style(Color(0.07, 0.08, 0.10, 0.97), 6, UiKit.COLOR_ACCENT, 0, 24, 16)
	panel_style.border_width_top = 4
	panel_style.shadow_color = Color(0, 0, 0, 0.6)
	panel_style.shadow_size = 24
	panel.add_theme_stylebox_override("panel", panel_style)
	panel.custom_minimum_size = Vector2(1060.0, 0.0)
	center.add_child(panel)
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	var player_result: Dictionary = {}
	for result: Dictionary in _results:
		if result["car"] == player:
			player_result = result
	# Oyun arayüzü: büyük bitiş sırası + karar yazısı + ilk 3 podyumu.
	vbox.add_child(_build_results_hero(int(player_result.get("position", 0))))
	UiFx.enter(panel, 0.0, 0.3)

	# Oyuncu özeti
	var summary: HBoxContainer = HBoxContainer.new()
	summary.add_theme_constant_override("separation", 10)
	var position_value: int = int(player_result.get("position", 0))
	summary.add_child(_make_summary_tile("BİTİŞ SIRASI", "P%d / %d" % [position_value, cars.size()], PODIUM_COLORS[position_value - 1] if position_value >= 1 and position_value <= 3 else UiKit.COLOR_PLAYER))
	summary.add_child(_make_summary_tile("TOPLAM SÜRE", UiKit.format_total_time(float(player_result.get("time", 0.0))), UiKit.COLOR_TEXT))
	summary.add_child(_make_summary_tile("EN İYİ TUR", UiKit.format_lap_time(player.best_lap_time), Color(0.75, 0.35, 1.0)))
	summary.add_child(_make_summary_tile("SOLLAMA", "%d" % player.overtakes_made, UiKit.COLOR_SUCCESS))
	var collected: Array[Dictionary] = []
	if card_manager != null:
		collected = card_manager.get_collected_cards()
	summary.add_child(_make_summary_tile("KARTLAR", "%d" % collected.size(), SkillCardDatabase.get_category_color(SkillCardDatabase.CATEGORY_CUMULATIVE)))
	if not _driver_data.is_empty():
		var driver_rarity: int = int(_driver_data.get("rarity", 0))
		summary.add_child(_make_summary_tile("PİLOT • %s" % SkillCardDatabase.get_rarity_label(driver_rarity),
			DriverDatabase.get_short_display_name(_driver_data), GameConstants.get_rarity_color(driver_rarity)))
	vbox.add_child(summary)

	# Tam sıralama tablosu (solda) + KAZANILAN ÖDÜLLER (sağda); 720p'ye sığar.
	var table_max_height: float = 220.0 if not collected.is_empty() else 280.0
	var middle: HBoxContainer = HBoxContainer.new()
	middle.add_theme_constant_override("separation", 12)
	vbox.add_child(middle)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0.0, minf(float(_results.size()) * 27.0 + 30.0, table_max_height))
	middle.add_child(scroll)
	middle.add_child(_build_rewards_box())
	if not completed_missions_this_race.is_empty():
		vbox.add_child(_build_completed_missions_row())
	var table: VBoxContainer = VBoxContainer.new()
	table.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	table.add_theme_constant_override("separation", 2)
	scroll.add_child(table)
	table.add_child(_make_result_row("P", "PİLOT", "TAKIM", "SÜRE / FARK", "EN İYİ TUR", UiKit.COLOR_TEXT_DIM, Color(0, 0, 0, 0), false, true))

	var winner_time: float = float(_results[0]["time"]) if not _results.is_empty() else 0.0
	for result: Dictionary in _results:
		var car: F1Car = result["car"]
		var position_number: int = int(result["position"])
		var time_text: String
		if position_number == 1:
			time_text = UiKit.format_total_time(float(result["time"]))
		else:
			time_text = "+%.3f" % (float(result["time"]) - winner_time)
		if bool(result["estimated"]):
			time_text += " (tah.)"
		if bool(result.get("dnf", false)):
			time_text = "DNF • %s" % car.retire_reason
		elif float(result.get("penalty", 0.0)) > 0.0:
			time_text += " (+20.0 sn Tek Hamur Cezası)"
		var color: Color = UiKit.COLOR_TEXT
		if position_number <= 3:
			color = PODIUM_COLORS[position_number - 1]
		table.add_child(_make_result_row("%d" % position_number, "%s  %s" % [car.short_name, car.driver_name], car.team_name,
			time_text, UiKit.format_lap_time(float(result["best_lap"])), color, car.team_color, car == player, false))

	if _is_gp:
		vbox.add_child(_build_gp_strategy_summary())
		if not _season_summary.is_empty():
			vbox.add_child(_build_season_result_line())
	vbox.add_child(_build_card_summary(collected))

	# Oyun arayüzü: tek belirgin ana eylem (sağda, büyük), diğerleri ikincil.
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override("separation", 10)
	var menu: Button = UiKit.make_button("Ana Menü", _go_to_menu, false, 15, 46.0)
	menu.custom_minimum_size.x = 150.0
	buttons.add_child(menu)
	var crate_count: int = (_rewards.get("crates_earned", []) as Array).size() if not _rewards.is_empty() else 0
	var shop_text: String = "Kutuları Aç (%d)" % GameState.get_total_owned_crates() if GameState.get_total_owned_crates() > 0 else "Mağaza"
	var shop: Button = UiKit.make_button(shop_text, _go_to_shop, false, 15, 46.0)
	if crate_count > 0:
		GameTheme.apply_button_style(shop, GameTheme.Kind.GOLD)
	shop.custom_minimum_size.x = 190.0
	buttons.add_child(shop)
	var is_career: bool = bool(_progression.get("is_career", false))
	var passed: bool = bool(_progression.get("career_passed", false))
	var has_next: bool = passed and int(_progression.get("next_stage", 0)) <= CareerDatabase.TOTAL_STAGES
	if online_mode:
		var lobby_button: Button = UiKit.make_button("LOBİYE DÖN  ▶", _go_to_menu, true, 17, 52.0)
		lobby_button.custom_minimum_size.x = 240.0
		buttons.add_child(lobby_button)
	elif not _season_summary.is_empty():
		buttons.add_child(UiKit.make_button("Tekrar Yarış", _race_again, false, 15, 46.0))
		var season_button: Button = UiKit.make_button("SEZON EKRANINA DÖN  ▶", _go_to_season, true, 17, 52.0)
		season_button.custom_minimum_size.x = 260.0
		buttons.add_child(season_button)
	elif has_next:
		buttons.add_child(UiKit.make_button("Tekrar Yarış", _race_again, false, 15, 46.0))
		var next_button: Button = UiKit.make_button("SONRAKİ AŞAMA %d  ▶" % int(_progression["next_stage"]), _start_next_stage, true, 17, 52.0)
		next_button.custom_minimum_size.x = 260.0
		buttons.add_child(next_button)
	elif is_career and not passed:
		var retry: Button = UiKit.make_button("TEKRAR DENE  ↻", _restart_race, true, 17, 52.0)
		retry.custom_minimum_size.x = 240.0
		buttons.add_child(retry)
	else:
		var again: Button = UiKit.make_button("TEKRAR YARIŞ  ▶", _race_again, true, 17, 52.0)
		again.custom_minimum_size.x = 240.0
		buttons.add_child(again)
	vbox.add_child(buttons)


## Oyun arayüzü: sonuç ekranının üstü — büyük "P3", karar yazısı ("PODYUM!"), pist bilgisi ve ilk 3 podyumu.
func _build_results_hero(position_value: int) -> Control:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	var color: Color = PODIUM_COLORS[position_value - 1] if position_value >= 1 and position_value <= 3 else UiKit.COLOR_TEXT
	var big: Label = UiKit.make_label("P%d" % position_value, 64, color, true)
	big.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(big)
	var texts: VBoxContainer = VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	texts.add_theme_constant_override("separation", -2)
	var verdict: String = "YARIŞ BİTTİ"
	var verdict_color: Color = UiKit.COLOR_TEXT
	if position_value == 1:
		verdict = "KAZANDIN!"
		verdict_color = PODIUM_COLORS[0]
	elif position_value <= 3 and position_value >= 1:
		verdict = "PODYUM!"
		verdict_color = PODIUM_COLORS[position_value - 1]
	if bool(_progression.get("is_career", false)):
		if bool(_progression.get("career_passed", false)):
			verdict += "  •  AŞAMA %d GEÇİLDİ" % int(_progression.get("career_stage", 0))
			verdict_color = UiKit.COLOR_SUCCESS if position_value > 3 else verdict_color
		else:
			verdict = "HEDEF KAÇIRILDI  •  %s gerekiyordu" % CareerDatabase.get_pass_text(_career_stage_data)
			verdict_color = UiKit.COLOR_BRAKE
	texts.add_child(UiKit.make_label(verdict, 30, verdict_color, true))
	texts.add_child(UiKit.make_label("%s  •  %s  •  %d tur  •  %d araç" % [
		String(track_data.get("name", "")), String(track_data.get("country", "")), total_laps, cars.size()], 14, UiKit.COLOR_TEXT_DIM))
	row.add_child(texts)

	# İlk 3 podyumu: 2 - 1 - 3 basamakları.
	var podium: HBoxContainer = HBoxContainer.new()
	podium.add_theme_constant_override("separation", 4)
	podium.alignment = BoxContainer.ALIGNMENT_END
	for place: int in [2, 1, 3]:
		if place > _results.size():
			continue
		var car: F1Car = _results[place - 1]["car"]
		var step: VBoxContainer = VBoxContainer.new()
		step.alignment = BoxContainer.ALIGNMENT_END
		step.add_theme_constant_override("separation", 2)
		var name_label: Label = UiKit.make_label(car.short_name, 14, Color.WHITE if car != player else UiKit.COLOR_PLAYER, true)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		step.add_child(name_label)
		var block: PanelContainer = PanelContainer.new()
		var block_style: StyleBoxFlat = GameTheme.make_style(Color(PODIUM_COLORS[place - 1], 0.9), 2, car.team_color, 0, 6, 2)
		block_style.border_width_top = 4
		block.add_theme_stylebox_override("panel", block_style)
		block.custom_minimum_size = Vector2(64, [0, 58, 42, 30][place])
		var number: Label = UiKit.make_label("%d" % place, 20, Color(0.08, 0.08, 0.1), true)
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		block.add_child(number)
		step.add_child(block)
		podium.add_child(step)
	row.add_child(podium)
	if position_value >= 1 and position_value <= 3:
		AudioManager.play_ui_reward()
	return row


## Sonuç ekranı: KAZANILAN ÖDÜLLER (Para dökümü, Elmas, ücretsiz kutu rozetleri).
func _build_rewards_box() -> Control:
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(290.0, 0.0)
	var style: StyleBoxFlat = UiKit.make_style(Color(0.10, 0.09, 0.05), 10, UiKit.COLOR_PLAYER.darkened(0.2), 2, 14, 10)
	style.shadow_color = Color(1.0, 0.8, 0.2, 0.18)
	style.shadow_size = 8
	panel.add_theme_stylebox_override("panel", style)
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	panel.add_child(vbox)
	vbox.add_child(UiKit.make_label("KAZANILAN ÖDÜLLER", 14, UiKit.COLOR_PLAYER, true))
	if _rewards.is_empty():
		vbox.add_child(UiKit.make_label("Ödül hesaplanmadı.", 12, UiKit.COLOR_TEXT_DIM))
		return panel

	vbox.add_child(_make_reward_line("Sıralama (P%d)" % int(_rewards.get("finish_position", 0)), int(_rewards.get("base_coins", 0))))
	vbox.add_child(_make_reward_line("Sollama", int(_rewards.get("overtake_coins", 0))))
	if int(_rewards.get("fastest_lap_coins", 0)) > 0:
		vbox.add_child(_make_reward_line("En Hızlı Tur", int(_rewards.get("fastest_lap_coins", 0))))
	if int(_rewards.get("league_bonus_coins", 0)) != 0:
		vbox.add_child(_make_reward_line("Lig Bonusu (x%.2f)" % float(_rewards.get("league_multiplier", 1.0)), int(_rewards.get("league_bonus_coins", 0))))
	if int(_rewards.get("vip_bonus_coins", 0)) > 0:
		vbox.add_child(_make_reward_line("VIP Bonusu (x%.2f)" % float(_rewards.get("vip_multiplier", 1.0)), int(_rewards.get("vip_bonus_coins", 0))))
	var line: ColorRect = ColorRect.new()
	line.color = UiKit.COLOR_BORDER
	line.custom_minimum_size = Vector2(0.0, 1.0)
	vbox.add_child(line)

	var totals: HBoxContainer = HBoxContainer.new()
	totals.add_theme_constant_override("separation", 12)
	# Oyun arayüzü: toplam para sayarak artar (tıkırtı sesiyle).
	var coin_total: Label = UiKit.make_label("+0", 24, Color(1.0, 0.78, 0.2), true)
	totals.add_child(coin_total)
	totals.add_child(UiKit.make_label("Para", 16, Color(1.0, 0.78, 0.2), true))
	UiFx.count_up(coin_total, 0, int(_rewards.get("total_coins", 0)), 1.2, "+", "", true)
	var diamonds: int = int(_rewards.get("diamonds", 0))
	if diamonds > 0:
		totals.add_child(UiKit.make_label("+%d Elmas" % diamonds, 20, Color(0.35, 0.8, 1.0), true))
	vbox.add_child(totals)

	for progress_line: Control in _build_progression_lines():
		vbox.add_child(progress_line)
	var crates: Array = _rewards.get("crates_earned", [])
	vbox.add_child(UiKit.make_label("ÜCRETSİZ KUTULAR (%d)" % crates.size(), 11, UiKit.COLOR_TEXT_DIM, true))
	if crates.is_empty():
		vbox.add_child(UiKit.make_label("Bu yarışta kutu çıkmadı.", 11, UiKit.COLOR_TEXT_DIM))
	else:
		var flow: HFlowContainer = HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 4)
		flow.add_theme_constant_override("v_separation", 4)
		for crate_id: Variant in crates:
			var crate: Dictionary = CrateManager.get_crate_by_id(String(crate_id))
			var accent: Color = crate.get("accent", UiKit.COLOR_TEXT)
			var chip: PanelContainer = PanelContainer.new()
			chip.add_theme_stylebox_override("panel", UiKit.make_style(Color(accent.r, accent.g, accent.b, 0.18), 4, accent, 1, 6, 2))
			chip.add_child(UiKit.make_label(String(crate.get("name", crate_id)), 11, UiKit.COLOR_TEXT, true))
			flow.add_child(chip)
		vbox.add_child(flow)
	return panel


func _make_reward_line(caption: String, amount: int) -> Control:
	var row: HBoxContainer = HBoxContainer.new()
	var label: Label = UiKit.make_label(caption, 12, UiKit.COLOR_TEXT)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	row.add_child(UiKit.make_label("+%s" % UiKit.format_number(amount), 12, Color(1.0, 0.78, 0.2), true))
	return row


## Yarış sonu ödülleri (yalnızca 1 kez): en hızlı tur tespiti, hesap, hesaba aktarma.
func _claim_race_rewards(player_position: int) -> void:
	if rewards_claimed:
		return
	rewards_claimed = true
	var player_best: float = player.best_lap_time
	var had_fastest_lap: bool = player_best > 0.0
	for car: F1Car in cars:
		if car != player and car.best_lap_time > 0.0 and car.best_lap_time < player_best:
			had_fastest_lap = false
	var summary: Dictionary = {
		"mode": "gp" if _is_gp else "normal",
		"finish_position": player_position,
		"car_count": cars.size(),
		"total_laps": total_laps,
		"overtake_count": player.overtakes_made,
		"had_fastest_lap": had_fastest_lap,
	}
	_rewards = RaceRewardCalculator.calculate_rewards(summary, GameState.get_vip_bonuses(), GameState.get_current_league())
	GameState.apply_race_rewards(_rewards)
	# Aşama 11: kupa, lig ve kariyer aşaması ilerlemesi (online yarış kupa / kariyer vermez).
	if online_mode:
		_progression = {}
	else:
		_progression = GameState.record_progression_after_race(race_config, player_position, cars.size())
	# Aşama 10: yarış sonu görev ilerlemesi (tek seferlik blok).
	GameState.record_mission_progress("races_completed", 1)
	if player_position == 1:
		GameState.record_mission_progress("races_won", 1)
	if player_position <= 3:
		GameState.record_mission_progress("podium_finishes", 1)
	if had_fastest_lap:
		GameState.record_mission_progress("fastest_laps", 1)


# ==============================================================================
# KARİYER & LİG (Aşama 11)
# ==============================================================================
## Sol üst HUD: "KARİYER AŞAMA X/30 • HEDEF: İLK Y", boss için altın, lig için "BRONZ LİGİ • 5 TUR".
func _make_mode_badge_label() -> Label:
	var race_type: String = String(race_config.get("race_type", ""))
	if race_type == "career" and not _career_stage_data.is_empty():
		if bool(_career_stage_data.get("is_boss", false)):
			var boss: Dictionary = DriverDatabase.get_driver_by_id(String(_career_stage_data["boss_driver_id"]))
			var boss_name: String = DriverDatabase.get_short_display_name(boss) if not boss.is_empty() else "Boss"
			return UiKit.make_label("★ BOSS: %s • HEDEF: 1. SIRA" % boss_name, 12, Color(1.0, 0.8, 0.18), true)
		return UiKit.make_label("KARİYER %d/%d • HEDEF: %s • RAKİP: %s" % [int(_career_stage_data["stage"]), CareerDatabase.TOTAL_STAGES,
			CareerDatabase.get_pass_text(_career_stage_data), _ai_skill_badge()], 12, UiKit.COLOR_PLAYER, true)
	if race_type == "league":
		var league: Dictionary = GameState.get_current_league()
		return UiKit.make_label("%s LİGİ • %d TUR • RAKİP: %s" % [_upper_tr(String(league.get("name", ""))), total_laps, _ai_skill_badge()], 12, league.get("color", UiKit.COLOR_TEXT), true)
	return null


## turn-physics: rakip AI sürüş becerisi seviyesi (büyük harf, ör. "İMMORTAL").
func _ai_skill_badge() -> String:
	return _upper_tr(F1AIDriver.get_skill_level_name(float(_grid_options.get("ai_skill", F1AIDriver.DEFAULT_SKILL))))


## Ödül kutusu: kupa değişimi, lig yükselme şeridi, kariyer sonucu.
func _build_progression_lines() -> Array[Control]:
	var lines: Array[Control] = []
	if _progression.is_empty():
		return lines
	var delta: int = int(_progression.get("trophy_delta", 0))
	var trophy_color: Color = UiKit.COLOR_SUCCESS if delta > 0 else (UiKit.COLOR_BRAKE if delta < 0 else UiKit.COLOR_TEXT_DIM)
	lines.append(UiKit.make_label("%+d Kupa  (toplam %d)" % [delta, int(_progression.get("new_trophies", 0))], 15, trophy_color, true))
	if bool(_progression.get("league_promoted", false)):
		var banner: PanelContainer = PanelContainer.new()
		banner.add_theme_stylebox_override("panel", UiKit.make_style(Color(1.0, 0.8, 0.18), 6, UiKit.COLOR_TRANSPARENT, 0, 8, 3))
		banner.add_child(UiKit.make_label("★ YENİ LİGE YÜKSELDİN: %s! ★" % _upper_tr(String(_progression.get("new_league_name", ""))), 12, Color(0.1, 0.07, 0.0), true))
		lines.append(banner)
	elif bool(_progression.get("league_demoted", false)):
		lines.append(UiKit.make_label("Lig düştü: %s" % String(_progression.get("new_league_name", "")), 12, UiKit.COLOR_BRAKE, true))
	if bool(_progression.get("is_career", false)):
		if bool(_progression.get("career_passed", false)):
			lines.append(UiKit.make_label("AŞAMA %d GEÇİLDİ!" % int(_progression.get("career_stage", 0)), 14, UiKit.COLOR_SUCCESS, true))
			if bool(_progression.get("career_first_clear", false)):
				var rewards_label: Label = UiKit.make_label("İlk geçiş: %s" % MissionDatabase.format_rewards(_progression.get("first_clear_rewards", {})), 11, UiKit.COLOR_PLAYER)
				rewards_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				lines.append(rewards_label)
		else:
			lines.append(UiKit.make_label("HEDEF KAÇIRILDI (Tekrar Dene)  •  Hedef: %s" % CareerDatabase.get_pass_text(_career_stage_data), 12, UiKit.COLOR_BRAKE, true))
	return lines


func _start_next_stage() -> void:
	GameState.launch_race(GameState.make_career_race_config(int(_progression.get("next_stage", 1))))


func _upper_tr(text: String) -> String:
	return text.replace("i", "İ").replace("ı", "I").to_upper()


# ==============================================================================
# GP LASTİK & PİT STOP (Aşama 12)
# ==============================================================================
## Aşama 13 bayrak sistemi bunu genişletir; Aşama 12'de her zaman Yeşil.
func _get_current_flag() -> int:
	return _race_control.current_flag if _race_control != null else GameConstants.FlagState.GREEN


## Oyun arayüzü: GP dışı yarışlarda start öncesi tanıtım kartı (BAŞLA → 5 kırmızı ışık).
func _open_race_intro() -> void:
	race_state = RaceState.SETUP
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 12
	add_child(layer)
	var race_type: String = String(race_config.get("race_type", ""))
	var mode_title: String = "HIZLI YARIŞ"
	var mode_color: Color = UiKit.COLOR_ACCENT
	var target: String = ""
	if race_type == "career" and not _career_stage_data.is_empty():
		mode_title = "KARİYER  •  AŞAMA %d / %d  •  %s" % [int(_career_stage_data["stage"]), CareerDatabase.TOTAL_STAGES, _upper_tr(String(_career_stage_data["title"]))]
		target = "%s bitir" % CareerDatabase.get_pass_text(_career_stage_data)
		if bool(_career_stage_data.get("is_boss", false)):
			mode_color = Color(1.0, 0.8, 0.18)
			var boss: Dictionary = DriverDatabase.get_driver_by_id(String(_career_stage_data["boss_driver_id"]))
			mode_title = "★ BOSS YARIŞI: %s  •  AŞAMA %d" % [_upper_tr(String(boss.get("name", "Boss"))), int(_career_stage_data["stage"])]
	elif race_type == "time_trial":
		mode_title = "ZAMANA KARŞI"
		mode_color = TimeTrialController.COLOR_RECORD
		var best: float = GameState.get_time_trial_best(String(track_data.get("id", "")))
		target = "Rekoru kır: %s" % UiKit.format_lap_time(best) if best > 0.0 else "İlk geçerli turunla rekor koy"
	elif race_type == "league":
		var league: Dictionary = GameState.get_current_league()
		mode_title = "%s LİGİ  •  HIZLI LİG YARIŞI" % _upper_tr(String(league.get("name", "")))
		mode_color = league.get("color", UiKit.COLOR_ACCENT)
		target = "Kupa topla — ilk sıralar daha çok kazandırır"
	_intro_overlay = RaceIntroOverlay.new()
	layer.add_child(_intro_overlay)
	_intro_overlay.setup({
		"mode_title": mode_title,
		"mode_color": mode_color,
		"track": track_data,
		"laps": total_laps,
		"cars": cars.size(),
		"grid": player.grid_position if player != null else 1,
		"target": target,
		"rivals": "Yok — kendi hayaletin" if time_trial_mode else F1AIDriver.get_skill_level_name(float(_grid_options.get("ai_skill", F1AIDriver.DEFAULT_SKILL))),
		"laps_text": "Sınırsız" if time_trial_mode else "",
		"spline": spline,
	})
	_intro_overlay.start_requested.connect(func() -> void:
		_intro_overlay = null
		_begin_lights())


func _open_gp_briefing() -> void:
	race_state = RaceState.SETUP
	_gp_layer = CanvasLayer.new()
	_gp_layer.layer = 12
	add_child(_gp_layer)
	_gp_overlay = GPPreRaceOverlay.new()
	_gp_layer.add_child(_gp_overlay)
	_gp_overlay.strategy_confirmed.connect(_on_gp_strategy_confirmed)
	_gp_overlay.setup_briefing(track_data, total_laps, player.grid_position, _driver_data, float(GameState.get_vip_bonuses().get("pit_speed_bonus", 0.0)))


func _on_gp_strategy_confirmed(starting_compound: int) -> void:
	player.configure_gp_tires(true, starting_compound, float(GameState.get_vip_bonuses().get("pit_speed_bonus", 0.0)))
	_refresh_gp_box()
	_begin_lights()


func _toggle_player_pit() -> void:
	if player == null or player.is_in_pit() or player.has_finished:
		return
	if player.pit_requested:
		player.cancel_pit_request()
	else:
		player.request_pit(player.next_pit_compound)
	_refresh_gp_box()


func _on_next_compound_pressed(compound: int) -> void:
	player.set_next_pit_compound(compound)
	_refresh_gp_box()


func _on_player_pit_completed(_car: F1Car, new_compound: int, duration: float) -> void:
	_pit_message_text = "PİT TAMAMLANDI (%.2f sn) • YENİ LASTİK: %s" % [duration, _upper_tr(TireStrategyManager.get_compound_name(new_compound))]
	_pit_message_until = race_time + 3.0
	_refresh_gp_box()


func _build_gp_hud() -> void:
	_gp_box = PanelContainer.new()
	_gp_box.set_anchor(SIDE_TOP, 1.0)
	_gp_box.set_anchor(SIDE_BOTTOM, 1.0)
	_gp_box.offset_left = 14.0
	_gp_box.offset_right = 344.0
	_gp_box.offset_top = -210.0
	_gp_box.offset_bottom = -44.0
	_gp_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_gp_box.add_theme_stylebox_override("panel", UiKit.make_style(Color(0.06, 0.07, 0.09, 0.88), 10, UiKit.COLOR_BORDER, 1, 10, 8))
	_hud_root.add_child(_gp_box)
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 5)
	_gp_box.add_child(vbox)

	var top: HBoxContainer = HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	_tire_ring = PanelContainer.new()
	_tire_ring.custom_minimum_size = Vector2(44.0, 44.0)
	_tire_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tire_ring_label = UiKit.make_label("M", 20, Color.WHITE, true)
	_tire_ring_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tire_ring_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tire_ring.add_child(_tire_ring_label)
	top.add_child(_tire_ring)
	var info: VBoxContainer = VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 2)
	_tire_name_label = UiKit.make_label("", 14, UiKit.COLOR_TEXT, true)
	info.add_child(_tire_name_label)
	_tire_health_fill = UiKit.make_style(UiKit.COLOR_SUCCESS, 3, UiKit.COLOR_TRANSPARENT, 0, 0, 0)
	_tire_health_bar = ProgressBar.new()
	_tire_health_bar.max_value = 100.0
	_tire_health_bar.show_percentage = false
	_tire_health_bar.custom_minimum_size = Vector2(0.0, 9.0)
	_tire_health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tire_health_bar.add_theme_stylebox_override("background", UiKit.make_style(Color(0.0, 0.0, 0.0, 0.55), 3, UiKit.COLOR_TRANSPARENT, 0, 0, 0))
	_tire_health_bar.add_theme_stylebox_override("fill", _tire_health_fill)
	info.add_child(_tire_health_bar)
	_tire_info_label = UiKit.make_label("", 11, UiKit.COLOR_TEXT_DIM, true)
	info.add_child(_tire_info_label)
	top.add_child(info)
	vbox.add_child(top)

	vbox.add_child(UiKit.make_label("SONRAKİ PİT LASTİĞİ", 10, UiKit.COLOR_TEXT_DIM, true))
	var choices: HBoxContainer = HBoxContainer.new()
	choices.add_theme_constant_override("separation", 4)
	for compound: int in [GameConstants.TireCompound.SOFT, GameConstants.TireCompound.MEDIUM, GameConstants.TireCompound.HARD]:
		var button: Button = UiKit.make_button("[%s] %s" % [TireStrategyManager.get_compound_short(compound), TireStrategyManager.get_compound_name(compound)], _on_next_compound_pressed.bind(compound), false, 11, 26.0)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		choices.add_child(button)
		_next_compound_buttons[compound] = button
	vbox.add_child(choices)
	_pit_button = UiKit.make_button("PİT İSTE [P]", _toggle_player_pit, true, 13, 32.0)
	vbox.add_child(_pit_button)
	_pit_plan_label = UiKit.make_label("", 11, Color(1.0, 0.6, 0.15), true)
	_pit_plan_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_pit_plan_label)

	_pit_strip = PanelContainer.new()
	_pit_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pit_strip.set_anchor(SIDE_LEFT, 0.5)
	_pit_strip.set_anchor(SIDE_RIGHT, 0.5)
	_pit_strip.offset_left = -260.0
	_pit_strip.offset_right = 260.0
	_pit_strip.offset_top = 170.0
	_pit_strip.offset_bottom = 206.0
	_pit_strip.add_theme_stylebox_override("panel", UiKit.make_style(Color(0.06, 0.07, 0.09, 0.92), 8, Color(1.0, 0.6, 0.15), 1, 14, 5))
	var strip_box: VBoxContainer = VBoxContainer.new()
	strip_box.add_theme_constant_override("separation", 3)
	_pit_strip.add_child(strip_box)
	_pit_strip_label = UiKit.make_label("", 14, Color(1.0, 0.65, 0.2), true)
	_pit_strip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	strip_box.add_child(_pit_strip_label)
	_pit_strip_bar = ProgressBar.new()
	_pit_strip_bar.max_value = 1.0
	_pit_strip_bar.show_percentage = false
	_pit_strip_bar.custom_minimum_size = Vector2(0.0, 5.0)
	_pit_strip_bar.add_theme_stylebox_override("background", UiKit.make_style(Color(0.0, 0.0, 0.0, 0.5), 2, UiKit.COLOR_TRANSPARENT, 0, 0, 0))
	_pit_strip_bar.add_theme_stylebox_override("fill", UiKit.make_style(Color(1.0, 0.6, 0.15), 2, UiKit.COLOR_TRANSPARENT, 0, 0, 0))
	strip_box.add_child(_pit_strip_bar)
	_pit_strip.visible = false
	_hud_root.add_child(_pit_strip)
	_refresh_gp_box()


func _refresh_gp_box() -> void:
	if _gp_box == null or player == null:
		return
	# Yalnızca durum değişince yeniden boya (her karede stil kurmak pahalıdır).
	var signature: String = "%d|%d|%s|%s" % [player.tire_compound, player.next_pit_compound, player.pit_requested, player.is_in_pit()]
	if signature == _gp_box_signature:
		return
	_gp_box_signature = signature
	var compound: int = player.tire_compound
	var color: Color = TireStrategyManager.get_compound_color(compound)
	var ring_style: StyleBoxFlat = UiKit.make_style(Color(0.05, 0.05, 0.07), 22, color, 4, 0, 0)
	_tire_ring.add_theme_stylebox_override("panel", ring_style)
	_tire_ring_label.text = TireStrategyManager.get_compound_short(compound)
	_tire_ring_label.add_theme_color_override("font_color", color)
	_tire_ring_label.add_theme_color_override("font_outline_color", color)
	_tire_name_label.text = "%s  •  %%%d" % [_upper_tr(TireStrategyManager.get_compound_name(compound)), roundi(player.tire_health)]
	for key: Variant in _next_compound_buttons.keys():
		var button: Button = _next_compound_buttons[key]
		var c: int = int(key)
		var active: bool = c == player.next_pit_compound
		var cc: Color = TireStrategyManager.get_compound_color(c)
		button.add_theme_stylebox_override("normal", UiKit.make_style(Color(cc.r, cc.g, cc.b, 0.35) if active else UiKit.COLOR_PANEL_LIGHT, 5, cc if active else UiKit.COLOR_BORDER, 2 if active else 1, 6, 2))
		button.add_theme_color_override("font_color", Color.WHITE if active else cc)
	if player.is_in_pit():
		_pit_button.text = "PİT YOLUNDA"
		_pit_button.disabled = true
	else:
		_pit_button.disabled = false
		_pit_button.text = "PİT İPTAL [P]" if player.pit_requested else "PİT İSTE [P]"
	_pit_plan_label.text = "BU TUR SONU PİT PLANLANDI • HEDEF: %s" % _upper_tr(TireStrategyManager.get_compound_name(player.next_pit_compound)) if player.pit_requested and not player.is_in_pit() else ""


func _update_gp_hud(_dt: float) -> void:
	_update_flag_banner()
	if _gp_box == null or player == null:
		return
	var health: float = player.tire_health
	_tire_health_bar.value = health
	_tire_health_fill.bg_color = UiKit.COLOR_SUCCESS if health > 45.0 else (Color(1.0, 0.82, 0.15) if health > 20.0 else UiKit.COLOR_BRAKE)
	_tire_name_label.text = "%s  •  %%%d  •  Aşınma %%%.1f/tur%s" % [_upper_tr(TireStrategyManager.get_compound_name(player.tire_compound)), roundi(health), player.get_tire_wear_rate_per_lap(), " ATAK" if player.attack_active else ""]
	_tire_info_label.text = "Yaş: %d Tur  •  PİT: %d  •  2 Hamur Kuralı: %s" % [player.tire_age_laps, player.pit_stops_made, "✓" if player.has_satisfied_two_compound_rule() else "!"]
	_refresh_gp_box()

	var text: String = ""
	var bar_ratio: float = -1.0
	match player.pit_state:
		F1Car.PitState.ENTERING_PIT, F1Car.PitState.IN_PIT_LANE, F1Car.PitState.EXITING_PIT:
			text = "PİT ŞERİDİ HIZ LİMİTİ • 80 KM/H"
		F1Car.PitState.IN_PIT_BOX:
			text = "PİT STOP • %.2f sn • %s TAKILIYOR..." % [maxf(player.pit_box_timer, 0.0), _upper_tr(TireStrategyManager.get_compound_name(player.next_pit_compound))]
			bar_ratio = 1.0 - player.pit_box_timer / maxf(player.pit_box_duration, 0.01)
		_:
			if race_time < _pit_message_until:
				text = _pit_message_text
			elif total_laps - player.current_lap + 1 <= 5 and not player.has_satisfied_two_compound_rule() and not player.has_finished:
				text = "DİKKAT: F1 KURALI — EN AZ 2 FARKLI HAMUR KULLAN (+20 SN CEZA)!"
	_pit_strip.visible = not text.is_empty()
	_pit_strip_label.text = text
	_pit_strip_bar.visible = bar_ratio >= 0.0
	if bar_ratio >= 0.0:
		_pit_strip_bar.value = clampf(bar_ratio, 0.0, 1.0)


func _update_tower_tire(label: Label, car: F1Car) -> void:
	var text: String = ""
	var color: Color = UiKit.COLOR_TEXT_DIM
	if car.is_retired:
		text = "DNF"
		color = UiKit.COLOR_BRAKE
	elif _is_gp and car.tire_wear_enabled:
		if car.is_in_pit():
			text = "PİT"
			color = Color(1.0, 0.6, 0.15)
		else:
			text = "[%s]" % TireStrategyManager.get_compound_short(car.tire_compound)
			color = TireStrategyManager.get_compound_color(car.tire_compound)
	# Oyuncu satırı sarı zeminli: okunabilir koyu renk.
	if car == player and not car.is_retired:
		color = UiKit.COLOR_PLAYER_TEXT
	if label.text == text and label.get_meta("tire_color", Color.BLACK) == color:
		return
	label.set_meta("tire_color", color)
	label.text = text
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", color)


## Sonuç ekranı: GP STRATEJİ ÖZETİ.
func _build_gp_strategy_summary() -> Control:
	var panel: PanelContainer = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.make_style(Color(0.08, 0.09, 0.12), 8, UiKit.COLOR_BORDER, 1, 12, 6))
	var sequence: PackedStringArray = PackedStringArray()
	for compound: int in player.compound_history:
		sequence.append(TireStrategyManager.get_compound_short(compound))
	var rule_text: String = "2 Hamur Kuralı ✓" if player.has_satisfied_two_compound_rule() else "Tek hamur: +20 sn ceza"
	panel.add_child(UiKit.make_label("GP STRATEJİ ÖZETİ:  Pit: %d  •  Hamurlar: %s  •  Lastik Sağlığı: %%%d  •  %s" % [
		player.pit_stops_made, " → ".join(sequence), roundi(player.tire_health), rule_text], 13, UiKit.COLOR_TEXT if player.has_satisfied_two_compound_rule() else UiKit.COLOR_BRAKE, true))
	return panel


## Geliştirici yarış komutları (EventBus.dev_race_command_issued).
func _on_dev_race_command(command: String, payload: Dictionary) -> void:
	match command:
		"set_tire_health":
			if player != null and player.tire_wear_enabled:
				player.tire_health = clampf(float(payload.get("value", 18.0)), 0.0, 100.0)
				UiKit.flash_message(_flash_box, "DEV: LASTİK %%%d" % roundi(player.tire_health), Color(1.0, 0.55, 0.15), 0.8)
		"force_pit_now":
			if _is_gp and player != null and not player.is_in_pit() and not player.has_finished:
				var target: float = spline.wrap_distance(spline.get_pit_entry_distance() - 65.0)
				var forward: float = spline.wrap_distance(target - player.distance_on_track)
				player.total_distance += forward
				player.distance_on_track = target
				player.current_speed = minf(player.current_speed, 40.0)
				player.request_pit(player.next_pit_compound)
				_prev_player_ratio = _get_player_ratio()
				UiKit.flash_message(_flash_box, "DEV: PİT GİRİŞİNE TAŞINDI", Color(1.0, 0.55, 0.15), 0.8)
		"advance_lap":
			_dev_advance_laps(int(payload.get("laps", 5)))
	_on_dev_race_command_extra(command, payload)



func _dev_advance_laps(requested: int) -> void:
	if player == null or race_state != RaceState.RACING:
		return
	var laps: int = mini(maxi(requested, 1), total_laps - player.current_lap)
	if laps <= 0:
		return
	var length: float = spline.get_total_length()
	var lap_estimate: float = player.last_lap_time if player.last_lap_time > 0.0 else float(track_data.get("target_lap_time_sec", 75.0))
	for car: F1Car in cars:
		if car.has_finished:
			continue
		car.total_distance += length * float(laps)
		car.current_lap += laps
		car.race_clock += lap_estimate * float(laps)
		car.apply_simulated_laps(laps)
		if not car.is_player and car.tire_wear_enabled and car.ai_driver != null:
			var stints: Array = car.ai_driver.gp_strategy.get("stints", [])
			if car.tire_health < 21.0 or (car.pit_stops_made < stints.size() - 1 and car.current_lap >= int((stints[mini(car.pit_stops_made, stints.size() - 1)] as Dictionary).get("until_lap", 999))):
				var next_index: int = mini(car.pit_stops_made + 1, maxi(stints.size() - 1, 0))
				var next_compound: int = int((stints[next_index] as Dictionary).get("compound", 2)) if not stints.is_empty() else 2
				car.simulate_instant_pit(next_compound)
	race_time += lap_estimate * float(laps)
	triggered_gates_this_lap.clear()
	_update_card_gate_visibility()
	UiKit.flash_message(_flash_box, "DEV: +%d TUR  •  TUR %d/%d" % [laps, player.current_lap, total_laps], Color(1.0, 0.55, 0.15), 1.0)


# ==============================================================================
# YARIŞ KONTROL / BAYRAKLAR / KIRMIZI BAYRAK / KAYIT / SEZON (Aşama 13)
# ==============================================================================
func _setup_race_control() -> void:
	_race_control = RaceControlManager.new()
	_safety_car = SafetyCar3D.new()
	_safety_car.name = "SafetyCar"
	add_child(_safety_car)
	_race_control.safety_car = _safety_car
	_build_flag_banner()
	_red_flag_layer = CanvasLayer.new()
	_red_flag_layer.layer = 13
	add_child(_red_flag_layer)
	_red_flag_overlay = RedFlagOverlay.new()
	_red_flag_layer.add_child(_red_flag_overlay)
	_red_flag_overlay.restart_confirmed.connect(_on_red_flag_restart)


func _build_flag_banner() -> void:
	_flag_banner = PanelContainer.new()
	_flag_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flag_banner.set_anchor(SIDE_LEFT, 0.5)
	_flag_banner.set_anchor(SIDE_RIGHT, 0.5)
	_flag_banner.offset_left = -330.0
	_flag_banner.offset_right = 330.0
	_flag_banner.offset_top = 96.0
	_flag_banner.offset_bottom = 164.0
	_flag_banner_style = UiKit.make_style(Color(0.05, 0.05, 0.07, 0.94), 8, Color(1.0, 0.85, 0.1), 3, 14, 6)
	_flag_banner.add_theme_stylebox_override("panel", _flag_banner_style)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	_flag_banner.add_child(box)
	_flag_banner_label = UiKit.make_label("", 16, Color(1.0, 0.85, 0.1), true)
	_flag_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_flag_banner_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_flag_banner_label)
	_race_control_label = UiKit.make_label("", 12, UiKit.COLOR_TEXT_DIM, true)
	_race_control_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_race_control_label)
	_flag_banner.visible = false
	_hud_root.add_child(_flag_banner)
	_resume_label = UiKit.make_label("", 64, UiKit.COLOR_PLAYER, true)
	_resume_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_resume_label.offset_left = -300.0
	_resume_label.offset_right = 300.0
	_resume_label.offset_top = -120.0
	_resume_label.offset_bottom = -20.0
	_resume_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_resume_label.visible = false
	_hud_root.add_child(_resume_label)


func _handle_race_control_events(events: Array[Dictionary]) -> void:
	for event: Dictionary in events:
		match String(event.get("type", "")):
			"flag":
				var flag: int = int(event["flag"])
				_show_flag_banner(flag, String(event["message"]))
				EventBus.flag_state_changed.emit(flag, String(event["message"]))
			"retire":
				var car: F1Car = event["car"]
				EventBus.car_retired.emit(car.driver_name, String(event["reason"]))
				# ses-efekt: kaza kaynaklı DNF → olay yerinde 3D ağır kaza sesi (mekanik arızada yok).
				if RaceControlManager.CRASH_REASONS.has(String(event["reason"])) or String(event["reason"]).to_lower().contains("kaza"):
					AudioManager.play_crash_at(car.global_position, 2)
				# Yarış dışı araç birkaç saniye sonra pistten kaldırılır (görsel).
				var tween: Tween = create_tween()
				tween.tween_interval(5.0)
				tween.tween_callback(func() -> void:
					if is_instance_valid(car) and car.is_retired:
						car.visible = false)
			"incident":
				_race_control_label.text = "YARIŞ KONTROL: %s" % String(event["message"])
			"red_flag":
				_start_red_flag()


func _show_flag_banner(flag: int, message: String) -> void:
	if _flag_banner == null:
		return
	var color: Color = _race_control.get_flag_color(flag)
	_flag_banner_style.border_color = color
	_flag_banner_label.text = message
	_flag_banner_label.add_theme_color_override("font_color", color)
	_flag_banner_label.add_theme_color_override("font_outline_color", color)
	_flag_banner.visible = true
	_flag_banner_until = race_time + 4.0
	if flag != GameConstants.FlagState.GREEN:
		UiKit.flash_message(_flash_box, _upper_tr(_race_control.get_flag_name(flag)), color, 1.0)


func _update_flag_banner() -> void:
	if _flag_banner == null or _race_control == null:
		return
	if race_state == RaceState.LIGHTS:
		_flag_banner.visible = false
		return
	var flag: int = _race_control.current_flag
	if flag == GameConstants.FlagState.YELLOW or flag == GameConstants.FlagState.VSC:
		_flag_banner.visible = true
		var base: String = _flag_banner_label.text.get_slice("  (", 0)
		_flag_banner_label.text = "%s  (%d sn)" % [base, ceili(maxf(_race_control.flag_timer, 0.0))]
	elif flag == GameConstants.FlagState.SAFETY_CAR:
		_flag_banner.visible = true
	elif race_time > _flag_banner_until:
		_flag_banner.visible = false


func _start_red_flag() -> void:
	if _red_flag_active:
		return
	_red_flag_active = true
	AudioManager.set_engine_paused(true)
	if _card_selection_open:
		# Kırmızı bayrak: açık teklif otomatik seçimle kapanır (kart kaybolmaz).
		_apply_card_decision(_make_card_decision("auto"))
	get_tree().paused = true
	var compounds: Array[int] = player.compounds_used.duplicate()
	_red_flag_overlay.open_red_flag(_race_control.last_incident_text, get_player_position(), mini(player.current_lap, total_laps), total_laps,
		player.tire_compound, player.tire_health, compounds)


## 2x2 grid: mevcut sıralama korunur, turlar / kartlar / pit sayıları korunur; ücretsiz lastik değişimi.
func _on_red_flag_restart(selected_compound: int) -> void:
	_update_standings()
	var index: int = 0
	for car: F1Car in standings:
		if car.is_retired:
			car.visible = false
			car.race_started = false
			continue
		if car.has_finished:
			continue
		index += 1
		var slot: Vector2 = TrackBuilder3D.get_grid_slot(index)
		var compound: int = selected_compound if car == player else _ai_red_flag_compound(car)
		car.prepare_red_flag_restart(slot.x, slot.y, compound)
		car.race_started = false
	_race_control.on_red_flag_restart(cars)
	_flag_banner.visible = false
	_red_flag_active = false
	AudioManager.set_engine_paused(false)
	get_tree().paused = false
	_restart_lights = true
	_lights_panel.visible = true
	_lights_panel.modulate.a = 1.0
	_begin_lights()
	_refresh_gp_box()
	UiKit.flash_message(_flash_box, "KIRMIZI BAYRAK SONRASI YENİDEN START", Color(0.95, 0.15, 0.1), 1.4)


func _ai_red_flag_compound(car: F1Car) -> int:
	if car.has_satisfied_two_compound_rule():
		return car.tire_compound
	var stints: Array = car.ai_driver.gp_strategy.get("stints", []) if car.ai_driver != null else []
	if car.pit_stops_made + 1 < stints.size():
		return int((stints[car.pit_stops_made + 1] as Dictionary).get("compound", GameConstants.TireCompound.HARD))
	return GameConstants.TireCompound.HARD if car.tire_compound != GameConstants.TireCompound.HARD else GameConstants.TireCompound.MEDIUM


func _save_and_exit_gp() -> void:
	if not _is_gp or race_state != RaceState.RACING or _red_flag_active or player.has_finished:
		UiKit.flash_message(_flash_box, "YARIŞ ŞU AN KAYDEDİLEMEZ", UiKit.COLOR_BRAKE, 1.0)
		return
	GameState.save_mid_race_gp(_build_mid_race_snapshot())
	GameState.requested_menu_tab = "race_modes"
	_go_to_menu()


func _build_mid_race_snapshot() -> Dictionary:
	var car_snaps: Dictionary = {}
	var strategies: Dictionary = {}
	for car: F1Car in cars:
		car_snaps[car.car_id] = car.get_gp_car_snapshot()
		if car.ai_driver != null and not car.is_player:
			strategies[car.car_id] = car.ai_driver.gp_strategy.duplicate(true)
	var cards: Array = []
	if card_manager != null:
		for card: Dictionary in card_manager.get_collected_cards():
			cards.append({"id": String(card.get("id", "")), "rarity": int(card.get("rarity", 0))})
	return {
		"version": 1,
		"race_config": race_config.duplicate(true),
		"origin_track_id": String(_original_config.get("origin_track_id", _original_config.get("track_id", "random"))),
		"track_name": String(track_data.get("name", "")),
		"lap": mini(player.current_lap, total_laps),
		"total_laps": total_laps,
		"race_time": race_time,
		"fastest_lap": _fastest_lap,
		"fastest_lap_car_id": _fastest_lap_car.car_id if _fastest_lap_car != null else "",
		"grid": _encode_grid(_grid_entries),
		"cars": car_snaps,
		"ai_strategies": strategies,
		"race_control": _race_control.get_snapshot() if _race_control != null else {},
		"cards": cards,
		"remaining_rerolls": remaining_rerolls,
		"saved_at": Time.get_datetime_string_from_system(false, true),
	}


## Grid girişlerini JSON uyumlu yapar (Color → "#rrggbbaa").
func _encode_grid(grid: Array[Dictionary]) -> Array:
	var result: Array = []
	for entry: Dictionary in grid:
		var copy: Dictionary = {}
		for key: Variant in entry.keys():
			var value: Variant = entry[key]
			copy[key] = ("#" + (value as Color).to_html(true)) if value is Color else value
		result.append(copy)
	return result


func _decode_grid(data: Variant) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not (data is Array):
		return result
	for item: Variant in data:
		if not (item is Dictionary):
			continue
		var entry: Dictionary = (item as Dictionary).duplicate(true)
		for key: Variant in entry.keys():
			if String(key).ends_with("_color") and entry[key] is String:
				entry[key] = Color.html(String(entry[key]))
		entry["grid_position"] = int(entry.get("grid_position", result.size() + 1))
		entry["is_player"] = bool(entry.get("is_player", false))
		result.append(entry)
	return result


func _apply_resume_snapshot() -> void:
	var car_snaps: Dictionary = _resume_snapshot.get("cars", {})
	var strategies: Dictionary = _resume_snapshot.get("ai_strategies", {})
	for car: F1Car in cars:
		if car_snaps.has(car.car_id):
			car.apply_gp_car_snapshot(car_snaps[car.car_id])
		if strategies.has(car.car_id) and car.ai_driver != null:
			car.ai_driver.set_gp_strategy(strategies[car.car_id])
		car.set_meta("resume_speed", car.current_speed)
		car.race_started = false
		if car.is_retired:
			car.visible = false
	race_time = float(_resume_snapshot.get("race_time", 0.0))
	_fastest_lap = float(_resume_snapshot.get("fastest_lap", 0.0))
	var fastest_id: String = String(_resume_snapshot.get("fastest_lap_car_id", ""))
	for car: F1Car in cars:
		if car.car_id == fastest_id:
			_fastest_lap_car = car
	if _race_control != null:
		_race_control.apply_snapshot(_resume_snapshot.get("race_control", {}), spline)
	for card_data: Variant in _resume_snapshot.get("cards", []):
		var card: Dictionary = SkillCardDatabase.build_card(String((card_data as Dictionary).get("id", "")), int((card_data as Dictionary).get("rarity", 0)))
		if not card.is_empty():
			card_manager.apply_card(card, player)
	remaining_rerolls = int(_resume_snapshot.get("remaining_rerolls", remaining_rerolls))
	_refresh_card_badges()
	_lights_panel.visible = false
	race_state = RaceState.SETUP
	_resume_countdown = 3.0
	_resume_label.visible = true
	_update_standings()
	_refresh_tower()
	_refresh_gp_box()
	if _race_control != null and _race_control.current_flag != GameConstants.FlagState.GREEN:
		_show_flag_banner(_race_control.current_flag, _upper_tr(_race_control.get_flag_name(_race_control.current_flag)) + " — YARIŞ KAYDEDİLDİĞİ YERDEN DEVAM EDİYOR")


func _update_resume_countdown(dt: float) -> void:
	_resume_countdown -= dt
	if _resume_countdown > 0.0:
		_resume_label.text = "DEVAM: %d" % ceili(_resume_countdown)
		return
	_resume_countdown = -1.0
	_resume_label.visible = false
	for car: F1Car in cars:
		if car.is_retired:
			continue
		car.race_started = true
		car.current_speed = float(car.get_meta("resume_speed", 0.0))
	race_state = RaceState.RACING
	triggered_gates_this_lap.clear()
	_prev_player_ratio = _get_player_ratio()
	_update_card_gate_visibility()
	UiKit.flash_message(_flash_box, "YARIŞ DEVAM EDİYOR!", UiKit.COLOR_SUCCESS, 1.2)


func _record_season_round() -> void:
	if String(race_config.get("race_type", "")) != "gp_season":
		return
	var sorted_results: Array = []
	for result: Dictionary in _results:
		var car: F1Car = result["car"]
		sorted_results.append({
			"key": GPSeasonManager.PLAYER_KEY if car.is_player else car.car_id,
			"name": car.driver_name, "short_name": car.short_name, "team": car.team_name, "color": car.team_color,
			"position": int(result["position"]), "dnf": bool(result.get("dnf", false)),
		})
	var fastest_key: String = ""
	if _fastest_lap_car != null:
		fastest_key = GPSeasonManager.PLAYER_KEY if _fastest_lap_car.is_player else _fastest_lap_car.car_id
	_season_summary = GameState.record_gp_season_result(int(race_config.get("season_round", -1)), sorted_results, fastest_key)


func _build_season_result_line() -> Control:
	var panel: PanelContainer = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.make_style(Color(0.10, 0.08, 0.03), 8, UiKit.COLOR_PLAYER.darkened(0.2), 1, 12, 6))
	var season_index: int = int(GameState.gp_season_state.get("season_index", 1))
	var calendar_size: int = (GameState.gp_season_state.get("calendar", []) as Array).size()
	var text: String = "SEZON %d • YARIŞ %d/%d:  +%d PUAN  •  Şampiyona Sırası: P%d" % [season_index, int(_season_summary.get("round", 0)), calendar_size,
		int(_season_summary.get("player_points", 0)), int(_season_summary.get("championship_rank", 0))]
	if bool(_season_summary.get("season_finished", false)):
		text += "  •  SEZON TAMAMLANDI — Şampiyonluk ödülünü Sezon ekranından al!"
	panel.add_child(UiKit.make_label(text, 14, UiKit.COLOR_PLAYER, true))
	return panel


func _go_to_season() -> void:
	GameState.requested_menu_tab = "race_modes"
	GameState.requested_race_modes_view = "season"
	_go_to_menu()


func _on_dev_race_command_extra(command: String, _payload: Dictionary) -> void:
	var flag: int = -1
	match command:
		"trigger_yellow":
			flag = GameConstants.FlagState.YELLOW
		"trigger_vsc":
			flag = GameConstants.FlagState.VSC
		"trigger_safety_car":
			flag = GameConstants.FlagState.SAFETY_CAR
		"trigger_red_flag":
			flag = GameConstants.FlagState.RED
		"clear_flag":
			flag = GameConstants.FlagState.GREEN
		_:
			return
	if _race_control == null or race_state != RaceState.RACING:
		UiKit.flash_message(_flash_box, "DEV: BAYRAKLAR YALNIZCA AKTİF GP'DE", UiKit.COLOR_BRAKE, 1.0)
		return
	_handle_race_control_events(_race_control.force_flag(flag, cars, player, spline))


func _go_to_shop() -> void:
	GameState.requested_menu_tab = "shop"
	_go_to_menu()


## Sonuç ekranı: bu yarışta toplanan kartlar (nadirlik renkli çipler).
func _build_card_summary(collected: Array[Dictionary]) -> Control:
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.add_child(UiKit.make_label("TOPLANAN YETENEK KARTLARI (%d)" % collected.size(), 12, UiKit.COLOR_TEXT_DIM, true))
	if collected.is_empty():
		box.add_child(UiKit.make_label("Bu yarışta kart seçilmedi.", 12, UiKit.COLOR_TEXT_DIM))
		return box

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0.0, 30.0 if collected.size() <= 4 else 64.0)
	box.add_child(scroll)
	var flow: HFlowContainer = HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	scroll.add_child(flow)
	for card: Dictionary in collected:
		var color: Color = card.get("rarity_color", UiKit.COLOR_TEXT)
		var chip: PanelContainer = PanelContainer.new()
		chip.tooltip_text = String(card.get("description", ""))
		chip.add_theme_stylebox_override("panel", UiKit.make_style(Color(color.r, color.g, color.b, 0.14), 5, color, 1, 8, 3))
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(UiKit.make_label(String(card.get("rarity_label", "")), 10, color, true))
		row.add_child(UiKit.make_label(String(card.get("name", "")), 12, UiKit.COLOR_TEXT, true))
		chip.add_child(row)
		flow.add_child(chip)
	return box


func _make_summary_tile(caption: String, value: String, color: Color) -> Control:
	var tile: PanelContainer = PanelContainer.new()
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.add_theme_stylebox_override("panel", UiKit.make_style(UiKit.COLOR_PANEL_LIGHT, 8, UiKit.COLOR_BORDER, 1, 12, 8))
	var box: VBoxContainer = VBoxContainer.new()
	box.add_child(UiKit.make_label(caption, 10, UiKit.COLOR_TEXT_DIM, true))
	box.add_child(UiKit.make_label(value, 20, color, true))
	tile.add_child(box)
	return tile


func _make_result_row(position_text: String, driver_text: String, team_text: String, time_text: String, best_text: String, color: Color, strip_color: Color, highlight: bool, header: bool) -> Control:
	var row: PanelContainer = PanelContainer.new()
	var bg: Color = UiKit.COLOR_PLAYER if highlight else (Color(0, 0, 0, 0) if header else Color(0.08, 0.09, 0.12))
	row.add_theme_stylebox_override("panel", UiKit.make_style(bg, 4, UiKit.COLOR_TRANSPARENT, 0, 8, 3))
	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 10)
	row.add_child(hbox)
	var text_color: Color = UiKit.COLOR_PLAYER_TEXT if highlight else color
	var size: int = 11 if header else 13
	var p: Label = UiKit.make_label(position_text, size, text_color, true)
	p.custom_minimum_size = Vector2(28.0, 0.0)
	p.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hbox.add_child(p)
	var strip: ColorRect = ColorRect.new()
	strip.color = strip_color
	strip.custom_minimum_size = Vector2(4.0, 16.0)
	strip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hbox.add_child(strip)
	var d: Label = UiKit.make_label(driver_text, size, text_color if highlight or header else UiKit.COLOR_TEXT, true)
	d.custom_minimum_size = Vector2(230.0, 0.0)
	d.clip_text = true
	hbox.add_child(d)
	var t: Label = UiKit.make_label(team_text, size, text_color if highlight else UiKit.COLOR_TEXT_DIM)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.clip_text = true
	hbox.add_child(t)
	var time_label: Label = UiKit.make_label(time_text, size, text_color if highlight or header else UiKit.COLOR_TEXT, true)
	time_label.custom_minimum_size = Vector2(150.0, 0.0)
	time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hbox.add_child(time_label)
	var best_label: Label = UiKit.make_label(best_text, size, text_color if highlight or header else UiKit.COLOR_TEXT_DIM)
	best_label.custom_minimum_size = Vector2(90.0, 0.0)
	best_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hbox.add_child(best_label)
	return row


func _update_hud(dt: float) -> void:
	if player == null:
		return
	var display_lap: int = mini(player.current_lap, total_laps)
	_lap_label.text = "TUR %d" % display_lap if time_trial_mode else "TUR %d/%d" % [display_lap, total_laps]
	_lap_timer_label.text = UiKit.format_race_time(player.current_lap_time if race_state == RaceState.RACING else 0.0)
	_race_hud.update_speed_display(player)
	_update_skills_panel()
	_update_cockpit_and_audio(dt)

	_tower_timer -= dt
	if _tower_timer <= 0.0:
		_tower_timer = TOWER_UPDATE_INTERVAL
		_refresh_tower()

	_minimap_timer -= dt
	if _minimap_timer <= 0.0:
		_minimap_timer = MINIMAP_UPDATE_INTERVAL
		var markers: Array[Dictionary] = []
		for car: F1Car in cars:
			if car.is_retired:
				continue
			markers.append({
				"point": spline.world_to_map_point(car.global_position),
				"color": car.team_color,
				"radius": 6.0 if car.is_player else 3.6,
				"player": car.is_player,
			})
		var sc_ratio: float = -1.0
		if _safety_car != null and _safety_car.is_active:
			sc_ratio = spline.get_ratio_at(_safety_car.get_distance())
		var yellow: int = -1
		if _race_control != null and _race_control.current_flag == GameConstants.FlagState.YELLOW:
			yellow = _race_control.yellow_sector
		_race_hud.update_minimap(markers, sc_ratio, yellow)


## ses-efekt: hız efekti (FOV / kenar shader / kamera titreşimi), pist kenarı referansları ve yarış sesi katmanları.
## Ayarlar → Ekran → "Hız & Ses Efektleri" kapalıysa: SpeedFX ve pist kenarı objeleri kurulmaz (kamera eski
## davranışında), EngineAudio yalnızca oyuncu motorunu çalar. Hiçbiri fizik / oyun mantığına yazmaz.
func _setup_effects() -> void:
	var fx_on: bool = bool(GameState.display_settings.get("effects", true))
	if fx_on:
		trackside_markers = TracksideMarkers.new()
		add_child(trackside_markers)
		trackside_markers.build(spline)
		speed_fx = SpeedFX.new()
		add_child(speed_fx)
		speed_fx.setup(player, camera, int(GameState.display_settings.get("speed_fx_style", 0)))
	engine_audio = EngineAudio.new()
	engine_audio.layers_enabled = fx_on
	add_child(engine_audio)
	engine_audio.setup(player, cars)


## Aşama 14: kokpit vites / LED, motor sesi, temas sesi ve yakınlık radarı.
func _update_cockpit_and_audio(dt: float) -> void:
	if _race_hud == null:
		return
	var speed_kmh: float = player.current_speed * 3.6
	var in_limiter: bool = player.is_in_pit()
	var gear_rpm: Vector2 = _race_hud.update_cockpit(dt, speed_kmh, in_limiter, speed_kmh < 1.0, player.get_reference_top_speed_kmh())
	_race_hud.set_rear_mirror_visible((race_state == RaceState.RACING or race_state == RaceState.FINISHED) and not _lights_panel.visible)
	_race_hud.update_rear_mirror()
	_update_hud_occlusion(dt)
	AudioManager.update_engine_audio(speed_kmh, player.is_braking, player.is_overtake_mode, player.is_on_kerb, in_limiter, int(gear_rpm.x), gear_rpm.y)
	_contact_sound_cooldown = maxf(_contact_sound_cooldown - dt, 0.0)
	if player.is_in_contact and not _was_in_contact and _contact_sound_cooldown <= 0.0:
		# ses-efekt: temasın gücü yatay hız + hızdan (yalnızca okunur): hafif sürtünme / sert temas.
		var lateral: float = absf(player.get_total_lateral_velocity())
		AudioManager.play_contact(1 if lateral > 3.0 or player.current_speed > 70.0 else 0)
		_contact_sound_cooldown = 0.6
	_was_in_contact = player.is_in_contact
	# ses-efekt: bariyere çarpma (pist sınırına değme anı) — hıza göre sert temas / ağır kaza sesi.
	_barrier_sound_cooldown = maxf(_barrier_sound_cooldown - dt, 0.0)
	if player.is_at_track_limit and not _was_at_barrier and _barrier_sound_cooldown <= 0.0 and player.current_speed > 12.0:
		AudioManager.play_contact(2 if player.current_speed > 40.0 else 1)
		_barrier_sound_cooldown = 1.2
	_was_at_barrier = player.is_at_track_limit
	if race_state == RaceState.RACING:
		var proximity: Vector2i = RaceHUD.compute_proximity(player, cars, spline)
		_race_hud.set_proximity_warnings(proximity.x > 0, proximity.y > 0)
	else:
		_race_hud.set_proximity_warnings(false, false)


## Görsel paket: oyuncu aracı bir HUD panelinin arkasına girerse o panel yumuşakça saydamlaşır.
func _update_hud_occlusion(dt: float) -> void:
	if camera == null or player == null:
		return
	var car_rect: Rect2 = _get_player_screen_rect()
	var panels: Array[Control] = [_gp_box, _skills_panel]
	for panel: Control in panels:
		if panel == null or not panel.visible:
			continue
		var covered: bool = car_rect.size.x > 0.0 and panel.get_global_rect().grow(-4.0).intersects(car_rect)
		var target: float = 0.28 if covered else 1.0
		panel.modulate.a = move_toward(panel.modulate.a, target, dt * 4.0)


## Oyuncu aracının ekran üzerindeki yaklaşık dikdörtgeni (ön kanat ucu → arka kanat, iki yan lastik).
func _get_player_screen_rect() -> Rect2:
	var xf: Transform3D = player.global_transform
	var points: Array[Vector3] = [
		xf * Vector3(-1.0, 0.0, -2.6), xf * Vector3(1.0, 0.0, -2.6), xf * Vector3(-1.0, 0.0, 2.5), xf * Vector3(1.0, 0.0, 2.5),
		xf * Vector3(-0.5, 1.2, 2.4), xf * Vector3(0.5, 1.2, 2.4), xf * Vector3(0.0, 1.0, -0.4)]
	var rect: Rect2 = Rect2()
	var first: bool = true
	for point: Vector3 in points:
		if camera.is_position_behind(point):
			continue
		var screen: Vector2 = camera.unproject_position(point)
		if first:
			rect = Rect2(screen, Vector2.ZERO)
			first = false
		else:
			rect = rect.expand(screen)
	return rect


func _exit_tree() -> void:
	AudioManager.stop_engine_audio()
	if online_mode:
		if NetSession.race_handler == self:
			NetSession.race_handler = null
		if NetSession.is_online and race_state == RaceState.FINISHED:
			NetSession.report_in_lobby()
	# Öğretici sonrası görev ilerlemesi yeniden açık.
	GameState.mission_progress_enabled = true


func _refresh_tower() -> void:
	if _tower_rows.is_empty() or standings.is_empty():
		return
	var player_index: int = standings.find(player)
	_position_label.text = "%d" % (player_index + 1)

	# Hangi sıralar gösterilecek: 8 araçta hepsi; 22'de ilk 3 + oyuncu çevresindeki 6 (TAB: tümü).
	var count: int = standings.size()
	var shown: Array[int] = []
	var compact: bool = count > TOWER_COMPACT_TOP + TOWER_COMPACT_WINDOW and not Input.is_physical_key_pressed(KEY_TAB)
	var window_start: int = 0
	if compact:
		for i: int in range(TOWER_COMPACT_TOP):
			shown.append(i)
		window_start = clampi(player_index - 2, TOWER_COMPACT_TOP, count - TOWER_COMPACT_WINDOW)
		for i: int in range(window_start, window_start + TOWER_COMPACT_WINDOW):
			shown.append(i)
	else:
		for i: int in range(count):
			shown.append(i)
	if _tower_separator != null:
		_tower_separator.visible = compact and window_start > TOWER_COMPACT_TOP

	for row_index: int in range(_tower_rows.size()):
		var row: Dictionary = _tower_rows[row_index]
		var panel: PanelContainer = row["row"]
		if row_index >= shown.size():
			panel.visible = false
			continue
		panel.visible = true
		var standing_index: int = shown[row_index]
		var car: F1Car = standings[standing_index]
		var is_player_row: bool = car == player
		(row["position"] as Label).text = "%d" % (standing_index + 1)
		(row["strip"] as ColorRect).color = car.team_color
		var surname: String = car.driver_name.get_slice(" ", car.driver_name.get_slice_count(" ") - 1)
		(row["name"] as Label).text = "%s  %s" % [car.short_name, surname]
		(row["gap"] as Label).text = _gap_text(car, standing_index)
		_update_tower_tire(row["tire"] as Label, car)
		if bool(row["player_style"]) != is_player_row:
			row["player_style"] = is_player_row
			panel.add_theme_stylebox_override("panel", _style_row_player if is_player_row else _style_row_normal)
			var text_color: Color = UiKit.COLOR_PLAYER_TEXT if is_player_row else UiKit.COLOR_TEXT
			for key: String in ["position", "name", "gap"]:
				var label: Label = row[key]
				var final_color: Color = text_color if is_player_row or key != "gap" else UiKit.COLOR_TEXT_DIM
				label.add_theme_color_override("font_color", final_color)
				label.add_theme_color_override("font_outline_color", final_color)


# ==============================================================================
# ÖĞRETİCİ (race_type "tutorial")
# ==============================================================================
## Yardımcı AI araçları park edilir; TutorialDirector karşılama kartını gösterir, BAŞLA'da ışıkları yakar.
func _start_tutorial() -> void:
	race_state = RaceState.SETUP
	GameState.mission_progress_enabled = false
	tutorial_lock_auto_line = true
	for car: F1Car in cars:
		if car != player:
			car.set_tutorial_parked(true)
	var director: TutorialDirector = TutorialDirector.new()
	director.name = "TutorialDirector"
	add_child(director)
	director.setup(self)
	tutorial_director = director


## Öğretici: ışıkları yak (director çağırır).
func tutorial_begin_lights() -> void:
	_begin_lights()


## Öğretici: kart seçim ekranını aç (kart dersi).
func tutorial_open_card_selection() -> void:
	if player != null:
		_open_card_selection(0, player.current_lap, true)


func tutorial_flash(text: String, color: Color, duration: float = 1.3) -> void:
	if _flash_box != null:
		UiKit.flash_message(_flash_box, text, color, duration)


func is_tutorial_racing() -> bool:
	return race_state == RaceState.RACING


# ==============================================================================
# ARAÇ ANALİZİ PANELİ (oyun tasarımı aracı, F3)
# ==============================================================================
func _toggle_analysis_panel() -> void:
	if _hud_root == null or player == null:
		return
	if _analysis_panel == null:
		# Kendi katmanında: sıralama / HUD panellerinin üstünde çizilir.
		var layer: CanvasLayer = CanvasLayer.new()
		layer.layer = 8
		add_child(layer)
		_analysis_panel = CarAnalysisPanel.new()
		_analysis_panel.position = Vector2(14.0, 96.0)
		layer.add_child(_analysis_panel)
		_analysis_panel.set_car(player)
		_analysis_panel.visible = false
	_analysis_panel.visible = not _analysis_panel.visible
	CarAnalysisPanel.remember_visible = _analysis_panel.visible
	if _analysis_panel.visible:
		_analysis_panel.set_car(player)


## F4: otomatik pilotun tahmini yolu (noktalı çizgi; yeşil serbest, sarı viraj limitli, gri direksiyon tahmini).
func _toggle_path_view() -> void:
	if player == null:
		return
	if _path_view == null:
		_path_view = PredictedPathView.new()
		_path_view.name = "PredictedPathView"
		add_child(_path_view)
		_path_view.setup(player)
		_path_view.visible = false
	_path_view.visible = not _path_view.visible
	if _flash_box != null:
		UiKit.flash_message(_flash_box, "PİLOT YOLU AÇIK" if _path_view.visible else "PİLOT YOLU KAPALI", UiKit.COLOR_SUCCESS if _path_view.visible else UiKit.COLOR_TEXT_DIM, 0.8)


## Kalkış tepkisi sonucu (oyuncu): tepki süresi + değerlendirme.
func _on_player_launch(_car: F1Car, reaction: float, rating: String) -> void:
	match rating:
		"ERKEN":
			UiKit.flash_message(_flash_box, "ERKEN KALKIŞ — PATİNAJ!", UiKit.COLOR_BRAKE, 1.6)
		"OTOMATİK":
			UiKit.flash_message(_flash_box, "OTOMATİK KALKIŞ — ışıklar sönünce W / ↑ bas", UiKit.COLOR_TEXT_DIM, 1.6)
		_:
			var color: Color = UiKit.COLOR_SUCCESS
			if rating == "İYİ":
				color = UiKit.COLOR_OVERTAKE
			elif rating == "ORTA":
				color = UiKit.COLOR_BLOCKED
			elif rating == "YAVAŞ":
				color = UiKit.COLOR_TEXT_DIM
			var bonus: int = roundi((player._launch_mult - 1.0) * 100.0) if player != null else 0
			UiKit.flash_message(_flash_box, "TEPKİ %.3f sn — %s KALKIŞ%s" % [reaction, rating, "  +%d%%" % bonus if bonus > 0 else ""], color, 1.8)


# ==============================================================================
# RAKİP KARTLARI + KART ETKİ ÖZETİ
# ==============================================================================
## Rakipler kart kapısından geçince rastgele 1 kart alır (seçim yok). GP'de yalnızca kart turlarında, ilk kapıda.
func _check_ai_card_gates() -> void:
	if tutorial_mode or race_state != RaceState.RACING or _gate_ratios.is_empty() or spline == null:
		return
	var length: float = maxf(spline.get_total_length(), 1.0)
	for car: F1Car in cars:
		if car == player or car.card_manager == null or car.is_retired or car.has_finished \
				or not car.race_started or car.total_distance < 0.0:
			continue
		var curr: float = clampf(car.distance_on_track / length, 0.0, 1.0)
		var prev: float = float(_ai_gate_prev.get(car, curr))
		_ai_gate_prev[car] = curr
		if is_equal_approx(prev, curr):
			continue
		var lap: int = car.current_lap
		if lap > total_laps or not _is_card_lap(lap):
			continue
		for gate_index: int in range(_gate_ratios.size()):
			if _is_gp and gate_index != 0:
				continue
			var gate_ratio: float = _gate_ratios[gate_index]
			var crossed: bool = (prev < gate_ratio and gate_ratio <= curr) if curr >= prev else (gate_ratio > prev or gate_ratio <= curr)
			if not crossed:
				continue
			var key: String = "%d_%d" % [lap, gate_index]
			var taken: Dictionary = _ai_gates_taken.get(car, {})
			if taken.has(key):
				continue
			taken[key] = true
			_ai_gates_taken[car] = taken
			submit_card_decision({"car_id": car.car_id, "tick": sim_tick, "lap": lap, "gate": gate_index,
				"rerolls": 0, "kind": "pick", "index": 0})


## Oyuncunun hemen önündeki / arkasındaki rakip kart alırsa kısa bildirim.
func _announce_ai_card(car: F1Car, card: Dictionary) -> void:
	if player == null or _flash_box == null:
		return
	var player_index: int = standings.find(player)
	var car_index: int = standings.find(car)
	if player_index < 0 or car_index < 0 or absi(player_index - car_index) != 1:
		return
	var where: String = "ÖNÜNDEKİ" if car_index < player_index else "ARKANDAKİ"
	UiKit.flash_message(_flash_box, "%s %s → %s (%s)" % [where, car.driver_name.to_upper(), String(card.get("name", "")), String(card.get("rarity_label", ""))], card.get("rarity_color", UiKit.COLOR_TEXT), 1.4)


## Rakip "Sollama İvmesi" kartı.
func _on_ai_overtake(car: F1Car, _target: F1Car) -> void:
	if car.card_manager != null:
		car.card_manager.on_player_overtake(car)


## Aktif Yetenekler: oyuncunun ANLIK kart etkileri (koşullu kartlar temiz hava / takip durumuna göre canlı değişir).
func _update_card_effect_label() -> void:
	if _card_effect_label == null or player == null or card_manager == null:
		return
	var parts: PackedStringArray = PackedStringArray()
	if card_manager.get_card_count() > 0:
		var m: Dictionary = player.get_card_multipliers()
		var pct := func(value: float) -> String: return "%+d%%" % roundi(value * 100.0)
		if float(m["top_speed_mult"]) > 1.0005:
			parts.append("Hız " + pct.call(float(m["top_speed_mult"]) - 1.0))
		if float(m["corner_speed_mult"]) > 1.0005:
			parts.append("Viraj " + pct.call(float(m["corner_speed_mult"]) - 1.0))
		if float(m["accel_mult"]) > 1.0005:
			parts.append("İvme " + pct.call(float(m["accel_mult"]) - 1.0))
		if float(m["late_braking_bonus"]) > 0.0005:
			parts.append("Fren " + pct.call(float(m["late_braking_bonus"])))
		if float(m["slipstream_mult"]) > 1.0005:
			parts.append("Koridor " + pct.call(float(m["slipstream_mult"]) - 1.0))
		if float(m["overtake_power_mult"]) > 1.0005:
			parts.append("DRS gücü " + pct.call(float(m["overtake_power_mult"]) - 1.0))
		if float(m["overtake_charge_mult"]) > 1.0005:
			parts.append("Dolum " + pct.call(float(m["overtake_charge_mult"]) - 1.0))
		if float(m["overtake_duration_add"]) > 0.005:
			parts.append("DRS süresi +%.1f sn" % float(m["overtake_duration_add"]))
		if float(m["overtake_cooldown_mult"]) < 0.9995:
			parts.append("Bekleme " + pct.call(float(m["overtake_cooldown_mult"]) - 1.0))
		if float(m["kerb_loss_mult"]) < 0.9995:
			parts.append("Kerb kaybı " + pct.call(float(m["kerb_loss_mult"]) - 1.0))
		if float(m["lateral_agility_mult"]) > 1.0005:
			parts.append("Direksiyon " + pct.call(float(m["lateral_agility_mult"]) - 1.0))
		if float(m["contact_loss_mult"]) < 0.9995:
			parts.append("Temas kaybı " + pct.call(float(m["contact_loss_mult"]) - 1.0))
		# Kısa yarışta lastik aşınmaz: aşınma payı zaten viraj tutuşuna dönüştü (CardEffectManager.TIRE_WEAR_TO_GRIP).
		if float(m["tire_wear_mult"]) < 0.9995 and card_manager.tire_wear_active:
			parts.append("Lastik aşınması " + pct.call(float(m["tire_wear_mult"]) - 1.0))
	var text: String = "  •  ".join(parts)
	_card_effect_label.visible = not text.is_empty()
	if _card_effect_label.text != text:
		_card_effect_label.text = text


# ==============================================================================
# ERS ŞARJI (Q)
# ==============================================================================
## Oyuncu Q: saklanan ERS şarjını kullanır (aktifse süresine eklenir).
func _use_player_ers() -> void:
	var was_active: bool = card_manager.is_ers_active()
	if card_manager.use_ers(player):
		UiKit.flash_message(_flash_box, "ERS TAM GÜÇ — SÜRE EKLENDİ!" if was_active else "ERS TAM GÜÇ!", UiKit.COLOR_SLIPSTREAM, 1.0)
		AudioManager.play_card_select()
	else:
		UiKit.flash_message(_flash_box, "ERS ŞARJI YOK — kart kapısında ERS Tam Güç kartı al", UiKit.COLOR_TEXT_DIM, 1.2)


## Rakipler ERS şarjını uzun düzlüğün başında kullanır (önündeki 200 m düz, hız yeterli, ERS aktif değil).
func _update_ai_ers() -> void:
	if race_state != RaceState.RACING or spline == null:
		return
	for car: F1Car in cars:
		if car == player or car.card_manager == null or car.card_manager.get_ers_charge_count() == 0:
			continue
		if car.has_finished or car.is_retired or car.is_out_of_play() or car.card_manager.is_ers_active():
			continue
		var d: float = car.distance_on_track
		if car.current_speed > 45.0 and car.physics.is_straight(spline, d) and car.physics.is_straight(spline, d + 100.0) \
				and car.physics.is_straight(spline, d + 200.0):
			car.card_manager.use_ers(car)


func _update_ers_label() -> void:
	if _ers_label == null or card_manager == null:
		return
	var charges: int = card_manager.get_ers_charge_count()
	var text: String = ""
	if charges > 0:
		text = "ERS HAZIR  [Q]" + ("  ×%d" % charges if charges > 1 else "")
	_ers_label.visible = not text.is_empty()
	if _ers_label.text != text:
		_ers_label.text = text


## Rakip araç statları: nötr parçalar + gerçek pilotun YALNIZ özel pasifleri (genel stat bonusu yok — tempo farkı
## race_grid_data skill_pace ile). Pilot veritabanında yoksa nötr.
func _ai_driver_stats(entry: Dictionary) -> Dictionary:
	var stats: Dictionary = PartManager.get_neutral_car_stats()
	var driver: Dictionary = DriverDatabase.find_by_short_name(String(entry.get("short_name", "")))
	if driver.is_empty():
		return stats
	var b: Dictionary = DriverDatabase.get_driver_effective_bonuses(String(driver["id"]), 1)
	stats["driver_id"] = String(driver["id"])
	stats["driver_late_braking_bonus"] = float(b["late_braking_add"])
	stats["driver_clean_air_add"] = float(b["clean_air_add"])
	stats["driver_start_launch_mult"] = float(b["start_launch_mult"])
	stats["driver_on_overtake_boost_pct"] = float(b["on_overtake_boost_pct"])
	stats["driver_kerb_loss_mult"] = float(b["kerb_loss_mult"])
	stats["driver_contact_loss_mult"] = float(b["contact_loss_mult"])
	stats["driver_slipstream_mult_add"] = float(b["slipstream_mult_add"])
	stats["driver_overtake_duration_add"] = float(b["overtake_duration_add"])
	stats["driver_overtake_cooldown_mult"] = float(b["overtake_cooldown_mult"])
	stats["driver_tire_wear_mult"] = float(b["tire_wear_mult"])
	return stats


# ==============================================================================
# ONLINE (NetSession → RaceManager)
# ==============================================================================
## Bu makinede simüle edilen araçların durumları: istemci yalnız kendi aracı, host kendi aracı + AI.
func _net_send_states() -> void:
	var batch: Array = []
	for car: F1Car in cars:
		if car.net_proxy:
			continue
		batch.append(car.net_pack_state())
	NetSession.send_states(batch)


## Host: herkes hazır → aynı sönme gecikmesiyle ışıklar.
func net_begin_lights(lights_out_delay: float) -> void:
	if race_state != RaceState.SETUP:
		return
	_begin_lights()
	_lights_out_delay = lights_out_delay


func net_lights_out() -> void:
	_net_lights_out_received = true
	if race_state == RaceState.LIGHTS and _lights_lit >= 5:
		_lights_out()


## Gelen durum paketi. Güvenlik: istemci yalnız kendi aracını, host (peer 1) AI'ları da gönderebilir.
func net_apply_states(sender: int, batch: Array) -> void:
	var now: float = float(Time.get_ticks_usec()) / 1000000.0
	for raw: Variant in batch:
		if not (raw is Array) or (raw as Array).is_empty():
			continue
		var state: Array = raw
		var car: F1Car = _find_car(String(state[0]))
		if car == null or not car.net_proxy:
			continue
		if car.net_peer_id != sender and not (sender == 1 and car.net_peer_id == 0):
			continue
		car.net_push_state(state, now)


func net_car_finished(sender: int, car_id: String, finish_time: float) -> void:
	var car: F1Car = _find_car(car_id)
	if car == null or not car.net_proxy or car.net_peer_id != sender or car.has_finished:
		return
	car.has_finished = true
	car.finish_time = finish_time


func net_card_taken(sender: int, car_id: String, card_id: String, rarity: int) -> void:
	var car: F1Car = _find_car(car_id)
	if car == null or car.net_peer_id != sender:
		return
	_announce_ai_card(car, SkillCardDatabase.build_card(card_id, rarity))


## Bir oyuncu koptu: aracı yarış dışı (DNF).
func net_peer_left(peer_id: int) -> void:
	for car: F1Car in cars:
		if car.net_proxy and car.net_peer_id == peer_id and not car.has_finished:
			car.is_retired = true
			car.retire_reason = "Bağlantı koptu"
			if _flash_box != null:
				UiKit.flash_message(_flash_box, "%s BAĞLANTISI KOPTU" % car.driver_name.to_upper(), UiKit.COLOR_BRAKE, 1.6)


## Host koptu: diğer tüm araçlar yarış dışı, sen yarışı tek başına bitirebilirsin.
func net_host_lost() -> void:
	for car: F1Car in cars:
		if car.net_proxy and not car.has_finished:
			car.is_retired = true
			car.retire_reason = "Bağlantı koptu"
	if _flash_box != null:
		UiKit.flash_message(_flash_box, "LOBİ SAHİBİYLE BAĞLANTI KOPTU", UiKit.COLOR_BRAKE, 2.5)
