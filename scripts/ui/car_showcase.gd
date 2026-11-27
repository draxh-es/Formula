class_name CarShowcase
extends SubViewportContainer
## F1 AutoRace PC — Menüler için 3D araç vitrini (kendi 3B dünyası, saydam arka plan).
##
## Oyuncunun Tasarım Stüdyosu tasarımı + renkleri ve takılı parça görselleriyle (Sv.5+/Epik+ detaylar) çizilir.
## Döner platformda yavaşça döner; fareyle sürükleyerek döndürülebilir. highlight_part() ile bir parça grubu
## (ör. Ön Kanat) parlar ve kamera o bölgeye döner (Garaj).
## Ana menü ve Garaj kullanır; Tasarım Stüdyosu kendi önizlemesini korur.

const CAMERA_POSITION: Vector3 = Vector3(5.7, 2.45, 6.8)
const LOOK_TARGET: Vector3 = Vector3(0.0, 0.42, 0.0)
const HIGHLIGHT_COLOR: Color = Color(1.0, 0.9, 0.45)

## Parça türü → aracı hangi yönden göstermeli (turntable açısı, rad) ve hangi görsel kökler parlar.
const PART_VIEW: Dictionary = {
	0: {"angle": 0.9, "roots": ["wheels_root"]},                 # Teker
	1: {"angle": 2.6, "roots": ["front_wing_root"]},             # Ön Kanat
	2: {"angle": -0.55, "roots": ["rear_wing_root"]},            # Arka Kanat
	3: {"angle": 0.15, "roots": ["chassis_root"]},               # Motor (motor kapağı / airbox)
	4: {"angle": 1.57, "roots": ["chassis_root", "floor_root"]}, # Gövde
	5: {"angle": 1.2, "roots": ["floor_root"]},                  # ERS
}

var auto_spin: bool = true
## Kadraj kaydırması (m): negatif → araç ekranın sağında görünür. Ana ekran -1.6, garaj 0.
var h_offset: float = 0.0
## Kamera uzaklık çarpanı (1.0 = varsayılan; garajın geniş-alçak çerçevesinde daha yakın).
var zoom: float = 1.0
var spin_speed: float = 0.32

var _viewport: SubViewport
var _turntable: Node3D
var _car: F1CarVisual
var _ring_mat: StandardMaterial3D
var _spin: float = 0.6
var _target_spin: float = -1000.0
var _dragging: bool = false
var _drag_resume: float = 0.0
var _highlight_mat: StandardMaterial3D
var _highlighted: Array[GeometryInstance3D] = []
var _time: float = 0.0


func _init() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(320, 220)


func _ready() -> void:
	_build()
	refresh_from_game_state()
	if not EventBus.garage_updated.is_connected(refresh_from_game_state):
		EventBus.garage_updated.connect(refresh_from_game_state)


func _exit_tree() -> void:
	if EventBus.garage_updated.is_connected(refresh_from_game_state):
		EventBus.garage_updated.disconnect(refresh_from_game_state)


