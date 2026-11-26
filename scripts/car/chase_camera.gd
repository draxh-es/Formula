class_name ChaseCamera
extends Camera3D
## F1 AutoRace PC — Tek sabit 3D araç arkası takip kamerası.
##
## Kamera geçişi / kuşbakışı YOKTUR. Kamera pist yönünü takip eder; pist boyunca konumu
## kesindir (yüksek hızda gecikme yok), yalnızca yatay takip ve FOV yumuşatılır.
## update_camera(delta) araçlar güncellendikten SONRA çağrılmalıdır.

const BACK_DISTANCE: float = 6.8
const HEIGHT: float = 3.2
const LOOK_AHEAD: float = 22.0
const LOOK_HEIGHT: float = 0.6
const LATERAL_FOLLOW: float = 0.65
const LATERAL_SMOOTHING: float = 7.0

const FOV_BASE: float = 58.0
const FOV_HIGH_SPEED: float = 63.5
const FOV_OVERTAKE: float = 66.5
const FOV_SPEED_LOW: float = 30.0     # m/sn — bu hızın altında taban FOV
const FOV_SPEED_HIGH: float = 86.0    # m/sn — bu hızda yüksek hız FOV'u
const FOV_SMOOTHING: float = 3.0

const KERB_SHAKE: float = 0.025          # titreşim yoğunluğu 1.0 iken (çimde ~1.6)
const CONTACT_SHAKE: float = 0.07

var target: F1Car = null
## ses-efekt: atanırsa FOV ve yüzey titreşimini SpeedFX hesaplar (efekt bayrağı kapalıyken null → eski davranış).
var speed_fx: SpeedFX = null

var _lateral: float = 0.0
var _shake_time: float = 0.0
var _rumble: float = 0.0


func _on_kerb_rumble(_car: F1Car, intensity: float) -> void:
	_rumble = intensity


func _init() -> void:
	fov = FOV_BASE
	near = 0.1
	far = 4000.0
	name = "ChaseCamera"


func set_target(car: F1Car) -> void:
	# turn-physics: kerb / çim titreşimi aracın kerb_rumble sinyalinden gelir (görsel, fizikten ayrı).
	if target != null and target.kerb_rumble.is_connected(_on_kerb_rumble):
		target.kerb_rumble.disconnect(_on_kerb_rumble)
	_rumble = 0.0
	target = car
	if car != null and not car.kerb_rumble.is_connected(_on_kerb_rumble):
		car.kerb_rumble.connect(_on_kerb_rumble)
	if car != null:
		_lateral = car.lateral_pos * LATERAL_FOLLOW
	snap()


## Yumuşatmayı atlayıp kamerayı anında hedefe yerleştirir (pist değişimi / yeniden başlatma).
func snap() -> void:
	if target == null or target.spline == null:
		return
	_lateral = target.lateral_pos * LATERAL_FOLLOW
	fov = FOV_BASE
	_apply_transform(Vector3.ZERO)


func update_camera(delta: float) -> void:
	if target == null or target.spline == null:
		return
	var smoothing: float = 1.0 - exp(-LATERAL_SMOOTHING * delta)
	_lateral = lerpf(_lateral, target.visual_lateral * LATERAL_FOLLOW, smoothing)

	_shake_time += delta
	var shake: Vector3 = Vector3.ZERO
	if speed_fx != null and is_instance_valid(speed_fx):
		# ses-efekt: SpeedFX etkinken FOV + yüzey titreşimi oradan gelir (yalnızca kamera).
		var fx: Dictionary = speed_fx.compute_camera(delta, fov)
		fov = float(fx["fov"])
		var s: Vector2 = fx["shake"]
		shake = global_transform.basis.x * s.x + global_transform.basis.y * s.y
		if target.is_in_contact:
			shake += Vector3(sin(_shake_time * 61.0) * 0.6, sin(_shake_time * 47.0 + 1.3), 0.0) * CONTACT_SHAKE
	else:
		# Gerçekçi, tok hız hissi: hız ve Overtake/DRS'e göre abartısız FOV.
		var speed_ratio: float = clampf((target.current_speed - FOV_SPEED_LOW) / (FOV_SPEED_HIGH - FOV_SPEED_LOW), 0.0, 1.0)
		var target_fov: float = lerpf(FOV_BASE, FOV_HIGH_SPEED, speed_ratio)
		if target.is_overtake_mode:
			target_fov = FOV_OVERTAKE
		fov = lerpf(fov, target_fov, 1.0 - exp(-FOV_SMOOTHING * delta))
		# Bordür / temas anında çok hafif doğal titreşim (eski davranış, aynen).
		var amplitude: float = 0.0
		if _rumble > 0.0:
			amplitude = KERB_SHAKE * _rumble
		if target.is_in_contact:
			amplitude = maxf(amplitude, CONTACT_SHAKE)
		if amplitude > 0.0:
			shake = Vector3(sin(_shake_time * 61.0) * 0.6, sin(_shake_time * 47.0 + 1.3), 0.0) * amplitude
	_apply_transform(shake)


func _apply_transform(shake: Vector3) -> void:
	if not is_inside_tree():
		return
	var spline: TrackSpline = target.spline
	var margin: float = TrackSpline.CAR_TRACK_MARGIN
	var camera_point: Vector3 = spline.get_world_position(target.visual_distance - BACK_DISTANCE, _lateral, margin)
	camera_point.y += HEIGHT
	var look_point: Vector3 = spline.get_world_position(target.visual_distance + LOOK_AHEAD, _lateral * 0.6, margin)
	look_point.y += LOOK_HEIGHT
	global_position = camera_point + shake
	look_at(look_point, Vector3.UP)
