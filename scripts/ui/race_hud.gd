class_name RaceHUD
extends Control
## F1 AutoRace PC — Yarış HUD bileşeni (Aşama 14).
##   • Kokpit: 8 vitesli vites göstergesi + 15 LED devir ışığı (yeşil / kırmızı / mavi, vites uyarısı yanıp söner)
##   • Yakınlık radarı: sol / sağda 5.5 m içinde araç varsa turuncu uyarı çubukları
##   • Mini harita (TrackMinimap): pit yolu, sarı sektör, Güvenlik Aracı, oyuncu en üstte
## Sıralama kulesi, ışıklar / bayrak bandı / pit şeridi, GP strateji kutusu ve yetenek paneli RaceManager'da kalır
## (çalışan büyük dosya hedefli düzenlendi — bkz. Aşama 14 notu).

## Vites üst hız sınırları (km/s) — 8 ileri vites, 362 km/s mutlak sınır.
const GEAR_TOPS: Array[float] = [95.0, 135.0, 170.0, 205.0, 240.0, 275.0, 310.0, 362.0]
const LED_COUNT: int = 15
const LED_START_RPM: float = 0.60
const SHIFT_FLASH_RPM: float = 0.97
const PROXIMITY_LONG_RANGE: float = 5.5

var minimap: TrackMinimap
var _gear_label: Label
var _gear_caption: Label
var _leds: Array[Panel] = []
var _led_on_styles: Array[StyleBoxFlat] = []
var _led_off_style: StyleBoxFlat
var _led_flash_style: StyleBoxFlat
var _lit_count: int = -1
var _flash_state: bool = false
var _flash_timer: float = 0.0
var _radar_left: Panel
var _radar_right: Panel
var _last_gear_text: String = ""


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_cockpit()
	_build_radar()
	_build_minimap()


## Vites + vites içi devir oranı (0..1). Vites geçişinden sonra devir ~%55'ten başlar.
static func compute_gear_rpm(speed_kmh: float) -> Vector2:
	var speed: float = maxf(speed_kmh, 0.0)
	var previous_top: float = 0.0
	for i: int in range(GEAR_TOPS.size()):
		var top: float = GEAR_TOPS[i]
		if speed <= top or i == GEAR_TOPS.size() - 1:
			var frac: float = clampf((speed - previous_top) / maxf(top - previous_top, 1.0), 0.0, 1.0)
			var rpm: float = lerpf(0.18, 1.0, frac) if i == 0 else lerpf(0.55, 1.0, frac)
			return Vector2(float(i + 1), rpm)
		previous_top = top
	return Vector2(8.0, 1.0)


func setup(spline: TrackSpline, track_data: Dictionary, is_gp: bool) -> void:
	minimap.setup_track(spline, track_data, is_gp)


func update_minimap(cars_data: Array[Dictionary], safety_car_ratio: float, yellow_sector: int) -> void:
	minimap.update_markers(cars_data, safety_car_ratio, yellow_sector)


## Her kare: vites / LED. Dönen: Vector2(gear, rpm) — motor sesi de aynı değeri kullanır.
func update_cockpit(dt: float, speed_kmh: float, in_pit_limiter: bool, is_stopped: bool) -> Vector2:
	var gear_rpm: Vector2 = compute_gear_rpm(speed_kmh)
	var gear_text: String = "%d" % int(gear_rpm.x)
	var caption: String = "VİTES"
	if in_pit_limiter:
		gear_text = "P"
		caption = "LİMİTÖR"
	elif is_stopped:
		gear_text = "N"
	if gear_text != _last_gear_text:
		_last_gear_text = gear_text
		_gear_label.text = gear_text
		_gear_caption.text = caption
	var rpm: float = gear_rpm.y if not is_stopped else 0.1
	var lit: int = clampi(int(round((rpm - LED_START_RPM) / (1.0 - LED_START_RPM) * float(LED_COUNT))), 0, LED_COUNT)
	if in_pit_limiter:
		lit = 0
	var flashing: bool = rpm >= SHIFT_FLASH_RPM and not in_pit_limiter
	if flashing:
		_flash_timer += dt
		var state: bool = fmod(_flash_timer, 0.16) < 0.08
		if state != _flash_state or _lit_count != -2:
			_flash_state = state
			_lit_count = -2
			for led: Panel in _leds:
				led.add_theme_stylebox_override("panel", _led_flash_style if state else _led_off_style)
	elif lit != _lit_count:
		_lit_count = lit
		_flash_timer = 0.0
		for i: int in range(_leds.size()):
			_leds[i].add_theme_stylebox_override("panel", _led_on_styles[i] if i < lit else _led_off_style)
	return gear_rpm


func set_proximity_warnings(left_close: bool, right_close: bool) -> void:
	if _radar_left.visible != left_close:
		_radar_left.visible = left_close
	if _radar_right.visible != right_close:
		_radar_right.visible = right_close


