class_name TrackBuilder3D
extends Node3D
## F1 AutoRace PC — Prosedürel 3D pist üreticisi.
##
## Harici model/texture kullanmaz. Tüm düz yüzeyler (asfalt, çizgiler, dama, bordür, pit yolu,
## grid işaretleri) tek bir vertex-renkli ArrayMesh'te birleştirilir (tek draw call).
## Tekrarlanan objeler (bariyer, ağaç, bina, tribün, garaj, projektör) MultiMeshInstance3D kullanır.
##
## Sarım sırası: Godot ön yüzleri saat yönünde kabul eder. Düz şeritler (L0, L1, R0) + (R0, L1, R1)
## sırasıyla eklenir; yukarıdan bakıldığında saat yönündedir ve normal +Y (yukarı) olur.

signal track_built(track_data: Dictionary, spline: TrackSpline)

# ==============================================================================
# GÖRSEL SABİTLER
# ==============================================================================
const COLOR_ASPHALT: Color = Color(0.16, 0.165, 0.18)
const COLOR_ASPHALT_ALT: Color = Color(0.175, 0.18, 0.195)
const COLOR_PIT_LANE: Color = Color(0.22, 0.225, 0.24)
const COLOR_LINE_WHITE: Color = Color(0.95, 0.95, 0.95)
const COLOR_KERB_RED: Color = Color(0.85, 0.08, 0.06)
const COLOR_KERB_WHITE: Color = Color(0.96, 0.96, 0.96)
const COLOR_CHECK_DARK: Color = Color(0.05, 0.05, 0.06)
const COLOR_CARD_GATE_BLUE: Color = Color(0.20, 0.60, 1.00)
const COLOR_CARD_GATE_GOLD: Color = Color(1.00, 0.74, 0.15)

const GROUND_COLORS: Dictionary = {
	"grass": Color(0.20, 0.40, 0.17),
	"sand": Color(0.72, 0.60, 0.40),
	"urban": Color(0.27, 0.28, 0.30),
}

## Katman yükseklikleri (z-fighting önleme).
const Y_GROUND: float = -0.06
const Y_ASPHALT: float = 0.0
const Y_PIT: float = 0.006
const Y_KERB: float = 0.012
const Y_LINES: float = 0.018
const Y_CHECKER: float = 0.022

const EDGE_LINE_WIDTH: float = 0.4
const EDGE_LINE_INSET: float = 0.25
var _kerb_width: float = 1.6   # turn-physics: pist verisinden (TrackSpline.get_kerb_width_meters)
const KERB_STRIPE_LENGTH: float = 3.5
## F1 start gridi: 2x2 kademeli cepler. Ardışık sıralar arası 8 m, sol cep -0.42 / sağ cep +0.42.
const GRID_SLOT_COUNT: int = 22
const GRID_SLOT_SPACING: float = 8.0
const GRID_FIRST_SLOT_DISTANCE: float = -10.0
const GRID_LATERAL_NORM: float = 0.42
const STREET_RUNOFF: float = TrackSpline.STREET_RUNOFF
const CIRCUIT_RUNOFF: float = TrackSpline.CIRCUIT_RUNOFF
const STREET_WIDTH_LIMIT: float = TrackSpline.STREET_WIDTH_LIMIT

# ==============================================================================
# DURUM
# ==============================================================================
var _spline: TrackSpline = null
var _track_data: Dictionary = {}
var _content_root: Node3D = null
var _card_gates_root: Node3D = null
var _card_gates_visible: bool = true
var _start_light_materials: Array[StandardMaterial3D] = []
var _last_build_msec: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


# ==============================================================================
# GENEL API
# ==============================================================================
func build_track(track_data: Dictionary) -> TrackSpline:
	var start_usec: int = Time.get_ticks_usec()
	clear_track()

	var spline: TrackSpline = TrackSpline.new()
	if not spline.build(track_data):
		push_error("TrackBuilder3D: pist oluşturulamadı: %s" % String(track_data.get("id", "?")))
		return null

	_spline = spline
	_kerb_width = spline.get_kerb_width_meters()
	_track_data = track_data.duplicate(true)
	_rng.seed = hash(String(track_data.get("id", "track")))

	_content_root = Node3D.new()
	_content_root.name = "TrackContent"
	add_child(_content_root)

	var theme: String = String(track_data.get("theme", "day"))
	var ground: String = String(track_data.get("ground", "grass"))

	_build_environment(theme)
	_build_ground(ground)
	_build_surface_mesh()
	_build_barriers(theme)
	_build_pit_structures()
	_build_grandstands()
	_build_scenery(ground, theme)
	_build_gantry()
	_build_card_gates()
	set_card_gates_visible(_card_gates_visible)

	_last_build_msec = float(Time.get_ticks_usec() - start_usec) / 1000.0
	track_built.emit(_track_data, _spline)
	return _spline


func clear_track() -> void:
	if _content_root != null and is_instance_valid(_content_root):
		remove_child(_content_root)
		_content_root.queue_free()
	_content_root = null
	_card_gates_root = null
	_start_light_materials.clear()
	_spline = null
	_track_data = {}


