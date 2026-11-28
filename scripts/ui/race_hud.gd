class_name RaceHUD
extends Control
## F1 AutoRace PC — Yarış HUD bileşeni (Aşama 14).
##   • Kokpit: 8 vitesli vites göstergesi + 15 LED devir ışığı (yeşil / kırmızı / mavi, vites uyarısı yanıp söner)
##   • Yakınlık radarı: sol / sağda 5.5 m içinde araç varsa turuncu uyarı çubukları
##   • Mini harita (TrackMinimap): pit yolu, sarı sektör, Güvenlik Aracı, oyuncu en üstte
##   • Arka ayna (görsel paket): üst ortada, Ayarlar → Ekran & Grafik → "Arka Ayna" ile kapatılabilir
## Sıralama kulesi, ışıklar / bayrak bandı / pit şeridi, GP strateji kutusu ve yetenek paneli RaceManager'da kalır
## (çalışan büyük dosya hedefli düzenlendi — bkz. Aşama 14 notu).

## Vites üst hız sınırları (km/s) — 8 ileri vites; 8. vites 400 km/s (yumuşak hız sınırının güvenlik tavanı).
const GEAR_TOPS: Array[float] = [95.0, 135.0, 170.0, 205.0, 240.0, 275.0, 310.0, 400.0]
const LED_COUNT: int = 15
const LED_START_RPM: float = 0.60
const SHIFT_FLASH_RPM: float = 0.97
const PROXIMITY_LONG_RANGE: float = 5.5

var minimap: TrackMinimap
var cockpit_panel: PanelContainer
const COCKPIT_WIDTH: float = 470.0
## Gösterge yüksekliği ve ekran altından boşluk (alttaki tuş ipucu satırı görünür kalır).
const COCKPIT_HEIGHT: float = 112.0
const COCKPIT_BOTTOM_MARGIN: float = 40.0
const SPEED_BAR_MAX_KMH: float = 350.0
var _speed_label: Label
var _speed_bar: ProgressBar
var _speed_fill: StyleBoxFlat
var _badge_slip: PanelContainer
var _badge_overtake: PanelContainer
var _badge_brake: PanelContainer
var _badge_attack: PanelContainer
var _badge_blocked: PanelContainer
var _last_speed_text: String = ""
var _overtake_label: Label
var _overtake_bar: ProgressBar
var _overtake_fill: StyleBoxFlat
var _overtake_state: int = -1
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
const MIRROR_SIZE: Vector2 = Vector2(360.0, 78.0)
var _mirror_frame: PanelContainer
var _mirror_viewport: SubViewport
var _mirror_camera: Camera3D
var _mirror_target: F1Car
var _mirror_tick: int = 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_cockpit()
	_build_radar()
	_build_minimap()


## Vites + vites içi devir oranı (0..1). Vites geçişinden sonra devir ~%55'ten başlar.
static func compute_gear_rpm(speed_kmh: float, top_kmh: float = 0.0) -> Vector2:
	# ses-efekt: azami hız verilirse motor sesiyle aynı sanal 8 vites modeli (8. vites azami hızda biter).
	if top_kmh > 0.0:
		return EngineSynth.compute_gear_rpm(speed_kmh, top_kmh)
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