## Oyuncuya göre yan araç tespiti: |boyuna fark| < 5.5 m ve yanal olarak yakın.
static func compute_proximity(player_car: F1Car, all_cars: Array[F1Car], spline: TrackSpline) -> Vector2i:
	var left: int = 0
	var right: int = 0
	if player_car == null or player_car.is_out_of_play():
		return Vector2i.ZERO
	var half_width: float = player_car.get_usable_half_width()
	for other: F1Car in all_cars:
		if other == player_car or other.is_out_of_play():
			continue
		var long_diff: float = spline.distance_delta(player_car.distance_on_track, other.distance_on_track)
		if absf(long_diff) >= PROXIMITY_LONG_RANGE:
			continue
		var lat_m: float = (other.lateral_pos - player_car.lateral_pos) * half_width
		if absf(lat_m) > 4.5:
			continue
		if lat_m < 0.0:
			left = 1
		else:
			right = 1
	return Vector2i(left, right)


func _build_cockpit() -> void:
	var panel: PanelContainer = PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.set_anchor(SIDE_LEFT, 0.5)
	panel.set_anchor(SIDE_RIGHT, 0.5)
	panel.set_anchor(SIDE_TOP, 1.0)
	panel.set_anchor(SIDE_BOTTOM, 1.0)
	panel.offset_left = -190.0
	panel.offset_right = 190.0
	panel.offset_top = -204.0
	panel.offset_bottom = -160.0
	panel.add_theme_stylebox_override("panel", UiKit.make_style(Color(0.03, 0.035, 0.05, 0.9), 10, UiKit.COLOR_BORDER, 1, 10, 4))
	add_child(panel)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(row)
	var gear_box: VBoxContainer = VBoxContainer.new()
	gear_box.add_theme_constant_override("separation", -4)
	gear_box.custom_minimum_size = Vector2(54.0, 0.0)
	gear_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gear_label = UiKit.make_label("N", 24, UiKit.COLOR_PLAYER, true)
	_gear_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gear_box.add_child(_gear_label)
	_gear_caption = UiKit.make_label("VİTES", 8, UiKit.COLOR_TEXT_DIM, true)
	_gear_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gear_box.add_child(_gear_caption)
	row.add_child(gear_box)
	var leds_row: HBoxContainer = HBoxContainer.new()
	leds_row.add_theme_constant_override("separation", 4)
	leds_row.alignment = BoxContainer.ALIGNMENT_CENTER
	leds_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	leds_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(leds_row)
	_led_off_style = UiKit.make_style(Color(0.12, 0.13, 0.16), 7, Color(0.0, 0.0, 0.0, 0.6), 1, 0, 0)
	_led_flash_style = UiKit.make_style(Color(0.35, 0.55, 1.0), 7, Color(0.7, 0.85, 1.0), 1, 0, 0)
	_led_flash_style.shadow_color = Color(0.3, 0.5, 1.0, 0.8)
	_led_flash_style.shadow_size = 6
	for i: int in range(LED_COUNT):
		var color: Color = Color(0.15, 0.9, 0.3) if i < 5 else (Color(1.0, 0.15, 0.1) if i < 10 else Color(0.3, 0.5, 1.0))
		var on: StyleBoxFlat = UiKit.make_style(color, 7, color.lightened(0.4), 1, 0, 0)
		on.shadow_color = Color(color.r, color.g, color.b, 0.6)
		on.shadow_size = 4
		_led_on_styles.append(on)
		var led: Panel = Panel.new()
		led.custom_minimum_size = Vector2(15.0, 15.0)
		led.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		led.mouse_filter = Control.MOUSE_FILTER_IGNORE
		led.add_theme_stylebox_override("panel", _led_off_style)
		leds_row.add_child(led)
		_leds.append(led)


func _build_radar() -> void:
	_radar_left = _make_radar_bar(-1.0)
	_radar_right = _make_radar_bar(1.0)


func _make_radar_bar(side: float) -> Panel:
	var bar: Panel = Panel.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.set_anchor(SIDE_LEFT, 0.5)
	bar.set_anchor(SIDE_RIGHT, 0.5)
	bar.set_anchor(SIDE_TOP, 1.0)
	bar.set_anchor(SIDE_BOTTOM, 1.0)
	var x: float = 250.0 * side
	bar.offset_left = x - 7.0
	bar.offset_right = x + 7.0
	bar.offset_top = -360.0
	bar.offset_bottom = -230.0
	var style: StyleBoxFlat = UiKit.make_style(Color(1.0, 0.55, 0.1, 0.85), 7, Color(1.0, 0.85, 0.5), 1, 0, 0)
	style.shadow_color = Color(1.0, 0.5, 0.05, 0.6)
	style.shadow_size = 10
	bar.add_theme_stylebox_override("panel", style)
	bar.visible = false
	add_child(bar)
	return bar


func _build_minimap() -> void:
	var map_panel: PanelContainer = PanelContainer.new()
	map_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_panel.set_anchor(SIDE_LEFT, 1.0)
	map_panel.set_anchor(SIDE_RIGHT, 1.0)
	map_panel.offset_left = -266.0
	map_panel.offset_right = -14.0
	map_panel.offset_top = 14.0
	map_panel.offset_bottom = 266.0
	map_panel.add_theme_stylebox_override("panel", UiKit.make_style(Color(0.06, 0.07, 0.09, 0.85), 14, UiKit.COLOR_BORDER, 2, 6, 6))
	minimap = TrackMinimap.new()
	minimap.custom_minimum_size = Vector2(238.0, 238.0)
	map_panel.add_child(minimap)
	add_child(map_panel)