func get_spline() -> TrackSpline:
	return _spline


func get_track_data() -> Dictionary:
	return _track_data


func get_last_build_msec() -> float:
	return _last_build_msec


func set_card_gates_visible(visible_state: bool) -> void:
	_card_gates_visible = visible_state
	if _card_gates_root != null and is_instance_valid(_card_gates_root):
		_card_gates_root.visible = visible_state


func are_card_gates_visible() -> bool:
	return _card_gates_visible


## Start ışıkları (Aşama 5 kalkış sekansı için): ilk `lit_count` kırmızı ışık yanar (0..5).
func set_start_lights(lit_count: int) -> void:
	for i: int in range(_start_light_materials.size()):
		var material: StandardMaterial3D = _start_light_materials[i]
		var lit: bool = i < lit_count
		material.albedo_color = Color(1.0, 0.08, 0.05) if lit else Color(0.18, 0.02, 0.02)
		material.emission_enabled = lit
		material.emission = Color(1.0, 0.05, 0.02)
		material.emission_energy_multiplier = 4.0


# ==============================================================================
# ORTAM: GÖKYÜZÜ + IŞIK
# ==============================================================================
func _build_environment(theme: String) -> void:
	var preset: Dictionary = _get_theme_preset(theme)

	var sky_material: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
	sky_material.sky_top_color = preset["sky_top"]
	sky_material.sky_horizon_color = preset["sky_horizon"]
	sky_material.ground_horizon_color = preset["sky_horizon"]
	sky_material.ground_bottom_color = preset["ground_bottom"]
	sky_material.sky_energy_multiplier = float(preset["sky_energy"])

	var sky: Sky = Sky.new()
	sky.sky_material = sky_material

	var environment: Environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = float(preset["ambient_energy"])
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.fog_enabled = true
	environment.fog_light_color = preset["fog_color"]
	environment.fog_density = float(preset["fog_density"])
	environment.fog_sky_affect = 0.35
	environment.glow_enabled = bool(preset["glow"])
	environment.glow_intensity = 0.9
	environment.glow_bloom = 0.08

	var world_environment: WorldEnvironment = WorldEnvironment.new()
	world_environment.name = "WorldEnvironment"
	world_environment.environment = environment
	_content_root.add_child(world_environment)

	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(float(preset["sun_pitch"]), float(preset["sun_yaw"]), 0.0)
	sun.light_color = preset["sun_color"]
	sun.light_energy = float(preset["sun_energy"])
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 140.0
	if theme == "night":
		# Gece: ışık sahne aydınlatması (projektör) gibi davranır, gökyüzünde güneş diski çizilmez.
		sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	_content_root.add_child(sun)


func _get_theme_preset(theme: String) -> Dictionary:
	match theme:
		"sunset":
			return {
				"sky_top": Color(0.16, 0.18, 0.42), "sky_horizon": Color(0.98, 0.55, 0.30),
				"ground_bottom": Color(0.12, 0.08, 0.08), "sky_energy": 1.0,
				"ambient_energy": 0.55, "fog_color": Color(0.85, 0.52, 0.35), "fog_density": 0.0007,
				"sun_pitch": -14.0, "sun_yaw": -60.0, "sun_color": Color(1.0, 0.68, 0.42),
				"sun_energy": 1.1, "glow": true,
			}
		"night":
			return {
				"sky_top": Color(0.01, 0.012, 0.04), "sky_horizon": Color(0.07, 0.08, 0.16),
				"ground_bottom": Color(0.01, 0.01, 0.02), "sky_energy": 1.0,
				"ambient_energy": 0.75, "fog_color": Color(0.08, 0.09, 0.16), "fog_density": 0.0009,
				"sun_pitch": -72.0, "sun_yaw": 30.0, "sun_color": Color(0.88, 0.92, 1.0),
				"sun_energy": 0.85, "glow": true,
			}
		"desert":
			return {
				"sky_top": Color(0.30, 0.52, 0.85), "sky_horizon": Color(0.95, 0.85, 0.65),
				"ground_bottom": Color(0.45, 0.36, 0.24), "sky_energy": 1.0,
				"ambient_energy": 0.7, "fog_color": Color(0.92, 0.82, 0.62), "fog_density": 0.0006,
				"sun_pitch": -55.0, "sun_yaw": -35.0, "sun_color": Color(1.0, 0.94, 0.82),
				"sun_energy": 1.4, "glow": false,
			}
		"city":
			return {
				"sky_top": Color(0.38, 0.52, 0.74), "sky_horizon": Color(0.80, 0.82, 0.86),
				"ground_bottom": Color(0.2, 0.2, 0.22), "sky_energy": 1.0,
				"ambient_energy": 0.7, "fog_color": Color(0.78, 0.80, 0.84), "fog_density": 0.0008,
				"sun_pitch": -48.0, "sun_yaw": -25.0, "sun_color": Color(1.0, 0.97, 0.92),
				"sun_energy": 1.1, "glow": false,
			}
		_:
			return {
				"sky_top": Color(0.20, 0.44, 0.86), "sky_horizon": Color(0.66, 0.79, 0.93),
				"ground_bottom": Color(0.18, 0.2, 0.16), "sky_energy": 1.0,
				"ambient_energy": 0.65, "fog_color": Color(0.70, 0.80, 0.92), "fog_density": 0.0006,
				"sun_pitch": -52.0, "sun_yaw": -40.0, "sun_color": Color(1.0, 0.97, 0.90),
				"sun_energy": 1.25, "glow": false,
			}


