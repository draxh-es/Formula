class_name ScrubDebugOverlay
extends CanvasLayer
## F1 AutoRace PC — Yatay sürtünme (scrub) debug göstergesi (yalnızca oyuncu aracı).
##
## Kapatmak için: res://resources/car_physics_default.tres → Hata Ayıklama → debug_scrub_overlay = false
## (ya da car_physics.gd içindeki varsayılan). Fiziği okur, hiçbir şey yazmaz (determinizmi etkilemez).
## Gösterilen: ölçülen yatay hız, o tick'teki hız kaybı, otomatik pilot hedefi, geçici tavan, gerçek hız.

const REFRESH_INTERVAL: float = 0.1

var _car: F1Car = null
var _label: Label = null
var _timer: float = 0.0
## Son yatay hareket penceresinde biriken toplam sürtünme kaybı (km/s); hareket durunca 2 sn sonra sıfırlanır.
var _window_loss_kmh: float = 0.0
var _idle_time: float = 0.0


func _init(car: F1Car) -> void:
	_car = car
	layer = 60
	name = "ScrubDebugOverlay"


func _ready() -> void:
	var panel: PanelContainer = PanelContainer.new()
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.0, 0.0, 0.0, 0.62)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(8.0)
	panel.add_theme_stylebox_override("panel", style)
	panel.anchor_left = 0.0
	panel.anchor_right = 0.0
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = 16.0
	panel.offset_top = -10.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 13)
	_label.add_theme_color_override("font_color", Color(0.75, 1.0, 0.8))
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(_label)


func _physics_process(delta: float) -> void:
	if _car == null:
		return
	# Hareket penceresi toplamı (yalnızca gösterim için; fizik değişmez).
	_window_loss_kmh += _car.scrub_decel * delta * 3.6
	if absf(_car.scrub_lateral_speed) > 0.2:
		_idle_time = 0.0
	else:
		_idle_time += delta
		if _idle_time > 2.0:
			_window_loss_kmh = 0.0


func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0 or _car == null or _label == null:
		return
	_timer = REFRESH_INTERVAL
	var dt: float = 1.0 / float(Engine.physics_ticks_per_second)
	var cap_text: String = "—" if _car.scrub_speed_cap == INF else "%.1f km/s" % (_car.scrub_speed_cap * 3.6)
	_label.text = "YATAY SÜRTÜNME (debug)\nYatay hız: %+.2f m/sn\nTick kaybı: %.3f km/s  (%.2f m/sn²)\nHareket kaybı: %.1f km/s\nHedef: %.1f km/s\nTavan: %s\nGerçek: %.1f km/s\nGaz %.2f  •  Fren %.2f" % [
		_car.scrub_lateral_speed, _car.scrub_decel * dt * 3.6, _car.scrub_decel, _window_loss_kmh,
		_car.auto_target_speed * 3.6, cap_text, _car.current_speed * 3.6,
		_car.controls.throttle, _car.controls.brake]