# ==============================================================================
# ARKA AYNA (görsel paket) — üst ortada F1 tarzı mini dikiz aynası
# ==============================================================================
## Ana dünyayı paylaşan küçük bir SubViewport; kamera oyuncunun arka kanadının hemen arkasından geriye bakar.
## Görüntü gerçek ayna gibi yatay çevrilir. Düşük çözünürlük + her 2 karede bir güncelleme (FPS dostu).
func setup_rear_mirror(world: World3D, target_car: F1Car) -> void:
	_mirror_target = target_car
	_mirror_frame = PanelContainer.new()
	_mirror_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mirror_frame.set_anchor(SIDE_LEFT, 0.5)
	_mirror_frame.set_anchor(SIDE_RIGHT, 0.5)
	_mirror_frame.offset_left = -MIRROR_SIZE.x * 0.5 - 6.0
	_mirror_frame.offset_right = MIRROR_SIZE.x * 0.5 + 6.0
	_mirror_frame.offset_top = 10.0
	_mirror_frame.offset_bottom = 10.0 + MIRROR_SIZE.y + 12.0
	var frame_style: StyleBoxFlat = UiKit.make_style(Color(0.02, 0.02, 0.025, 0.95), 22, Color(0.16, 0.17, 0.2), 3, 6, 6)
	frame_style.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	frame_style.shadow_size = 6
	_mirror_frame.add_theme_stylebox_override("panel", frame_style)
	add_child(_mirror_frame)
	_mirror_viewport = SubViewport.new()
	_mirror_viewport.size = Vector2i(int(MIRROR_SIZE.x), int(MIRROR_SIZE.y))
	_mirror_viewport.world_3d = world
	_mirror_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_mirror_viewport.positional_shadow_atlas_size = 0
	_mirror_frame.add_child(_mirror_viewport)
	_mirror_camera = Camera3D.new()
	_mirror_camera.fov = 48.0
	_mirror_camera.near = 0.3
	_mirror_camera.far = 450.0
	_mirror_viewport.add_child(_mirror_camera)
	_mirror_camera.current = true
	var image: TextureRect = TextureRect.new()
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	image.texture = _mirror_viewport.get_texture()
	image.flip_h = true
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_SCALE
	image.custom_minimum_size = MIRROR_SIZE
	# Ayna camı: köşeleri yuvarlatılmış görünüm için ince iç çerçeve.
	var glass: PanelContainer = PanelContainer.new()
	glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glass.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	glass.add_theme_stylebox_override("panel", UiKit.make_style(Color.WHITE, 16, UiKit.COLOR_TRANSPARENT, 0, 0, 0))
	glass.add_child(image)
	_mirror_frame.add_child(glass)
	_mirror_frame.visible = false


func set_rear_mirror_visible(visible_now: bool) -> void:
	if _mirror_frame != null:
		_mirror_frame.visible = visible_now


func update_rear_mirror() -> void:
	if _mirror_frame == null or not _mirror_frame.visible or _mirror_target == null or not is_instance_valid(_mirror_target):
		return
	_mirror_tick += 1
	if _mirror_tick % 2 != 0:
		return
	var xf: Transform3D = _mirror_target.global_transform
	var eye: Vector3 = xf * Vector3(0.0, 0.95, 2.75)
	var look: Vector3 = xf * Vector3(0.0, 0.55, 40.0)
	_mirror_camera.global_transform = Transform3D(Basis.looking_at(look - eye, Vector3.UP), eye)
	_mirror_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func update_minimap(cars_data: Array[Dictionary], safety_car_ratio: float, yellow_sector: int) -> void:
	minimap.update_markers(cars_data, safety_car_ratio, yellow_sector)


## Her kare: vites / LED. Dönen: Vector2(gear, rpm) — motor sesi de aynı değeri kullanır.
func update_cockpit(dt: float, speed_kmh: float, in_pit_limiter: bool, is_stopped: bool, top_kmh: float = 0.0) -> Vector2:
	var gear_rpm: Vector2 = compute_gear_rpm(speed_kmh, top_kmh)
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
	# Son viteste (üst vites yok) LED yanıp sönmez; azami hızda tüm LED sabit yanar.
	var flashing: bool = rpm >= SHIFT_FLASH_RPM and not in_pit_limiter and int(gear_rpm.x) < EngineSynth.GEAR_COUNT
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