# ==============================================================================
# ZEMİN
# ==============================================================================
func _build_ground(ground: String) -> void:
	var bounds: Rect2 = _spline.get_bounds()
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = bounds.size + Vector2(2400.0, 2400.0)

	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = GROUND_COLORS.get(ground, GROUND_COLORS["grass"])
	material.roughness = 1.0

	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.name = "Ground"
	instance.mesh = plane
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var center: Vector2 = bounds.get_center()
	instance.position = Vector3(center.x, Y_GROUND, center.y)
	_content_root.add_child(instance)


# ==============================================================================
# DÜZ YÜZEYLER: ASFALT + ÇİZGİLER + DAMA + BORDÜR + PİT YOLU + GRID
# ==============================================================================
func _build_surface_mesh() -> void:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var half: float = _spline.get_half_width()
	var count: int = _spline.get_sample_count()
	var spacing: float = _spline.get_sample_spacing()

	# 1) Asfalt gövdesi (hafif ton değişimiyle).
	for i: int in range(count):
		var d0: float = float(i) * spacing
		var d1: float = float(i + 1) * spacing
		var color: Color = COLOR_ASPHALT if (i / 6) % 2 == 0 else COLOR_ASPHALT_ALT
		_add_strip(st, d0, d1, -half, half, Y_ASPHALT, color)

	# 2) Beyaz pist sınır çizgileri.
	var line_outer: float = half - EDGE_LINE_INSET
	var line_inner: float = line_outer - EDGE_LINE_WIDTH
	for i: int in range(count):
		var d0: float = float(i) * spacing
		var d1: float = float(i + 1) * spacing
		_add_strip(st, d0, d1, -line_outer, -line_inner, Y_LINES, COLOR_LINE_WHITE)
		_add_strip(st, d0, d1, line_inner, line_outer, Y_LINES, COLOR_LINE_WHITE)

	# 3) Kırmızı-beyaz bordürler (viraj bölgelerinde, her iki kenarda).
	_add_kerbs(st, half)

	# 4) Pit yolu.
	_add_pit_lane_surface(st)

	# 5) Start/finish dama şeridi.
	_add_checkered_line(st, half)

	# 6) Grid kutuları.
	_add_grid_slots(st, half)

	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.92
	material.metallic_specular = 0.25

	var mesh: ArrayMesh = st.commit()
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.name = "TrackSurface"
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_content_root.add_child(instance)


## Pist mesafesi d0 -> d1 arasında, yanal ofset a -> b (a < b, metre; negatif = sol) düz şerit.
func _add_strip(st: SurfaceTool, d0: float, d1: float, offset_a: float, offset_b: float, y: float, color: Color) -> void:
	var p0: Vector3 = _spline.get_position_at(d0)
	var p1: Vector3 = _spline.get_position_at(d1)
	var r0: Vector3 = _spline.get_right_at(d0)
	var r1: Vector3 = _spline.get_right_at(d1)
	var lift: Vector3 = Vector3(0.0, y, 0.0)
	_add_flat_quad(st,
		p0 + r0 * offset_a + lift, p0 + r0 * offset_b + lift,
		p1 + r1 * offset_a + lift, p1 + r1 * offset_b + lift,
		color)


## l0/r0: başlangıç kenarı (sol/sağ), l1/r1: bitiş kenarı. Normal her zaman yukarı.
func _add_flat_quad(st: SurfaceTool, l0: Vector3, r0: Vector3, l1: Vector3, r1: Vector3, color: Color) -> void:
	st.set_normal(Vector3.UP)
	st.set_color(color)
	st.add_vertex(l0)
	st.add_vertex(l1)
	st.add_vertex(r0)
	st.add_vertex(r0)
	st.add_vertex(l1)
	st.add_vertex(r1)


func _add_kerbs(st: SurfaceTool, half: float) -> void:
	var count: int = _spline.get_sample_count()
	var spacing: float = _spline.get_sample_spacing()

	# turn-physics: kerb haritası TrackSpline'dan gelir (fizik ile aynı yerler ve aynı genişlik).
	# Viraj örnekleri ± 3 örnek; pist verisinde "kerbs_on_straights" varsa her yerde.
	var stripes_per_sample: int = maxi(1, roundi(spacing / KERB_STRIPE_LENGTH))
	var stripe_length: float = spacing / float(stripes_per_sample)
	var stripe_counter: int = 0
	for i: int in range(count):
		var sample_start: float = float(i) * spacing
		var left_kerb: bool = _spline.has_kerb_at(sample_start, -1.0)
		var right_kerb: bool = _spline.has_kerb_at(sample_start, 1.0)
		if not left_kerb and not right_kerb:
			continue
		for s: int in range(stripes_per_sample):
			var d0: float = sample_start + float(s) * stripe_length
			var d1: float = d0 + stripe_length
			var color: Color = COLOR_KERB_RED if stripe_counter % 2 == 0 else COLOR_KERB_WHITE
			stripe_counter += 1
			if left_kerb:
				_add_strip(st, d0, d1, -half - _kerb_width, -half, Y_KERB, color)
			# Pit penceresinde sağ kerb yok (pit yolu ile çakışmasın).
			if right_kerb:
				_add_strip(st, d0, d1, half, half + _kerb_width, Y_KERB, color)


