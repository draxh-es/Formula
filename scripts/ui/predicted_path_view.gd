class_name PredictedPathView
extends Node3D
## F1 AutoRace PC — Otomatik pilotun tahmin ettiği yol (yarışta F4): pistte noktalı çizgi.
## Veri F1Car.predicted_* (CarPhysics.compute_target_speed her tick yazar). Renk:
##   yeşil  = serbest (viraj limiti yok)       sarı = viraj limitli (otomatik pilot burada hızı limite göre ayarlar)
##   gri    = tahmin oyuncunun direksiyonunu izliyor (yarış çizgisinden uzaklaşan direksiyon / eski tahmin)

const DOT_RADIUS: float = 0.34
const DOT_HEIGHT: float = 0.18
const MAX_DOTS: int = 64
const C_FREE: Color = Color(0.2, 1.0, 0.4)
const C_LIMIT: Color = Color(1.0, 0.82, 0.1)
const C_STEER: Color = Color(0.75, 0.78, 0.82)

var _car: F1Car = null
var _multi: MultiMeshInstance3D


func setup(car: F1Car) -> void:
	_car = car
	var mesh: SphereMesh = SphereMesh.new()
	mesh.radius = DOT_RADIUS
	mesh.height = DOT_RADIUS * 2.0
	mesh.radial_segments = 8
	mesh.rings = 4
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mesh.material = mat
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = MAX_DOTS
	mm.visible_instance_count = 0
	_multi = MultiMeshInstance3D.new()
	_multi.multimesh = mm
	_multi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_multi)


func _process(_delta: float) -> void:
	if not visible or _car == null or not is_instance_valid(_car) or _car.spline == null:
		return
	var lats: PackedFloat32Array = _car.predicted_lats
	var limited: PackedByteArray = _car.predicted_limited
	var mm: MultiMesh = _multi.multimesh
	var count: int = mini(lats.size(), MAX_DOTS)
	# Her ikinci noktayı çiz (6 m adım → 12 m aralıklı noktalar), ilk 2 noktayı atla (aracın altında).
	var shown: int = 0
	var i: int = 2
	while i < count:
		var d: float = _car.predicted_d0 + float(i) * _car.predicted_step
		var pos: Vector3 = _car.spline.get_world_position_free(d, lats[i], TrackSpline.CAR_TRACK_MARGIN) + Vector3(0.0, DOT_HEIGHT, 0.0)
		mm.set_instance_transform(shown, Transform3D(Basis.IDENTITY, pos))
		var color: Color = C_STEER
		if _car.predicted_follow_line or _car.get_steering_plan() != null:
			color = C_LIMIT if i < limited.size() and limited[i] == 1 else C_FREE
		mm.set_instance_color(shown, color)
		shown += 1
		i += 2
	mm.visible_instance_count = shown
