class_name F1CarVisual
extends Node3D
## F1 AutoRace PC — Prosedürel 3D F1 aracı (harici model yok).
##
## Gerçek F1 oranları: uzunluk ~5.4 m (ön kanat ucu -> arka kanat), genişlik 2.0 m,
## dingil mesafesi 3.6 m, 18 inç (Ø 0.72 m) lastikler. Yerel uzay: -Z ileri, +X sağ, Y yukarı.
## Orijin zemindedir (lastiklerin alt noktası Y = 0); araç pist yüzeyine tam oturur.
##
## Performans: gövde parçaları renk grubuna göre tek ArrayMesh'te birleştirilir ve tüm araçlar
## aynı mesh'leri paylaşır (statik önbellek). Livery yalnızca malzeme renklerini değiştirir.

const WHEEL_RADIUS: float = 0.36
const FRONT_AXLE_Z: float = -1.75
const REAR_AXLE_Z: float = 1.85
const FRONT_TRACK_X: float = 0.80
const REAR_TRACK_X: float = 0.78
const FRONT_TIRE_WIDTH: float = 0.36
const REAR_TIRE_WIDTH: float = 0.42
const MAX_STEER_ANGLE: float = 0.22
const DRS_CLOSED_ANGLE: float = -34.0
const DRS_OPEN_ANGLE: float = -6.0
const DRS_SPEED: float = 7.0

const COLOR_CARBON: Color = Color(0.07, 0.075, 0.085)
const COLOR_TIRE: Color = Color(0.05, 0.05, 0.055)
const COLOR_RIM: Color = Color(0.22, 0.23, 0.25)
const COLOR_RAIN_LIGHT_OFF: Color = Color(0.22, 0.03, 0.03)
const COLOR_RAIN_LIGHT_ON: Color = Color(1.0, 0.08, 0.05)

static var _mesh_cache: Dictionary = {}
static var _carbon_material: StandardMaterial3D = null
static var _tire_material: StandardMaterial3D = null
static var _rim_material: StandardMaterial3D = null

var _primary_material: StandardMaterial3D = StandardMaterial3D.new()
var _secondary_material: StandardMaterial3D = StandardMaterial3D.new()
var _helmet_material: StandardMaterial3D = StandardMaterial3D.new()
var _compound_material: StandardMaterial3D = StandardMaterial3D.new()
var _rain_light_material: StandardMaterial3D = StandardMaterial3D.new()
var _ers_material: StandardMaterial3D = StandardMaterial3D.new()

var _body_root: Node3D = null
var _drs_pivot: Node3D = null
var _front_pivots: Array[Node3D] = []
var _wheel_spinners: Array[Node3D] = []

var _wheel_angle: float = 0.0
var _steer_visual: float = 0.0
var _drs_blend: float = 0.0
var _pitch: float = 0.0
var _time: float = 0.0
var _kerb_vibration: float = 0.0
var _rain_light_state: int = -1
var _ers_state: int = -1


func _init() -> void:
	_ensure_shared_resources()
	_setup_materials()
	_build()


# ==============================================================================
# GENEL API
# ==============================================================================
func set_livery(primary_color: Color, secondary_color: Color, helmet_color: Color) -> void:
	_primary_material.albedo_color = primary_color
	_secondary_material.albedo_color = secondary_color
	_helmet_material.albedo_color = helmet_color


## Jant kenarındaki lastik hamuru şeridi (Aşama 12: Yumuşak kırmızı, Orta sarı, Sert beyaz).
func set_tire_compound_color(color: Color) -> void:
	_compound_material.albedo_color = color


## Bordür titreşimi (0..1). F1Car tarafından ayarlanır.
func set_kerb_vibration(amount: float) -> void:
	_kerb_vibration = clampf(amount, 0.0, 1.0)