func _add_pit_lane_surface(st: SurfaceTool) -> void:
	var entry: float = _spline.get_pit_entry_distance()
	var window_length: float = _spline.get_pit_window_length()
	var step: float = _spline.get_sample_spacing()
	var steps: int = maxi(2, int(ceil(window_length / step)))
	var lane_half: float = TrackSpline.PIT_LANE_WIDTH * 0.5
	var lift: Vector3 = Vector3(0.0, Y_PIT, 0.0)
	var line_lift: Vector3 = Vector3(0.0, Y_LINES, 0.0)

	for i: int in range(steps):
		var d0: float = entry + window_length * float(i) / float(steps)
		var d1: float = entry + window_length * float(i + 1) / float(steps)
		var c0: float = _spline.get_pit_lane_offset_at(d0)
		var c1: float = _spline.get_pit_lane_offset_at(d1)
		var p0: Vector3 = _spline.get_position_at(d0)
		var p1: Vector3 = _spline.get_position_at(d1)
		var r0: Vector3 = _spline.get_right_at(d0)
		var r1: Vector3 = _spline.get_right_at(d1)
		_add_flat_quad(st,
			p0 + r0 * (c0 - lane_half) + lift, p0 + r0 * (c0 + lane_half) + lift,
			p1 + r1 * (c1 - lane_half) + lift, p1 + r1 * (c1 + lane_half) + lift,
			COLOR_PIT_LANE)
		# Pit yolunun dış (sağ) kenar çizgisi.
		_add_flat_quad(st,
			p0 + r0 * (c0 + lane_half - 0.6) + line_lift, p0 + r0 * (c0 + lane_half - 0.25) + line_lift,
			p1 + r1 * (c1 + lane_half - 0.6) + line_lift, p1 + r1 * (c1 + lane_half - 0.25) + line_lift,
			COLOR_LINE_WHITE)


func _add_checkered_line(st: SurfaceTool, half: float) -> void:
	var columns: int = maxi(8, int(round(half * 2.0 / 1.0)))
	var cell_width: float = half * 2.0 / float(columns)
	var cell_length: float = 1.0
	for row: int in range(2):
		var d0: float = -cell_length + float(row) * cell_length
		var d1: float = d0 + cell_length
		for column: int in range(columns):
			var a: float = -half + float(column) * cell_width
			var color: Color = COLOR_LINE_WHITE if (row + column) % 2 == 0 else COLOR_CHECK_DARK
			_add_strip(st, d0, d1, a, a + cell_width, Y_CHECKER, color)


## Grid sırası (1 tabanlı) -> Vector2(pist mesafesi, yatay konum -1..1). Araç merkezini verir.
static func get_grid_slot(grid_position: int) -> Vector2:
	var index: int = maxi(grid_position, 1) - 1
	var distance: float = GRID_FIRST_SLOT_DISTANCE - float(index) * GRID_SLOT_SPACING
	var lateral: float = -GRID_LATERAL_NORM if index % 2 == 0 else GRID_LATERAL_NORM
	return Vector2(distance, lateral)


func _add_grid_slots(st: SurfaceTool, _half: float) -> void:
	for slot: int in range(GRID_SLOT_COUNT):
		var grid_slot: Vector2 = get_grid_slot(slot + 1)
		var d: float = grid_slot.x
		var center: float = _spline.get_lateral_offset_meters(grid_slot.y, TrackSpline.CAR_TRACK_MARGIN)
		# Grid cebinin ön çizgisi (aracın burnunun önünde) + iki yan çizgi.
		_add_strip(st, d + 3.0, d + 3.35, center - 1.6, center + 1.6, Y_LINES, COLOR_LINE_WHITE)
		_add_strip(st, d - 2.4, d + 3.0, center - 1.6, center - 1.3, Y_LINES, COLOR_LINE_WHITE)
		_add_strip(st, d - 2.4, d + 3.0, center + 1.3, center + 1.6, Y_LINES, COLOR_LINE_WHITE)


