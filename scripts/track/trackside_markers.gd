class_name TracksideMarkers
extends Node3D
## F1 AutoRace PC — Pist kenarı hız referansları (ses-efekt dalı). Yalnızca görsel; fizik / çarpışma yok.
##
## Pist yolu (TrackSpline) boyunca belirli aralıklarla tekrar eden basit objeler yerleştirir:
##   • Direkler: bariyerin hemen arkasında, iki yanda (reflektör bantlı). Hız hissinin ana kaynağı.
##   • Tabelalar: her N direkte bir, renkli reklam panosu (yaklaşan araca dönük).
##   • Fren mesafe tabelaları: her fren bölgesinden önce 150 / 100 / 50 m (bariyer işareti, çizgili).
## Hepsi MultiMeshInstance3D (birkaç çizim çağrısı); 5 km pistte ~500 obje.

## Direk aralığı (m).
@export var spacing: float = 24.0
## Her kaç direkte bir reklam tabelası (0 = tabela yok).
@export var sign_every: int = 5
## Bariyerin dışına (arkasına) ek mesafe (m).
@export var outside_offset: float = 0.7
## Direk boyu (m) ve kalınlığı (m).
@export var pole_height: float = 4.4
@export var pole_thickness: float = 0.24
## İki yanda da direk olsun mu (false: sırayla sol / sağ).
@export var both_sides: bool = true
## Fren bölgesi öncesi mesafe tabelaları.
@export var braking_boards: bool = true
@export var braking_board_distances: Array[float] = [150.0, 100.0, 50.0]
## Reklam tabelası renkleri (sırayla).
@export var sign_colors: Array[Color] = [
	Color(0.85, 0.10, 0.08), Color(0.95, 0.95, 0.95), Color(0.10, 0.35, 0.85), Color(1.0, 0.78, 0.10), Color(0.08, 0.08, 0.10)]

var _spline: TrackSpline = null
var built_counts: Dictionary = {}


func _init() -> void:
	name = "TracksideMarkers"


## Pist kurulduktan sonra çağrılır. Daha önce kurulanları temizler.
func build(spline: TrackSpline) -> void:
	for child: Node in get_children():
		child.queue_free()
	_spline = spline
	built_counts = {"poles": 0, "signs": 0, "boards": 0}
	if spline == null or not spline.is_valid():
		return
	var half: float = spline.get_half_width()
	var barrier_offset: float = half + spline.get_kerb_width_meters() + spline.get_runoff_meters()
	var offset: float = barrier_offset + outside_offset
	var length: float = spline.get_total_length()
	var count: int = int(length / maxf(spacing, 4.0))

	var pole_xf: Array[Transform3D] = []
	var band_xf: Array[Transform3D] = []
	var sign_xf: Array[Transform3D] = []
	var sign_col: Array[Color] = []
	for i: int in range(count):
		var d: float = float(i) * spacing
		var sides: Array[float] = []
		if both_sides:
			sides.assign([-1.0, 1.0])
		else:
			sides.append(-1.0 if i % 2 == 0 else 1.0)
		var orient: Basis = Basis.looking_at(spline.get_forward_at(d), Vector3.UP)
		for side: float in sides:
			if side > 0.0 and spline.get_pit_lane_blend(d) > 0.0:
				continue  # pit bölgesi: sağda pit duvarı / garajlar var
			var base: Vector3 = spline.get_position_at(d) + spline.get_right_at(d) * (offset * side)
			if not spline.is_point_clear(base, half + spline.get_kerb_width_meters() + 1.0):
				continue
			base.y = 0.0
			pole_xf.append(Transform3D(orient, base + Vector3(0.0, pole_height * 0.5, 0.0)))
			band_xf.append(Transform3D(orient, base + Vector3(0.0, pole_height * 0.78, 0.0)))
			if sign_every > 0 and i % sign_every == 0:
				var sign_pos: Vector3 = base + spline.get_right_at(d) * (side * 0.9) + Vector3(0.0, 2.3, 0.0)
				sign_xf.append(Transform3D(orient, sign_pos))
				sign_col.append(sign_colors[(int(float(i) / float(maxi(sign_every, 1))) + (1 if side > 0.0 else 0)) % maxi(sign_colors.size(), 1)] if not sign_colors.is_empty() else Color.WHITE)

	var pole_mesh: BoxMesh = BoxMesh.new()
	pole_mesh.size = Vector3(pole_thickness, pole_height, pole_thickness)
	_add_multimesh("MarkerPoles", pole_mesh, pole_xf, [], _flat_material(Color(0.92, 0.92, 0.94), 0.6, false))
	var band_mesh: BoxMesh = BoxMesh.new()
	band_mesh.size = Vector3(pole_thickness * 1.25, 0.7, pole_thickness * 1.25)
	_add_multimesh("MarkerReflectors", band_mesh, band_xf, [], _flat_material(Color(1.0, 0.55, 0.05), 0.3, true))
	var sign_mesh: BoxMesh = BoxMesh.new()
	sign_mesh.size = Vector3(2.6, 1.1, 0.08)
	_add_multimesh("MarkerSigns", sign_mesh, sign_xf, sign_col, _vertex_material())
	built_counts["poles"] = pole_xf.size()
	built_counts["signs"] = sign_xf.size()
	if braking_boards:
		_build_braking_boards(offset)


