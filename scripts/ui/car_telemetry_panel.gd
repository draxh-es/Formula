class_name CarTelemetryPanel
extends PanelContainer
## F1 AutoRace PC — Alt orta hız göstergesi: büyük KM/H, renk geçişli hız barı,
## ince Overtake/DRS barı ve durum rozetleri (HAVA KORİDORU, OVERTAKE / DRS, FREN, BLOKLANDI).

const SPEED_BAR_MAX_KMH: float = 350.0

var _speed_label: Label
var _speed_fill: StyleBoxFlat
var _speed_bar: ProgressBar
var _overtake_fill: StyleBoxFlat
var _overtake_bar: ProgressBar
var _overtake_label: Label
var _badge_slip: PanelContainer
var _badge_overtake: PanelContainer
var _badge_brake: PanelContainer
var _badge_blocked: PanelContainer
var _last_speed_text: String = ""


func _init(show_badges: bool = true) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", UiKit.make_style(Color(0.06, 0.07, 0.09, 0.82), 12, UiKit.COLOR_BORDER, 1, 18, 10))
	custom_minimum_size = Vector2(380.0, 0.0)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vbox)

	var speed_row: HBoxContainer = HBoxContainer.new()
	speed_row.alignment = BoxContainer.ALIGNMENT_CENTER
	speed_row.add_theme_constant_override("separation", 8)
	speed_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_speed_label = UiKit.make_label("0", 46, UiKit.COLOR_TEXT, true)
	_speed_label.custom_minimum_size = Vector2(120.0, 0.0)
	_speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	speed_row.add_child(_speed_label)
	var unit: Label = UiKit.make_label("KM/H", 16, UiKit.COLOR_TEXT_DIM, true)
	unit.size_flags_vertical = Control.SIZE_SHRINK_END
	speed_row.add_child(unit)
	vbox.add_child(speed_row)

	_speed_fill = UiKit.make_style(UiKit.COLOR_SUCCESS, 4, UiKit.COLOR_TRANSPARENT, 0, 0, 0)
	_speed_bar = _make_bar(_speed_fill, 10.0, SPEED_BAR_MAX_KMH)
	vbox.add_child(_speed_bar)

	var overtake_row: HBoxContainer = HBoxContainer.new()
	overtake_row.add_theme_constant_override("separation", 8)
	overtake_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overtake_label = UiKit.make_label("OVERTAKE", 10, UiKit.COLOR_TEXT_DIM, true)
	_overtake_label.custom_minimum_size = Vector2(72.0, 0.0)
	overtake_row.add_child(_overtake_label)
	_overtake_fill = UiKit.make_style(UiKit.COLOR_SLIPSTREAM, 3, UiKit.COLOR_TRANSPARENT, 0, 0, 0)
	_overtake_bar = _make_bar(_overtake_fill, 5.0, 1.0)
	_overtake_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_overtake_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	overtake_row.add_child(_overtake_bar)
	vbox.add_child(overtake_row)

	var badges: HBoxContainer = HBoxContainer.new()
	badges.alignment = BoxContainer.ALIGNMENT_CENTER
	badges.add_theme_constant_override("separation", 6)
	badges.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge_slip = UiKit.make_badge("HAVA KORİDORU")
	_badge_overtake = UiKit.make_badge("OVERTAKE / DRS")
	_badge_brake = UiKit.make_badge("FREN")
	_badge_blocked = UiKit.make_badge("BLOKLANDI")
	for badge: PanelContainer in [_badge_slip, _badge_overtake, _badge_brake, _badge_blocked]:
		badges.add_child(badge)
	badges.visible = show_badges
	vbox.add_child(badges)


func update_from_car(car: F1Car) -> void:
	if car == null:
		return
	var kmh: float = car.get_speed_kmh()
	var text: String = "%d" % roundi(kmh)
	if text != _last_speed_text:
		_last_speed_text = text
		_speed_label.text = text
	_speed_bar.value = kmh
	# Renk geçişi: düşük hız yeşil -> orta sarı -> yüksek hız kırmızı.
	var t: float = clampf(kmh / 330.0, 0.0, 1.0)
	if t < 0.55:
		_speed_fill.bg_color = UiKit.COLOR_SUCCESS.lerp(Color(1.0, 0.82, 0.15), t / 0.55)
	else:
		_speed_fill.bg_color = Color(1.0, 0.82, 0.15).lerp(UiKit.COLOR_ACCENT, (t - 0.55) / 0.45)

	_overtake_bar.value = car.get_overtake_bar_value()
	if car.is_overtake_mode:
		_overtake_fill.bg_color = UiKit.COLOR_OVERTAKE
		_overtake_label.text = "DRS AÇIK"
	elif car.overtake_cooldown > 0.0:
		_overtake_fill.bg_color = UiKit.COLOR_TEXT_DIM
		_overtake_bar.value = 1.0 - car.overtake_cooldown / F1Car.OVERTAKE_COOLDOWN
		_overtake_label.text = "BEKLEME"
	else:
		_overtake_fill.bg_color = UiKit.COLOR_SLIPSTREAM
		_overtake_label.text = "OVERTAKE"

	UiKit.set_badge_active(_badge_slip, car.is_in_slipstream, UiKit.COLOR_SLIPSTREAM)
	UiKit.set_badge_active(_badge_overtake, car.is_overtake_mode, UiKit.COLOR_OVERTAKE)
	UiKit.set_badge_active(_badge_brake, car.is_braking, UiKit.COLOR_BRAKE)
	UiKit.set_badge_active(_badge_blocked, car.is_blocked, UiKit.COLOR_BLOCKED)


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


## Paneli ekranın alt ortasına yerleştirir.
func anchor_bottom_center(bottom_margin: float = 16.0) -> void:
	set_anchor(SIDE_LEFT, 0.5)
	set_anchor(SIDE_RIGHT, 0.5)
	set_anchor(SIDE_TOP, 1.0)
	set_anchor(SIDE_BOTTOM, 1.0)
	offset_left = -200.0
	offset_right = 200.0
	offset_top = -150.0
	offset_bottom = -bottom_margin
	grow_vertical = Control.GROW_DIRECTION_BEGIN


## Görsel paket: sağ alt köşe yerleşimi (araç ekranın alt ortasında görünür kalsın diye).
func anchor_bottom_right(right_margin: float = 14.0, bottom_margin: float = 14.0, width: float = 340.0) -> void:
	custom_minimum_size.x = width
	set_anchor(SIDE_LEFT, 1.0)
	set_anchor(SIDE_RIGHT, 1.0)
	set_anchor(SIDE_TOP, 1.0)
	set_anchor(SIDE_BOTTOM, 1.0)
	offset_left = -right_margin - width
	offset_right = -right_margin
	offset_top = -150.0
	offset_bottom = -bottom_margin
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	grow_vertical = Control.GROW_DIRECTION_BEGIN


## Görsel paket: sağ üst sütun (mini haritanın altı) yerleşimi.
func anchor_top_right(top: float, right_margin: float = 14.0, width: float = 394.0) -> void:
	custom_minimum_size.x = width
	set_anchor(SIDE_LEFT, 1.0)
	set_anchor(SIDE_RIGHT, 1.0)
	set_anchor(SIDE_TOP, 0.0)
	set_anchor(SIDE_BOTTOM, 0.0)
	offset_left = -right_margin - width
	offset_right = -right_margin
	offset_top = top
	offset_bottom = top + 136.0
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	grow_vertical = Control.GROW_DIRECTION_END