# ==============================================================================
# BARİYERLER
# ==============================================================================
func _build_barriers(theme: String) -> void:
	var half: float = _spline.get_half_width()
	var is_street: bool = _spline.track_width <= STREET_WIDTH_LIMIT
	var runoff: float = STREET_RUNOFF if is_street else CIRCUIT_RUNOFF
	var offset: float = half + _kerb_width + runoff
	var count: int = _spline.get_sample_count()
	var spacing: float = _spline.get_sample_spacing()

	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	for i: int in range(count):
		var d: float = float(i) * spacing + spacing * 0.5
		var track_point: Vector3 = _spline.get_position_at(d)
		var right: Vector3 = _spline.get_right_at(d)
		var orient: Basis = Basis.looking_at(_spline.get_forward_at(d), Vector3.UP)
		for side: float in [-1.0, 1.0]:
			if side > 0.0 and _spline.get_pit_lane_blend(d) > 0.0:
				continue  # Pit bölgesinde sağ bariyer yerine pit duvarı var.
			var point: Vector3 = track_point + right * (offset * side)
			if not _spline.is_point_clear(point, half + _kerb_width + 0.5):
				continue
			point.y = 0.5
			transforms.append(Transform3D(orient, point))
			var stripe: bool = (i % 2) == 0
			if is_street:
				colors.append(Color(0.78, 0.78, 0.80) if stripe else Color(0.70, 0.70, 0.72))
			else:
				colors.append(COLOR_KERB_RED if stripe else COLOR_KERB_WHITE)

	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(0.6, 1.0, spacing + 0.15)
	_add_multimesh("Barriers", box, transforms, colors, _make_vertex_color_material(0.8), true)
	if theme == "night":
		_build_floodlights(offset + 4.0)


func _build_floodlights(offset: float) -> void:
	var length: float = _spline.get_total_length()
	var half: float = _spline.get_half_width()
	var pole_transforms: Array[Transform3D] = []
	var head_transforms: Array[Transform3D] = []
	var spacing: float = 70.0
	var count: int = int(length / spacing)
	for i: int in range(count):
		var d: float = float(i) * spacing
		var side: float = -1.0 if i % 2 == 0 else 1.0
		if side > 0.0 and _spline.get_pit_lane_blend(d) > 0.0:
			side = -1.0
		var point: Vector3 = _spline.get_position_at(d) + _spline.get_right_at(d) * (offset * side)
		if not _spline.is_point_clear(point, half + 3.0):
			continue
		var orient: Basis = Basis.looking_at(_spline.get_forward_at(d), Vector3.UP)
		pole_transforms.append(Transform3D(orient, point + Vector3(0.0, 7.0, 0.0)))
		head_transforms.append(Transform3D(orient, point + Vector3(0.0, 14.2, 0.0) - _spline.get_right_at(d) * side * 0.8))

	var pole: BoxMesh = BoxMesh.new()
	pole.size = Vector3(0.35, 14.0, 0.35)
	var pole_material: StandardMaterial3D = StandardMaterial3D.new()
	pole_material.albedo_color = Color(0.35, 0.36, 0.40)
	_add_multimesh("FloodlightPoles", pole, pole_transforms, [], pole_material, false)

	var head: BoxMesh = BoxMesh.new()
	head.size = Vector3(2.6, 0.6, 1.0)
	var head_material: StandardMaterial3D = StandardMaterial3D.new()
	head_material.albedo_color = Color(1.0, 0.98, 0.9)
	head_material.emission_enabled = true
	head_material.emission = Color(1.0, 0.96, 0.85)
	head_material.emission_energy_multiplier = 3.0
	_add_multimesh("FloodlightHeads", head, head_transforms, [], head_material, false)


# ==============================================================================
# PİT YOLU YAPILARI: PİT DUVARI + GARAJLAR
# ==============================================================================
func _build_pit_structures() -> void:
	var half: float = _spline.get_half_width()
	var entry: float = _spline.get_pit_entry_distance()
	var window_length: float = _spline.get_pit_window_length()
	var step: float = _spline.get_sample_spacing()
	var wall_offset: float = half + TrackSpline.PIT_LANE_GAP * 0.5
	var garage_offset: float = _spline.get_pit_lane_center_offset() + TrackSpline.PIT_LANE_WIDTH * 0.5 + 1.5 + 5.0

	# Pit duvarı (tam pit bölümünde, pist ile pit yolu arasında).
	var wall_transforms: Array[Transform3D] = []
	var steps: int = maxi(2, int(ceil(window_length / step)))
	for i: int in range(steps):
		var d: float = entry + window_length * (float(i) + 0.5) / float(steps)
		if _spline.get_pit_lane_blend(d) < 0.98:
			continue
		var orient: Basis = Basis.looking_at(_spline.get_forward_at(d), Vector3.UP)
		var point: Vector3 = _spline.get_position_at(d) + _spline.get_right_at(d) * wall_offset
		point.y = 0.55
		wall_transforms.append(Transform3D(orient, point))
	var wall: BoxMesh = BoxMesh.new()
	wall.size = Vector3(0.6, 1.1, window_length / float(steps) + 0.1)
	var wall_material: StandardMaterial3D = StandardMaterial3D.new()
	wall_material.albedo_color = Color(0.85, 0.86, 0.88)
	_add_multimesh("PitWall", wall, wall_transforms, [], wall_material, true)

	# Garajlar (takım renkleriyle).
	var team_colors: Array[Color] = [
		Color(0.05, 0.12, 0.45), Color(0.85, 0.05, 0.05), Color(0.0, 0.62, 0.58),
		Color(1.0, 0.5, 0.0), Color(0.0, 0.42, 0.25), Color(0.15, 0.45, 0.95),
		Color(0.92, 0.92, 0.94), Color(0.35, 0.36, 0.40), Color(0.55, 0.0, 0.1),
		Color(0.1, 0.1, 0.12), Color(0.0, 0.85, 0.35),
	]
	var garage_transforms: Array[Transform3D] = []
	var garage_colors: Array[Color] = []
	var garage_spacing: float = 15.0
	var garage_count: int = int(window_length / garage_spacing)
	var team_index: int = 0
	for i: int in range(garage_count):
		var d: float = entry + float(i) * garage_spacing + garage_spacing * 0.5
		if _spline.get_pit_lane_blend(d) < 0.98:
			continue
		var right: Vector3 = _spline.get_right_at(d)
		var point: Vector3 = _spline.get_position_at(d) + right * garage_offset
		if not _spline.is_point_clear(point, half + 6.0):
			continue
		point.y = 2.75
		garage_transforms.append(Transform3D(Basis.looking_at(_spline.get_forward_at(d), Vector3.UP), point))
		garage_colors.append(team_colors[team_index % team_colors.size()])
		team_index += 1
	var garage: BoxMesh = BoxMesh.new()
	garage.size = Vector3(10.0, 5.5, garage_spacing - 1.0)
	_add_multimesh("PitGarages", garage, garage_transforms, garage_colors, _make_vertex_color_material(0.6), true)


