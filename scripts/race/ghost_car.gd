class_name GhostCar
extends Node3D
## F1 AutoRace PC — Zamana karşı hayalet aracı (yalnız görsel).
##
## GhostData'daki turu oynatır: `show_at(t)` → konum / yön / gövde açısı örnekler arasında interpolasyonla.
## Fiziğe ve diğer araçlara hiç dokunmaz (RaceManager.cars dizisinde değil, çarpışma yok).
## Görünüm: oyuncunun araç tasarımı, tek renk yarı saydam parlak malzeme; kameraya / oyuncuya çok
## yaklaşınca daha da saydamlaşır (oyuncunun görüşünü kapatmasın).

const GHOST_COLOR: Color = Color(0.35, 0.85, 1.0)
const BASE_ALPHA: float = 0.42
const NEAR_ALPHA: float = 0.12
const NEAR_FADE_START: float = 14.0   # m — oyuncuya bundan yakınsa saydamlaşmaya başlar
const NEAR_FADE_END: float = 4.0

var ghost: GhostData = null
var visual: F1CarVisual = null
var _material: StandardMaterial3D = null
var _alpha: float = BASE_ALPHA


func _init() -> void:
	visual = F1CarVisual.new()
	visual.name = "GhostVisual"
	add_child(visual)


func _ready() -> void:
	visual.set_design(GameState.car_design.get("design", CarDesignDatabase.default_design()) if GameState.car_design.get("design", null) is Dictionary else CarDesignDatabase.default_design())
	visual.set_sparks_enabled(false)
	_material = StandardMaterial3D.new()
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.albedo_color = Color(GHOST_COLOR.r, GHOST_COLOR.g, GHOST_COLOR.b, BASE_ALPHA)
	_material.cull_mode = BaseMaterial3D.CULL_BACK
	_material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
	_apply_ghost_material(visual)
	visible = false


func _apply_ghost_material(node: Node) -> void:
	if node is GeometryInstance3D:
		var geo: GeometryInstance3D = node as GeometryInstance3D
		geo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if geo is MeshInstance3D:
			geo.material_override = _material
		elif geo is GPUParticles3D:
			geo.visible = false
	elif node is Light3D:
		(node as Light3D).visible = false
	for child: Node in node.get_children():
		_apply_ghost_material(child)


func set_ghost(data: GhostData) -> void:
	ghost = data
	visible = ghost != null and ghost.is_valid()


## Tur süresi t'deki pozda göster. player_pos: oyuncu konumu (yakınken saydamlaşma).
func show_at(t: float, delta: float, player_pos: Vector3) -> void:
	if ghost == null or not ghost.is_valid():
		visible = false
		return
	if t > ghost.lap_time + 0.5:
		# Hayalet turu bitirdi: oyuncu daha yavaş — hayalet çizgide kaybolur.
		visible = false
		return
	var pose: Dictionary = ghost.pose_at_time(t)
	if pose.is_empty():
		visible = false
		return
	visible = true
	var pos: Vector3 = pose["pos"]
	transform = Transform3D(Basis.from_euler(Vector3(float(pose["pitch"]), float(pose["yaw"]), 0.0)), pos)
	visual.rotation.y = float(pose["body"])
	visual.update_visuals(delta, float(pose["speed"]), 0.0, false)
	var dist: float = pos.distance_to(player_pos)
	var near: float = clampf((NEAR_FADE_START - dist) / (NEAR_FADE_START - NEAR_FADE_END), 0.0, 1.0)
	var target_alpha: float = lerpf(BASE_ALPHA, NEAR_ALPHA, near)
	_alpha = lerpf(_alpha, target_alpha, 1.0 - exp(-10.0 * delta))
	_material.albedo_color.a = _alpha