func update_visuals(delta: float, speed_mps: float, steer_input: float, is_braking: bool, is_overtake_active: bool, is_card_boosting: bool) -> void:
	_time += delta

	# Tekerlek dönüşü (ileri hareket -> X ekseni etrafında negatif dönüş).
	_wheel_angle = fmod(_wheel_angle + speed_mps / WHEEL_RADIUS * delta, TAU)
	for spinner: Node3D in _wheel_spinners:
		spinner.rotation.x = -_wheel_angle

	# Ön tekerlek direksiyon açısı (sağa = Y etrafında negatif).
	_steer_visual = lerpf(_steer_visual, clampf(steer_input, -1.0, 1.0) * MAX_STEER_ANGLE, clampf(delta * 12.0, 0.0, 1.0))
	for pivot: Node3D in _front_pivots:
		pivot.rotation.y = -_steer_visual

	# DRS kanatçığı: Overtake modu aktifken yukarı açılır.
	_drs_blend = move_toward(_drs_blend, 1.0 if is_overtake_active else 0.0, DRS_SPEED * delta)
	_drs_pivot.rotation_degrees.x = lerpf(DRS_CLOSED_ANGLE, DRS_OPEN_ANGLE, _drs_blend)

	# Frenlemede çok hafif burun dalışı, bordürde hafif titreşim.
	_pitch = lerpf(_pitch, -0.012 if is_braking else 0.0, clampf(delta * 8.0, 0.0, 1.0))
	_body_root.rotation.x = _pitch
	_body_root.position.y = sin(_time * 58.0) * 0.012 * _kerb_vibration

	# Arka LED (yağmur/ERS lambası): frende sabit, ERS/Overtake/kart boost'ta yanıp söner.
	var energy_active: bool = is_overtake_active or is_card_boosting
	var light_state: int = 0
	if energy_active:
		light_state = 2 if fmod(_time, 0.24) < 0.12 else 0
	elif is_braking:
		light_state = 1
	_set_rain_light(light_state)
	_set_ers_glow(1 if energy_active else 0)


# ==============================================================================
# İNŞA
# ==============================================================================
func _setup_materials() -> void:
	_primary_material.albedo_color = Color(0.88, 0.02, 0.0)
	_primary_material.metallic = 0.25
	_primary_material.roughness = 0.38
	_secondary_material.albedo_color = Color(0.95, 0.95, 0.97)
	_secondary_material.metallic = 0.2
	_secondary_material.roughness = 0.4
	_helmet_material.albedo_color = Color(1.0, 0.85, 0.1)
	_helmet_material.roughness = 0.25
	_helmet_material.metallic = 0.3
	_compound_material.albedo_color = Color(1.0, 0.82, 0.1)
	_compound_material.roughness = 0.6
	_rain_light_material.albedo_color = COLOR_RAIN_LIGHT_OFF
	_rain_light_material.emission = Color(1.0, 0.05, 0.03)
	_ers_material.albedo_color = Color(0.1, 0.1, 0.12)
	_ers_material.emission = Color(0.35, 0.65, 1.0)


func _build() -> void:
	_body_root = Node3D.new()
	_body_root.name = "Body"
	add_child(_body_root)

	_add_mesh_instance(_body_root, _get_cached_mesh("body_primary"), _primary_material, true)
	_add_mesh_instance(_body_root, _get_cached_mesh("body_secondary"), _secondary_material, true)
	_add_mesh_instance(_body_root, _get_cached_mesh("body_carbon"), _carbon_material, true)
	_add_mesh_instance(_body_root, _get_cached_mesh("helmet"), _helmet_material, false)

	# DRS kanatçığı (arka kanat üst elemanı) — firar kenarındaki menteşe etrafında döner.
	_drs_pivot = Node3D.new()
	_drs_pivot.name = "DRSFlap"
	_drs_pivot.position = Vector3(0.0, 1.13, 2.52)
	_drs_pivot.rotation_degrees.x = DRS_CLOSED_ANGLE
	_body_root.add_child(_drs_pivot)
	_add_mesh_instance(_drs_pivot, _get_cached_mesh("drs_flap"), _secondary_material, false)

	# Arka LED lamba ve ince ERS/egzoz vurgusu.
	_add_mesh_instance(_body_root, _get_cached_mesh("rain_light"), _rain_light_material, false)
	_add_mesh_instance(_body_root, _get_cached_mesh("ers_glow"), _ers_material, false)

	# Tekerlekler: pivot (direksiyon) -> spinner (dönüş) -> lastik + jant + hamur şeridi.
	var wheel_layout: Array[Dictionary] = [
		{"x": -FRONT_TRACK_X, "z": FRONT_AXLE_Z, "front": true, "side": "L"},
		{"x": FRONT_TRACK_X, "z": FRONT_AXLE_Z, "front": true, "side": "R"},
		{"x": -REAR_TRACK_X, "z": REAR_AXLE_Z, "front": false, "side": "L"},
		{"x": REAR_TRACK_X, "z": REAR_AXLE_Z, "front": false, "side": "R"},
	]
	for wheel: Dictionary in wheel_layout:
		var is_front: bool = bool(wheel["front"])
		var axle: String = "front" if is_front else "rear"
		var side: String = String(wheel["side"])
		var pivot: Node3D = Node3D.new()
		pivot.position = Vector3(float(wheel["x"]), WHEEL_RADIUS, float(wheel["z"]))
		add_child(pivot)
		var spinner: Node3D = Node3D.new()
		pivot.add_child(spinner)
		_add_mesh_instance(spinner, _get_cached_mesh("tire_" + axle), _tire_material, true)
		_add_mesh_instance(spinner, _get_cached_mesh("rim_%s_%s" % [axle, side]), _rim_material, false)
		_add_mesh_instance(spinner, _get_cached_mesh("ring_%s_%s" % [axle, side]), _compound_material, false)
		_wheel_spinners.append(spinner)
		if is_front:
			_front_pivots.append(pivot)


