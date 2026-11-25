class_name SafetyCar3D
extends Node3D
## F1 AutoRace PC — Güvenlik Aracı (prosedürel mesh, yanıp sönen turuncu ışık çubuğu) (Aşama 13).
## Pist üzerinde sabit hızla ilerler (virajlarda pistin hız sınırına uyar); bitince pite girer.

const LENGTH: float = 4.8
const WIDTH: float = 1.95
const PIT_IN_SPEED: float = 22.22

var spline: TrackSpline
var distance: float = 0.0
var total_distance: float = 0.0
var target_speed: float = 44.0
var current_speed: float = 0.0
var is_active: bool = false
var is_pitting: bool = false
## Pit girişine ulaştı ve yarıştan çekildi.
var has_entered_pit: bool = false

var _blink_time: float = 0.0
var _light_left: MeshInstance3D
var _light_right: MeshInstance3D
var _mat_on: StandardMaterial3D
var _mat_off: StandardMaterial3D


func _ready() -> void:
	_build_mesh()
	visible = false


func _build_mesh() -> void:
	var body_mat: StandardMaterial3D = StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.85, 0.87, 0.9)
	body_mat.metallic = 0.6
	body_mat.roughness = 0.3
	var dark_mat: StandardMaterial3D = StandardMaterial3D.new()
	dark_mat.albedo_color = Color(0.05, 0.05, 0.06)
	var stripe_mat: StandardMaterial3D = StandardMaterial3D.new()
	stripe_mat.albedo_color = Color(0.9, 0.1, 0.05)
	stripe_mat.emission_enabled = true
	stripe_mat.emission = Color(0.4, 0.03, 0.0)

	_add_box(Vector3(WIDTH, 0.55, LENGTH), Vector3(0.0, 0.45, 0.0), body_mat)            # gövde
	_add_box(Vector3(WIDTH * 0.82, 0.45, LENGTH * 0.45), Vector3(0.0, 0.92, 0.2), dark_mat) # kabin / camlar
	_add_box(Vector3(WIDTH + 0.02, 0.12, LENGTH * 0.9), Vector3(0.0, 0.5, 0.0), stripe_mat) # yan şerit
	for x: float in [-0.85, 0.85]:
		for z: float in [-1.45, 1.5]:
			var wheel: MeshInstance3D = MeshInstance3D.new()
			var cyl: CylinderMesh = CylinderMesh.new()
			cyl.top_radius = 0.34
			cyl.bottom_radius = 0.34
			cyl.height = 0.28
			wheel.mesh = cyl
			wheel.material_override = dark_mat
			wheel.rotation_degrees = Vector3(0.0, 0.0, 90.0)
			wheel.position = Vector3(x, 0.34, z)
			add_child(wheel)

	_mat_on = StandardMaterial3D.new()
	_mat_on.albedo_color = Color(1.0, 0.6, 0.05)
	_mat_on.emission_enabled = true
	_mat_on.emission = Color(1.0, 0.55, 0.0)
	_mat_on.emission_energy_multiplier = 3.0
	_mat_off = StandardMaterial3D.new()
	_mat_off.albedo_color = Color(0.35, 0.2, 0.05)
	_add_box(Vector3(1.3, 0.08, 0.3), Vector3(0.0, 1.18, 0.2), dark_mat)
	_light_left = _add_box(Vector3(0.5, 0.14, 0.26), Vector3(-0.35, 1.27, 0.2), _mat_on)
	_light_right = _add_box(Vector3(0.5, 0.14, 0.26), Vector3(0.35, 1.27, 0.2), _mat_off)


func _add_box(box_size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh_instance: MeshInstance3D = MeshInstance3D.new()
	var box: BoxMesh = BoxMesh.new()
	box.size = box_size
	mesh_instance.mesh = box
	mesh_instance.material_override = mat
	mesh_instance.position = pos
	add_child(mesh_instance)
	return mesh_instance


## Liderin önünde (≈ 140 m) piste çıkar.
func activate_ahead_of(track_spline: TrackSpline, leader_distance: float, speed_mps: float) -> void:
	spline = track_spline
	distance = spline.wrap_distance(leader_distance + 140.0)
	total_distance = 0.0
	target_speed = speed_mps
	current_speed = speed_mps
	is_active = true
	is_pitting = false
	has_entered_pit = false
	visible = true
	_update_transform()


## Bu tur sonunda pite gir: pit girişine vardığında yarıştan çekilir.
func begin_pit_in() -> void:
	is_pitting = true


func update_movement(delta: float) -> void:
	if not is_active or spline == null:
		return
	_blink_time += delta
	var on: bool = fmod(_blink_time, 0.5) < 0.25
	_light_left.material_override = _mat_on if on else _mat_off
	_light_right.material_override = _mat_off if on else _mat_on
	# Virajda pistin hız profiline uy (güvenlik aracı da yavaşlar).
	var corner_cap: float = TrackSpline.REFERENCE_TOP_SPEED * spline.get_speed_limit_factor_at(distance)
	var desired: float = minf(target_speed, maxf(corner_cap, 20.0))
	current_speed = move_toward(current_speed, desired, 14.0 * delta)
	var previous: float = distance
	var move: float = current_speed * delta
	distance = spline.wrap_distance(distance + move)
	total_distance += move
	if is_pitting:
		var step: float = spline.wrap_distance(distance - previous)
		var to_entry: float = spline.wrap_distance(spline.get_pit_entry_distance() - previous)
		if to_entry > 0.0 and to_entry <= step:
			has_entered_pit = true
			deactivate()
			return
	_update_transform()


func get_distance() -> float:
	return distance


func get_speed() -> float:
	return current_speed


func deactivate() -> void:
	is_active = false
	is_pitting = false
	visible = false


func _update_transform() -> void:
	var forward: Vector3 = spline.get_forward_at(distance)
	var pos: Vector3 = spline.get_world_position(distance, 0.0, TrackSpline.CAR_TRACK_MARGIN)
	global_transform = Transform3D(Basis.looking_at(forward, Vector3.UP), pos)