# ==============================================================================
# TRİBÜNLER (start düzlüğü boyunca, pit yolunun karşı tarafında)
# ==============================================================================
func _build_grandstands() -> void:
	var half: float = _spline.get_half_width()
	var is_street: bool = _spline.track_width <= STREET_WIDTH_LIMIT
	var base_offset: float = half + _kerb_width + (STREET_RUNOFF if is_street else CIRCUIT_RUNOFF) + 5.0
	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	var seat_colors: Array[Color] = [Color(0.85, 0.1, 0.1), Color(0.95, 0.95, 0.95), Color(0.15, 0.3, 0.75)]
	var block_length: float = 24.0
	var tiers: int = 4

	var d: float = -260.0
	while d <= 260.0:
		var forward: Vector3 = _spline.get_forward_at(d)
		var right: Vector3 = _spline.get_right_at(d)
		var orient: Basis = Basis.looking_at(forward, Vector3.UP)
		var track_point: Vector3 = _spline.get_position_at(d)
		for tier: int in range(tiers):
			var height: float = 1.5 + float(tier) * 2.2
			var lateral: float = base_offset + float(tier) * 4.0
			var point: Vector3 = track_point - right * lateral
			if not _spline.is_point_clear(point, half + 4.0):
				break
			point.y = height * 0.5
			var scaled_basis: Basis = orient.scaled_local(Vector3(4.0, height, block_length - 1.0))
			transforms.append(Transform3D(scaled_basis, point))
			colors.append(seat_colors[tier % seat_colors.size()])
		d += block_length

	var unit_box: BoxMesh = BoxMesh.new()
	unit_box.size = Vector3.ONE
	_add_multimesh("Grandstands", unit_box, transforms, colors, _make_vertex_color_material(0.85), true)


# ==============================================================================
# ÇEVRE: AĞAÇLAR / KUM TEPELERİ / BİNALAR
# ==============================================================================
func _build_scenery(ground: String, theme: String) -> void:
	match ground:
		"urban":
			_build_buildings(theme)
		"sand":
			_build_dunes()
		_:
			_build_trees()


func _scatter_points(spacing: float, min_offset: float, max_offset: float, clearance: float) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	var length: float = _spline.get_total_length()
	var count: int = int(length / spacing)
	for i: int in range(count):
		var d: float = float(i) * spacing + _rng.randf_range(0.0, spacing * 0.5)
		for side: float in [-1.0, 1.0]:
			if _rng.randf() < 0.25:
				continue
			# Pit garajlarının arkasını boş bırak.
			if side > 0.0 and _spline.get_pit_lane_blend(d) > 0.0:
				continue
			var lateral: float = _rng.randf_range(min_offset, max_offset)
			var point: Vector3 = _spline.get_position_at(d) + _spline.get_right_at(d) * (lateral * side)
			if not _spline.is_point_clear(point, clearance):
				continue
			var yaw: float = _rng.randf_range(0.0, TAU)
			result.append(Transform3D(Basis(Vector3.UP, yaw), point))
	return result