func _add_mesh_instance(parent: Node3D, mesh: Mesh, material: Material, cast_shadow: bool) -> MeshInstance3D:
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance


func _set_rain_light(state: int) -> void:
	if state == _rain_light_state:
		return
	_rain_light_state = state
	match state:
		0:
			_rain_light_material.albedo_color = COLOR_RAIN_LIGHT_OFF
			_rain_light_material.emission_enabled = false
		1:
			_rain_light_material.albedo_color = COLOR_RAIN_LIGHT_ON
			_rain_light_material.emission_enabled = true
			_rain_light_material.emission_energy_multiplier = 2.5
		_:
			_rain_light_material.albedo_color = COLOR_RAIN_LIGHT_ON
			_rain_light_material.emission_enabled = true
			_rain_light_material.emission_energy_multiplier = 4.0


func _set_ers_glow(state: int) -> void:
	if state == _ers_state:
		return
	_ers_state = state
	_ers_material.emission_enabled = state == 1
	_ers_material.emission_energy_multiplier = 1.4


# ==============================================================================
# PAYLAŞILAN MESH'LER (statik önbellek)
# ==============================================================================
static func _ensure_shared_resources() -> void:
	if _carbon_material != null:
		return
	_carbon_material = StandardMaterial3D.new()
	_carbon_material.albedo_color = COLOR_CARBON
	_carbon_material.roughness = 0.55
	_carbon_material.metallic = 0.3
	_tire_material = StandardMaterial3D.new()
	_tire_material.albedo_color = COLOR_TIRE
	_tire_material.roughness = 0.9
	_rim_material = StandardMaterial3D.new()
	_rim_material.albedo_color = COLOR_RIM
	_rim_material.roughness = 0.35
	_rim_material.metallic = 0.7


static func _get_cached_mesh(key: String) -> Mesh:
	if not _mesh_cache.has(key):
		_mesh_cache[key] = _create_mesh(key)
	return _mesh_cache[key]