## Alt orta gösterge — ilk (v1.0.0) tasarımın görünümü, tek panelde ve daha kısa:
##   1. satır: sarı vites | 15 devir LED'i | büyük hız + KM/H
##   2. satır: renk geçişli hız çubuğu (yeşil → sarı → kırmızı)
##   3. satır: OVERTAKE / DRS AÇIK / BEKLEME çubuğu
##   4. satır: durum rozetleri (HAVA KORİDORU, OVERTAKE / DRS, ATAK, FREN, BLOKLANDI)
## Alttaki tuş ipucu satırını kapatmaması için ekranın altından biraz yukarıda durur.
func _build_cockpit() -> void:
	var panel: PanelContainer = PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.set_anchor(SIDE_LEFT, 0.5)
	panel.set_anchor(SIDE_RIGHT, 0.5)
	panel.set_anchor(SIDE_TOP, 1.0)
	panel.set_anchor(SIDE_BOTTOM, 1.0)
	panel.offset_left = -COCKPIT_WIDTH * 0.5
	panel.offset_right = COCKPIT_WIDTH * 0.5
	panel.offset_top = -COCKPIT_BOTTOM_MARGIN - COCKPIT_HEIGHT
	panel.offset_bottom = -COCKPIT_BOTTOM_MARGIN
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.add_theme_stylebox_override("panel", UiKit.make_style(Color(0.06, 0.07, 0.09, 0.80), 12, UiKit.COLOR_BORDER, 1, 14, 7))
	cockpit_panel = panel
	add_child(panel)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(box)

	# 1) Vites | LED | hız
	var main_row: HBoxContainer = HBoxContainer.new()
	main_row.add_theme_constant_override("separation", 10)
	main_row.alignment = BoxContainer.ALIGNMENT_CENTER
	main_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(main_row)
	var gear_box: VBoxContainer = VBoxContainer.new()
	gear_box.add_theme_constant_override("separation", -7)
	gear_box.custom_minimum_size = Vector2(42.0, 0.0)
	gear_box.alignment = BoxContainer.ALIGNMENT_CENTER
	gear_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gear_label = UiKit.make_label("N", 28, UiKit.COLOR_PLAYER, true)
	_gear_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gear_box.add_child(_gear_label)
	_gear_caption = UiKit.make_label("VİTES", 9, UiKit.COLOR_TEXT_DIM, true)
	_gear_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gear_box.add_child(_gear_caption)
	main_row.add_child(gear_box)
	main_row.add_child(_make_divider())

	var leds_row: HBoxContainer = HBoxContainer.new()
	leds_row.add_theme_constant_override("separation", 4)
	leds_row.alignment = BoxContainer.ALIGNMENT_CENTER
	leds_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	leds_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_row.add_child(leds_row)
	_led_off_style = UiKit.make_style(Color(0.14, 0.15, 0.18, 0.9), 7, Color(0.0, 0.0, 0.0, 0.5), 1, 0, 0)
	_led_flash_style = UiKit.make_style(Color(0.35, 0.55, 1.0), 7, Color(0.7, 0.85, 1.0), 1, 0, 0)
	_led_flash_style.shadow_color = Color(0.3, 0.5, 1.0, 0.8)
	_led_flash_style.shadow_size = 4
	for i: int in range(LED_COUNT):
		var color: Color = Color(0.15, 0.9, 0.3) if i < 5 else (Color(1.0, 0.15, 0.1) if i < 10 else Color(0.3, 0.5, 1.0))
		var on: StyleBoxFlat = UiKit.make_style(color, 7, color.lightened(0.4), 1, 0, 0)
		on.shadow_color = Color(color.r, color.g, color.b, 0.6)
		on.shadow_size = 3
		_led_on_styles.append(on)
		var led: Panel = Panel.new()
		led.custom_minimum_size = Vector2(13.0, 13.0)
		led.mouse_filter = Control.MOUSE_FILTER_IGNORE
		led.add_theme_stylebox_override("panel", _led_off_style)
		leds_row.add_child(led)
		_leds.append(led)

	main_row.add_child(_make_divider())
	_speed_label = UiKit.make_label("0", 36, UiKit.COLOR_TEXT, true)
	_speed_label.custom_minimum_size = Vector2(74.0, 0.0)
	_speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	main_row.add_child(_speed_label)
	var unit: Label = UiKit.make_label("KM/H", 12, UiKit.COLOR_TEXT_DIM, true)
	unit.size_flags_vertical = Control.SIZE_SHRINK_END
	main_row.add_child(unit)

	# 2) Renk geçişli hız çubuğu
	_speed_fill = UiKit.make_style(UiKit.COLOR_SUCCESS, 3, UiKit.COLOR_TRANSPARENT, 0, 0, 0)
	_speed_bar = _make_bar(_speed_fill, 7.0, SPEED_BAR_MAX_KMH)
	box.add_child(_speed_bar)

	# 3) Overtake / DRS çubuğu
	var overtake_row: HBoxContainer = HBoxContainer.new()
	overtake_row.add_theme_constant_override("separation", 8)
	overtake_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(overtake_row)
	_overtake_label = UiKit.make_label("OVERTAKE", 10, UiKit.COLOR_TEXT_DIM, true)
	_overtake_label.custom_minimum_size = Vector2(70.0, 0.0)
	overtake_row.add_child(_overtake_label)
	_overtake_fill = UiKit.make_style(UiKit.COLOR_SLIPSTREAM, 3, UiKit.COLOR_TRANSPARENT, 0, 0, 0)
	_overtake_bar = _make_bar(_overtake_fill, 5.0, 1.0)
	_overtake_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_overtake_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	overtake_row.add_child(_overtake_bar)

	# 4) Durum rozetleri
	var badges: HBoxContainer = HBoxContainer.new()
	badges.alignment = BoxContainer.ALIGNMENT_CENTER
	badges.add_theme_constant_override("separation", 6)
	badges.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(badges)
	_badge_slip = UiKit.make_badge("HAVA KORİDORU")
	_badge_overtake = UiKit.make_badge("OVERTAKE / DRS")
	_badge_brake = UiKit.make_badge("FREN")
	_badge_attack = UiKit.make_badge("ATAK")
	_badge_blocked = UiKit.make_badge("BLOKLANDI")
	for badge: PanelContainer in [_badge_slip, _badge_overtake, _badge_attack, _badge_brake, _badge_blocked]:
		badges.add_child(badge)