func _build_trees() -> void:
	var half: float = _spline.get_half_width()
	var base_offset: float = half + _kerb_width + CIRCUIT_RUNOFF
	var points: Array[Transform3D] = _scatter_points(38.0, base_offset + 10.0, base_offset + 70.0, base_offset + 6.0)
	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	for point: Transform3D in points:
		var scale_value: float = _rng.randf_range(0.8, 1.6)
		var height: float = 9.0 * scale_value
		var orient: Basis = point.basis.scaled_local(Vector3(scale_value, scale_value, scale_value))
		transforms.append(Transform3D(orient, point.origin + Vector3(0.0, height * 0.5, 0.0)))
		colors.append(Color(0.10, _rng.randf_range(0.30, 0.42), 0.12))
	var cone: CylinderMesh = CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 3.0
	cone.height = 9.0
	cone.radial_segments = 6
	cone.rings = 1
	_add_multimesh("Trees", cone, transforms, colors, _make_vertex_color_material(1.0), true)


func _build_dunes() -> void:
	var half: float = _spline.get_half_width()
	var base_offset: float = half + _kerb_width + CIRCUIT_RUNOFF
	var points: Array[Transform3D] = _scatter_points(55.0, base_offset + 18.0, base_offset + 120.0, base_offset + 14.0)
	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	for point: Transform3D in points:
		var width_scale: float = _rng.randf_range(2.0, 4.5)
		var height_scale: float = _rng.randf_range(0.5, 1.4)
		var orient: Basis = point.basis.scaled_local(Vector3(width_scale, height_scale, width_scale * 0.8))
		transforms.append(Transform3D(orient, point.origin + Vector3(0.0, 2.0 * height_scale, 0.0)))
		var tone: float = _rng.randf_range(0.9, 1.08)
		colors.append(Color(0.70 * tone, 0.56 * tone, 0.36 * tone))
	var dune: CylinderMesh = CylinderMesh.new()
	dune.top_radius = 0.6
	dune.bottom_radius = 4.0
	dune.height = 4.0
	dune.radial_segments = 7
	dune.rings = 1
	_add_multimesh("Dunes", dune, transforms, colors, _make_vertex_color_material(1.0), false)
	# Seyrek palmiye benzeri koniler (canlılık için).
	_build_trees_sparse()


func _build_trees_sparse() -> void:
	var half: float = _spline.get_half_width()
	var base_offset: float = half + _kerb_width + CIRCUIT_RUNOFF
	var points: Array[Transform3D] = _scatter_points(110.0, base_offset + 8.0, base_offset + 40.0, base_offset + 5.0)
	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	for point: Transform3D in points:
		var scale_value: float = _rng.randf_range(0.7, 1.1)
		var orient: Basis = point.basis.scaled_local(Vector3(scale_value, scale_value, scale_value))
		transforms.append(Transform3D(orient, point.origin + Vector3(0.0, 4.5 * scale_value, 0.0)))
		colors.append(Color(0.16, 0.42, 0.18))
	var cone: CylinderMesh = CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 2.2
	cone.height = 9.0
	cone.radial_segments = 6
	cone.rings = 1
	_add_multimesh("Palms", cone, transforms, colors, _make_vertex_color_material(1.0), true)


func _build_buildings(theme: String) -> void:
	var half: float = _spline.get_half_width()
	var base_offset: float = half + _kerb_width + STREET_RUNOFF
	var points: Array[Transform3D] = _scatter_points(34.0, base_offset + 12.0, base_offset + 55.0, base_offset + 10.0)
	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	var is_night: bool = theme == "night"
	for point: Transform3D in points:
		var width: float = _rng.randf_range(10.0, 22.0)
		var depth: float = _rng.randf_range(10.0, 22.0)
		var height: float = _rng.randf_range(10.0, 48.0)
		var orient: Basis = point.basis.scaled_local(Vector3(width, height, depth))
		transforms.append(Transform3D(orient, point.origin + Vector3(0.0, height * 0.5, 0.0)))
		var tone: float = _rng.randf_range(0.35, 0.75)
		if is_night:
			colors.append(Color(0.12 + tone * 0.1, 0.13 + tone * 0.12, 0.2 + tone * 0.2))
		else:
			colors.append(Color(tone, tone * 0.98, tone * 1.04))
	var unit_box: BoxMesh = BoxMesh.new()
	unit_box.size = Vector3.ONE
	_add_multimesh("Buildings", unit_box, transforms, colors, _make_vertex_color_material(0.9), true)