static func _create_mesh(key: String) -> Mesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	match key:
		"body_primary":
			# Monokok (şasi) ve kokpit çevresi
			_box(st, Vector3(0.62, 0.38, 2.1), Vector3(0.0, 0.36, -0.55))
			# Burun konisi (dar uç ileri)
			_cylinder(st, 0.07, 0.22, 1.05, 10, Vector3(0.0, 0.29, -2.08), Vector3(-90.0, 0.0, 0.0))
			# Yan sidepod'lar
			_box(st, Vector3(0.42, 0.34, 1.45), Vector3(-0.55, 0.30, 0.15))
			_box(st, Vector3(0.42, 0.34, 1.45), Vector3(0.55, 0.30, 0.15))
			# Motor kapağı ve daralan arka bölüm
			_box(st, Vector3(0.46, 0.36, 1.4), Vector3(0.0, 0.56, 0.75))
			_box(st, Vector3(0.30, 0.26, 0.6), Vector3(0.0, 0.45, 1.65))
			# Hava girişi (airbox)
			_box(st, Vector3(0.30, 0.26, 0.36), Vector3(0.0, 0.86, 0.08))
			# Ön kanat flap'i
			_box(st, Vector3(1.6, 0.035, 0.18), Vector3(0.0, 0.17, -2.33), Vector3(14.0, 0.0, 0.0))
			# Aynalar
			_box(st, Vector3(0.14, 0.06, 0.05), Vector3(-0.42, 0.66, -0.78))
			_box(st, Vector3(0.14, 0.06, 0.05), Vector3(0.42, 0.66, -0.78))
		"body_secondary":
			# Ön kanat ana plakası (geniş)
			_box(st, Vector3(1.85, 0.04, 0.42), Vector3(0.0, 0.10, -2.5))
			# Arka kanat ana plakası
			_box(st, Vector3(0.98, 0.045, 0.30), Vector3(0.0, 0.93, 2.30), Vector3(-8.0, 0.0, 0.0))
			# Köpekbalığı yüzgeci ve T-kamera
			_box(st, Vector3(0.03, 0.28, 0.9), Vector3(0.0, 0.86, 1.05))
			_box(st, Vector3(0.18, 0.04, 0.06), Vector3(0.0, 1.01, 0.02))
			# Burun ucu ve sidepod şeritleri
			_box(st, Vector3(0.15, 0.05, 0.12), Vector3(0.0, 0.27, -2.58))
			_box(st, Vector3(0.43, 0.05, 1.2), Vector3(-0.55, 0.48, 0.2))
			_box(st, Vector3(0.43, 0.05, 1.2), Vector3(0.55, 0.48, 0.2))
		"body_carbon":
			# Zemin (floor) ve difüzör
			_box(st, Vector3(1.45, 0.05, 3.4), Vector3(0.0, 0.07, 0.15))
			_box(st, Vector3(1.0, 0.18, 0.35), Vector3(0.0, 0.17, 2.25), Vector3(-15.0, 0.0, 0.0))
			# Ön kanat uç plakaları
			_box(st, Vector3(0.03, 0.22, 0.5), Vector3(-0.93, 0.15, -2.48))
			_box(st, Vector3(0.03, 0.22, 0.5), Vector3(0.93, 0.15, -2.48))
			# Arka kanat uç plakaları, kuğu boynu ve beam wing
			_box(st, Vector3(0.03, 0.62, 0.62), Vector3(-0.5, 0.80, 2.32))
			_box(st, Vector3(0.03, 0.62, 0.62), Vector3(0.5, 0.80, 2.32))
			_box(st, Vector3(0.04, 0.42, 0.08), Vector3(0.0, 0.63, 2.18))
			_box(st, Vector3(0.9, 0.03, 0.18), Vector3(0.0, 0.5, 2.42))
			# Arka çarpışma yapısı
			_box(st, Vector3(0.22, 0.18, 0.5), Vector3(0.0, 0.40, 2.15))
			# Kokpit açıklığı ve sidepod girişleri
			_box(st, Vector3(0.46, 0.03, 0.75), Vector3(0.0, 0.555, -0.45))
			_box(st, Vector3(0.36, 0.24, 0.04), Vector3(-0.55, 0.33, -0.58))
			_box(st, Vector3(0.36, 0.24, 0.04), Vector3(0.55, 0.33, -0.58))
			_box(st, Vector3(0.22, 0.16, 0.04), Vector3(0.0, 0.88, -0.11))
			# Halo (orta direk + yan kollar + arka bağlantı)
			_box(st, Vector3(0.05, 0.26, 0.05), Vector3(0.0, 0.68, -0.86), Vector3(-22.0, 0.0, 0.0))
			_box(st, Vector3(0.04, 0.04, 0.66), Vector3(-0.22, 0.80, -0.45), Vector3(0.0, -8.0, 0.0))
			_box(st, Vector3(0.04, 0.04, 0.66), Vector3(0.22, 0.80, -0.45), Vector3(0.0, 8.0, 0.0))
			_box(st, Vector3(0.48, 0.04, 0.04), Vector3(0.0, 0.79, -0.13))
			_box(st, Vector3(0.10, 0.04, 0.10), Vector3(0.0, 0.81, -0.78))
			# Süspansiyon kolları
			for side: float in [-1.0, 1.0]:
				_box(st, Vector3(0.62, 0.025, 0.04), Vector3(side * 0.47, 0.40, FRONT_AXLE_Z + 0.05))
				_box(st, Vector3(0.62, 0.025, 0.04), Vector3(side * 0.47, 0.30, FRONT_AXLE_Z - 0.08))
				_box(st, Vector3(0.52, 0.025, 0.04), Vector3(side * 0.50, 0.42, REAR_AXLE_Z - 0.05))
				_box(st, Vector3(0.52, 0.025, 0.04), Vector3(side * 0.50, 0.30, REAR_AXLE_Z + 0.08))
			# Kask vizörü ve ince egzoz
			_box(st, Vector3(0.20, 0.05, 0.03), Vector3(0.0, 0.715, -0.435))
			_cylinder(st, 0.05, 0.05, 0.16, 8, Vector3(0.0, 0.50, 1.97), Vector3(90.0, 0.0, 0.0))
		"helmet":
			_sphere(st, 0.135, Vector3(0.0, 0.70, -0.32))
		"drs_flap":
			# Menteşe firar kenarında; kanatçık ileri doğru uzanır.
			_box(st, Vector3(0.98, 0.035, 0.26), Vector3(0.0, 0.0, -0.13))
		"rain_light":
			_box(st, Vector3(0.12, 0.07, 0.03), Vector3(0.0, 0.40, 2.415))
		"ers_glow":
			_cylinder(st, 0.032, 0.032, 0.02, 8, Vector3(0.0, 0.50, 2.06), Vector3(90.0, 0.0, 0.0))
		"tire_front":
			_cylinder(st, WHEEL_RADIUS, WHEEL_RADIUS, FRONT_TIRE_WIDTH, 18, Vector3.ZERO, Vector3(0.0, 0.0, 90.0))
		"tire_rear":
			_cylinder(st, WHEEL_RADIUS, WHEEL_RADIUS, REAR_TIRE_WIDTH, 18, Vector3.ZERO, Vector3(0.0, 0.0, 90.0))
		_:
			_create_wheel_detail(st, key)
	return st.commit()