func _make_divider() -> ColorRect:
	var divider: ColorRect = ColorRect.new()
	divider.color = Color(1.0, 1.0, 1.0, 0.12)
	divider.custom_minimum_size = Vector2(1.0, 34.0)
	divider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return divider


func _make_bar(fill: StyleBoxFlat, height: float, max_value: float) -> ProgressBar:
	var bar: ProgressBar = ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = max_value
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0.0, height)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("background", UiKit.make_style(Color(0.0, 0.0, 0.0, 0.55), 3, UiKit.COLOR_TRANSPARENT, 0, 0, 0))
	bar.add_theme_stylebox_override("fill", fill)
	return bar


## Göstergede hız, hız çubuğu, Overtake/DRS durumu ve rozetler (her kare; stiller yalnızca değişince güncellenir).
func update_speed_display(car: F1Car) -> void:
	if car == null or _speed_label == null:
		return
	var kmh: float = car.get_speed_kmh()
	var text: String = "%d" % roundi(kmh)
	if text != _last_speed_text:
		_last_speed_text = text
		_speed_label.text = text
		_speed_bar.value = kmh
		# Renk geçişi: düşük hız yeşil → orta sarı → yüksek hız kırmızı.
		var t: float = clampf(kmh / 330.0, 0.0, 1.0)
		if t < 0.55:
			_speed_fill.bg_color = UiKit.COLOR_SUCCESS.lerp(Color(1.0, 0.82, 0.15), t / 0.55)
		else:
			_speed_fill.bg_color = Color(1.0, 0.82, 0.15).lerp(UiKit.COLOR_ACCENT, (t - 0.55) / 0.45)
	# Rozetler (UiKit.set_badge_active durum değişmedikçe hiçbir şey yapmaz).
	UiKit.set_badge_active(_badge_slip, car.is_in_slipstream, UiKit.COLOR_SLIPSTREAM)
	UiKit.set_badge_active(_badge_overtake, car.is_overtake_mode, UiKit.COLOR_OVERTAKE)
	UiKit.set_badge_active(_badge_brake, car.is_braking, UiKit.COLOR_BRAKE)
	UiKit.set_badge_active(_badge_attack, car.attack_active, UiKit.COLOR_BLOCKED)
	UiKit.set_badge_active(_badge_blocked, car.is_blocked, UiKit.COLOR_BLOCKED)
	_overtake_bar.value = car.get_overtake_bar_value()
	var state: int = 0
	if car.is_overtake_mode:
		state = 1
	elif car.overtake_cooldown > 0.0:
		state = 2
		_overtake_bar.value = 1.0 - car.overtake_cooldown / F1Car.OVERTAKE_COOLDOWN
	if state == _overtake_state:
		return
	_overtake_state = state
	match state:
		1:
			_overtake_fill.bg_color = UiKit.COLOR_OVERTAKE
			_overtake_label.text = "DRS AÇIK"
		2:
			_overtake_fill.bg_color = UiKit.COLOR_TEXT_DIM
			_overtake_label.text = "BEKLEME"
		_:
			_overtake_fill.bg_color = UiKit.COLOR_SLIPSTREAM
			_overtake_label.text = "OVERTAKE"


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