## Her fren bölgesinin başından önce 150 / 100 / 50 m tabelaları (dönüş yönünün dış tarafında).
func _build_braking_boards(offset: float) -> void:
	var spline: TrackSpline = _spline
	var step: float = spline.get_sample_spacing()
	var length: float = spline.get_total_length()
	var half: float = spline.get_half_width()
	var board_xf: Array[Transform3D] = []
	var stripe_xf: Array[Transform3D] = []
	var label_parent: Node3D = Node3D.new()
	label_parent.name = "BrakingBoardLabels"
	add_child(label_parent)
	var last_zone: float = -INF
	var d: float = step
	while d < length:
		var starts: bool = spline.is_braking_zone_at(d) and not spline.is_braking_zone_at(d - step)
		if starts and d - last_zone > 260.0:
			last_zone = d
			var turn: int = spline.get_turn_direction_at(d + 60.0)
			var side: float = -1.0 if turn > 0 else 1.0  # tabela virajın dış tarafında (turn +1 = sağa dönüş → sol taraf)
			if turn == 0:
				side = -1.0
			for k: int in range(braking_board_distances.size()):
				var bd: float = spline.wrap_distance(d - braking_board_distances[k])
				if side > 0.0 and spline.get_pit_lane_blend(bd) > 0.0:
					continue
				var pos: Vector3 = spline.get_position_at(bd) + spline.get_right_at(bd) * ((offset - 0.4) * side)
				if not spline.is_point_clear(pos, half + spline.get_kerb_width_meters() + 1.0):
					continue
				pos.y = 1.25
				var orient: Basis = Basis.looking_at(spline.get_forward_at(bd), Vector3.UP)
				board_xf.append(Transform3D(orient, pos))
				# Çizgi sayısı: 150 → 3, 100 → 2, 50 → 1 (gerçek F1 fren tabelaları gibi).
				var stripes: int = braking_board_distances.size() - k
				for s: int in range(stripes):
					var y: float = 0.05 + float(s) * 0.28
					stripe_xf.append(Transform3D(orient.rotated(orient.z, 0.5), pos + Vector3(0.0, y, 0.0) + orient.z * 0.05))
				var label: Label3D = Label3D.new()
				label.text = "%d" % int(braking_board_distances[k])
				label.font_size = 96
				label.pixel_size = 0.006
				label.modulate = Color(0.05, 0.05, 0.06)
				label.outline_size = 0
				label.transform = Transform3D(orient, pos + Vector3(0.0, -0.55, 0.0) + orient.z * 0.06)
				label_parent.add_child(label)
		d += step
	var board_mesh: BoxMesh = BoxMesh.new()
	board_mesh.size = Vector3(1.3, 1.9, 0.08)
	_add_multimesh("BrakingBoards", board_mesh, board_xf, [], _flat_material(Color(0.97, 0.97, 0.97), 0.5, false))
	var stripe_mesh: BoxMesh = BoxMesh.new()
	stripe_mesh.size = Vector3(1.2, 0.12, 0.02)
	_add_multimesh("BrakingBoardStripes", stripe_mesh, stripe_xf, [], _flat_material(Color(0.06, 0.06, 0.07), 0.6, false))
	built_counts["boards"] = board_xf.size()


func _flat_material(color: Color, roughness: float, emissive: bool) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	if emissive:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = 1.4
	return m


func _vertex_material() -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.55
	return m


func _add_multimesh(node_name: String, mesh: Mesh, transforms: Array[Transform3D], colors: Array[Color], material: Material) -> void:
	if transforms.is_empty():
		return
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
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