# ==============================================================================
# START/FINISH TAKI (GANTRY)
# ==============================================================================
func _build_gantry() -> void:
	var half: float = _spline.get_half_width()
	var forward: Vector3 = _spline.get_forward_at(0.0)
	var right: Vector3 = _spline.get_right_at(0.0)
	var origin: Vector3 = _spline.get_position_at(0.0)
	var orient: Basis = Basis.looking_at(forward, Vector3.UP)

	var root: Node3D = Node3D.new()
	root.name = "StartGantry"
	root.transform = Transform3D(orient, origin)
	_content_root.add_child(root)

	var frame_material: StandardMaterial3D = StandardMaterial3D.new()
	frame_material.albedo_color = Color(0.12, 0.13, 0.16)
	frame_material.metallic = 0.4
	frame_material.roughness = 0.5

	var span: float = half + 1.8
	var beam_height: float = 7.2
	# Yerel uzay: +X = sağ, -Z = ileri.
	for side: float in [-1.0, 1.0]:
		_add_box(root, Vector3(0.8, beam_height + 0.6, 0.8), Vector3(side * span, (beam_height + 0.6) * 0.5, 0.0), frame_material)
	_add_box(root, Vector3(span * 2.0 + 0.8, 1.2, 1.0), Vector3(0.0, beam_height, 0.0), frame_material)

	# 5 ışık modülü — her birinde 2 kırmızı lamba (yaklaşan araçlara bakar: +Z yönü).
	_start_light_materials.clear()
	var lamp_mesh: SphereMesh = SphereMesh.new()
	lamp_mesh.radius = 0.24
	lamp_mesh.height = 0.48
	lamp_mesh.radial_segments = 10
	lamp_mesh.rings = 5
	for i: int in range(5):
		var x: float = (float(i) - 2.0) * 1.5
		_add_box(root, Vector3(1.0, 1.4, 0.5), Vector3(x, beam_height - 1.2, 0.3), frame_material)
		var lamp_material: StandardMaterial3D = StandardMaterial3D.new()
		_start_light_materials.append(lamp_material)
		for lamp_row: int in range(2):
			var lamp: MeshInstance3D = MeshInstance3D.new()
			lamp.mesh = lamp_mesh
			lamp.material_override = lamp_material
			lamp.position = Vector3(x, beam_height - 0.85 - float(lamp_row) * 0.65, 0.6)
			lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(lamp)
	set_start_lights(0)

	var label: Label3D = Label3D.new()
	label.text = "F1 AUTORACE"
	label.font_size = 96
	label.pixel_size = 0.012
	label.modulate = Color(1.0, 1.0, 1.0)
	label.outline_modulate = Color(0.88, 0.02, 0.0)
	label.outline_size = 18
	label.position = Vector3(0.0, beam_height, 0.52)
	root.add_child(label)


# ==============================================================================
# YETENEK KAPISI KEMERLERİ
# ==============================================================================
func _build_card_gates() -> void:
	_card_gates_root = Node3D.new()
	_card_gates_root.name = "CardGates"
	_content_root.add_child(_card_gates_root)

	var half: float = _spline.get_half_width()
	var distances: Array[float] = _spline.get_card_gate_distances()
	for gate_index: int in range(distances.size()):
		var d: float = distances[gate_index]
		var color: Color = COLOR_CARD_GATE_BLUE if gate_index % 2 == 0 else COLOR_CARD_GATE_GOLD
		var gate: Node3D = Node3D.new()
		gate.name = "CardGate%d" % (gate_index + 1)
		gate.transform = Transform3D(Basis.looking_at(_spline.get_forward_at(d), Vector3.UP), _spline.get_position_at(d))
		_card_gates_root.add_child(gate)

		var solid: StandardMaterial3D = StandardMaterial3D.new()
		solid.albedo_color = Color(color.r, color.g, color.b, 0.75)
		solid.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		solid.emission_enabled = true
		solid.emission = color
		solid.emission_energy_multiplier = 1.6
		solid.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

		var curtain: StandardMaterial3D = StandardMaterial3D.new()
		curtain.albedo_color = Color(color.r, color.g, color.b, 0.12)
		curtain.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		curtain.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		curtain.cull_mode = BaseMaterial3D.CULL_DISABLED

		var span: float = half + 1.4
		var height: float = 9.0
		for side: float in [-1.0, 1.0]:
			_add_box(gate, Vector3(0.7, height, 0.7), Vector3(side * span, height * 0.5, 0.0), solid, false)
		_add_box(gate, Vector3(span * 2.0 + 0.7, 0.8, 0.8), Vector3(0.0, height, 0.0), solid, false)
		_add_box(gate, Vector3(span * 2.0, height - 0.4, 0.05), Vector3(0.0, (height - 0.4) * 0.5, 0.0), curtain, false)

		var label: Label3D = Label3D.new()
		label.text = "YETENEK KAPISI %d" % (gate_index + 1)
		label.font_size = 72
		label.pixel_size = 0.012
		label.modulate = Color(1.0, 1.0, 1.0)
		label.outline_modulate = color.darkened(0.4)
		label.outline_size = 14
		label.position = Vector3(0.0, height + 0.9, 0.0)
		label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		gate.add_child(label)


# ==============================================================================
# YARDIMCILAR
# ==============================================================================
func _add_box(parent: Node3D, size: Vector3, local_position: Vector3, material: Material, cast_shadow: bool = true) -> MeshInstance3D:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = local_position
	if not cast_shadow:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance


func _make_vertex_color_material(roughness: float) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = roughness
	return material


func _add_multimesh(node_name: String, mesh: Mesh, transforms: Array[Transform3D], colors: Array[Color], material: Material, cast_shadow: bool) -> MultiMeshInstance3D:
	var multimesh: MultiMesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = not colors.is_empty()
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	for i: int in range(transforms.size()):
		multimesh.set_instance_transform(i, transforms[i])
		if multimesh.use_colors:
			multimesh.set_instance_color(i, colors[i] if i < colors.size() else Color.WHITE)

	var instance: MultiMeshInstance3D = MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = multimesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_content_root.add_child(instance)
	return instance