func _build() -> void:
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_viewport)

	var env: WorldEnvironment = WorldEnvironment.new()
	var environment: Environment = Environment.new()
	environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.55, 0.58, 0.66)
	environment.ambient_light_energy = 0.55
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.glow_enabled = true
	environment.glow_intensity = 0.6
	environment.glow_bloom = 0.05
	env.environment = environment
	_viewport.add_child(env)

	var key_light: DirectionalLight3D = DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-50.0, 32.0, 0.0)
	key_light.light_energy = 1.3
	key_light.shadow_enabled = true
	_viewport.add_child(key_light)
	var rim_light: DirectionalLight3D = DirectionalLight3D.new()
	rim_light.rotation_degrees = Vector3(-18.0, 205.0, 0.0)
	rim_light.light_energy = 0.7
	rim_light.light_color = Color(0.75, 0.85, 1.0)
	_viewport.add_child(rim_light)
	var red_fill: OmniLight3D = OmniLight3D.new()
	red_fill.position = Vector3(-3.5, 0.6, -2.5)
	red_fill.light_color = Color(1.0, 0.25, 0.2)
	red_fill.light_energy = 1.4
	red_fill.omni_range = 7.0
	_viewport.add_child(red_fill)

	# Döner platform: koyu disk + ışıklı kırmızı halka.
	var floor_mesh: MeshInstance3D = MeshInstance3D.new()
	var disc: CylinderMesh = CylinderMesh.new()
	disc.top_radius = 3.5
	disc.bottom_radius = 3.5
	disc.height = 0.04
	disc.radial_segments = 64
	floor_mesh.mesh = disc
	var floor_mat: StandardMaterial3D = StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.07, 0.075, 0.09)
	floor_mat.metallic = 0.0
	floor_mat.roughness = 0.9
	floor_mesh.material_override = floor_mat
	floor_mesh.position = Vector3(0.0, -0.02, 0.0)
	_viewport.add_child(floor_mesh)
	var ring: MeshInstance3D = MeshInstance3D.new()
	var torus: TorusMesh = TorusMesh.new()
	torus.inner_radius = 3.44
	torus.outer_radius = 3.54
	torus.rings = 96
	ring.mesh = torus
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.albedo_color = UiKit.COLOR_ACCENT
	_ring_mat.emission_enabled = true
	_ring_mat.emission = UiKit.COLOR_ACCENT
	_ring_mat.emission_energy_multiplier = 2.2
	ring.material_override = _ring_mat
	_viewport.add_child(ring)

	_turntable = Node3D.new()
	_viewport.add_child(_turntable)
	_car = F1CarVisual.new()
	_turntable.add_child(_car)

	var camera: Camera3D = Camera3D.new()
	camera.fov = 30.0
	## Kamera yatay kaydırma: araç kadrajın sağına oturur (solda bilgi yazıları).
	camera.h_offset = h_offset
	_viewport.add_child(camera)
	camera.look_at_from_position(LOOK_TARGET + (CAMERA_POSITION - LOOK_TARGET) * zoom, LOOK_TARGET, Vector3.UP)
	camera.current = true

	_highlight_mat = StandardMaterial3D.new()
	_highlight_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_highlight_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_highlight_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_highlight_mat.albedo_color = Color(HIGHLIGHT_COLOR.r, HIGHLIGHT_COLOR.g, HIGHLIGHT_COLOR.b, 0.0)
	_highlight_mat.no_depth_test = false


## Oyuncu tasarımı + renkleri + parça görselleri.
func refresh_from_game_state() -> void:
	if _car == null:
		return
	var design: Dictionary = CarDesignDatabase.sanitize_car_design(GameState.car_design)
	_car.set_design(design.get("design", {}))
	_car.set_design_colors(CarDesignDatabase.get_color(design, "primary"), CarDesignDatabase.get_color(design, "secondary"),
		CarDesignDatabase.get_color(design, "accent"), CarDesignDatabase.get_color(design, "helmet"))
	_car.apply_part_visual_tiers(GameState.equipped_parts)


func _process(delta: float) -> void:
	if _turntable == null or not is_visible_in_tree():
		return
	_time += delta
	if _drag_resume > 0.0:
		_drag_resume -= delta
	if _target_spin > -999.0:
		# Parça vurgusu: araç o parçanın görüneceği açıya yumuşakça döner.
		_spin = lerp_angle(_spin, _target_spin, 1.0 - exp(-4.0 * delta))
	elif auto_spin and not _dragging and _drag_resume <= 0.0:
		_spin += delta * spin_speed
	_turntable.rotation.y = _spin
	if _ring_mat != null:
		_ring_mat.emission_energy_multiplier = 2.0 + sin(_time * 2.2) * 0.5
	if not _highlighted.is_empty():
		_highlight_mat.albedo_color.a = 0.6 + sin(_time * 5.0) * 0.25


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_dragging = (event as InputEventMouseButton).pressed
		if _dragging:
			_target_spin = -1000.0
		else:
			_drag_resume = 2.5
	elif event is InputEventMouseMotion and _dragging:
		_spin += (event as InputEventMouseMotion).relative.x * 0.012


## Parça vurgusu (Garaj): part_type < 0 → vurgu kalkar, araç yeniden döner.
func highlight_part(part_type: int) -> void:
	for instance: GeometryInstance3D in _highlighted:
		if is_instance_valid(instance):
			instance.material_overlay = null
	_highlighted.clear()
	if part_type < 0 or not PART_VIEW.has(part_type) or _car == null:
		_target_spin = -1000.0
		return
	var view: Dictionary = PART_VIEW[part_type]
	_target_spin = float(view["angle"])
	for root_name: String in view["roots"]:
		var root: Variant = _car.get(root_name)
		if root is Node3D:
			_collect_meshes(root as Node3D)


func _collect_meshes(node: Node3D) -> void:
	for child: Node in node.get_children():
		if child is GeometryInstance3D:
			(child as GeometryInstance3D).material_overlay = _highlight_mat
			_highlighted.append(child as GeometryInstance3D)
		if child is Node3D:
			_collect_meshes(child as Node3D)


func get_car_visual() -> F1CarVisual:
	return _car