## "rim_front_L", "ring_rear_R" gibi anahtarlar: jant diski + göbek + dönüşü gösteren kol,
## veya jant kenarındaki lastik hamuru renk halkası. Dış yüze yerleşir.
static func _create_wheel_detail(st: SurfaceTool, key: String) -> void:
	var parts: PackedStringArray = key.split("_")
	if parts.size() < 3:
		_box(st, Vector3(0.01, 0.01, 0.01), Vector3.ZERO)
		return
	var width: float = FRONT_TIRE_WIDTH if parts[1] == "front" else REAR_TIRE_WIDTH
	var outward: float = -1.0 if parts[2] == "L" else 1.0
	var face: float = width * 0.5
	var axis_rot: Vector3 = Vector3(0.0, 0.0, 90.0)
	if parts[0] == "ring":
		_cylinder(st, 0.30, 0.30, 0.012, 20, Vector3(outward * (face + 0.003), 0.0, 0.0), axis_rot)
	else:
		_cylinder(st, 0.235, 0.235, 0.014, 16, Vector3(outward * (face + 0.012), 0.0, 0.0), axis_rot)
		_cylinder(st, 0.06, 0.06, 0.05, 8, Vector3(outward * (face + 0.025), 0.0, 0.0), axis_rot)
		_box(st, Vector3(0.012, 0.42, 0.05), Vector3(outward * (face + 0.021), 0.0, 0.0))


static func _box(st: SurfaceTool, size: Vector3, at: Vector3, rotation_deg: Vector3 = Vector3.ZERO) -> void:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	st.append_from(mesh, 0, _make_transform(at, rotation_deg))


static func _cylinder(st: SurfaceTool, top_radius: float, bottom_radius: float, height: float, segments: int, at: Vector3, rotation_deg: Vector3) -> void:
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = top_radius
	mesh.bottom_radius = bottom_radius
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 1
	st.append_from(mesh, 0, _make_transform(at, rotation_deg))


static func _sphere(st: SurfaceTool, radius: float, at: Vector3) -> void:
	var mesh: SphereMesh = SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	st.append_from(mesh, 0, _make_transform(at, Vector3.ZERO))


static func _make_transform(at: Vector3, rotation_deg: Vector3) -> Transform3D:
	var euler: Vector3 = Vector3(deg_to_rad(rotation_deg.x), deg_to_rad(rotation_deg.y), deg_to_rad(rotation_deg.z))
	return Transform3D(Basis.from_euler(euler), at)
