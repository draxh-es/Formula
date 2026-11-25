class_name PartHologram
extends Control
## F1 AutoRace PC — Garajda ışık altında havada süzülen 3D parça görseli (görsel paket).
##
## • Statik mod (kartlar / slotlar): parça modeli bir kez 3D olarak "fotoğraflanır" (SubViewport, tek kare),
##   ImageTexture olarak önbelleğe alınır ve tüm kartlarda paylaşılır — 20+ kartta bile ek 3D maliyeti yok.
## • Canlı mod (seçili parça detayı): tek bir SubViewport içinde model yavaşça döner.
## • İki görünüm stili (REALISTIC_STYLE):
##   - Gerçekçi showroom (varsayılan): üstten sıcak spot ışığı huzmesi, parçanın havadaki yüksekliğine göre
##     büyüyüp küçülen yumuşak zemin gölgesi, nadirlik renginde hafif zemin ışığı, yüzeyde ara sıra kayan
##     parlama. Parçalar aktif pilotun takım renkleriyle boyanır, 3 nokta stüdyo ışığı + gölge.
##   - Hologram: tarama çizgileri, titreme, nadirlik renginde kenar parıltısı ve projektör tabanı.
## Harici doku / model dosyası yok.

## false yapılırsa eski hologram görünümüne döner.
const REALISTIC_STYLE: bool = true
const RENDER_SIZE: Vector2i = Vector2i(320, 220)
const FLOAT_SPEED: float = 1.7

const REAL_SHADER_CODE: String = """
shader_type canvas_item;
uniform float time_offset = 0.0;

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	// Showroom parlaması: birkaç saniyede bir yüzeyden çapraz kayan yumuşak ışık.
	float phase = fract(TIME * 0.16 + time_offset * 0.13);
	float d = (UV.x + UV.y * 0.55) - (phase * 3.2 - 0.6);
	float glint = exp(-d * d * 160.0) * 0.32;
	COLOR = vec4(tex.rgb + vec3(1.0, 0.97, 0.9) * glint * tex.a, tex.a);
}
"""

const HOLO_SHADER_CODE: String = """
shader_type canvas_item;
uniform vec4 holo_color : source_color = vec4(0.35, 0.8, 1.0, 1.0);
uniform float holo_strength = 0.28;
uniform float time_offset = 0.0;

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	vec2 px = TEXTURE_PIXEL_SIZE * 2.5;
	float n = max(max(texture(TEXTURE, UV + vec2(px.x, 0.0)).a, texture(TEXTURE, UV - vec2(px.x, 0.0)).a),
		max(texture(TEXTURE, UV + vec2(0.0, px.y)).a, texture(TEXTURE, UV - vec2(0.0, px.y)).a));
	float glow = clamp(n - tex.a, 0.0, 1.0);
	float lum = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
	vec3 holo = mix(tex.rgb, holo_color.rgb * (0.35 + lum * 1.5), holo_strength);
	float scan = 0.88 + 0.12 * sin(UV.y * 150.0 - TIME * 5.0);
	float flicker = 0.95 + 0.05 * sin(TIME * 19.0 + time_offset * 5.0);
	vec3 rgb = holo * scan * flicker;
	rgb = mix(rgb, holo_color.rgb * 1.4, glow * (1.0 - tex.a));
	COLOR = vec4(rgb, max(tex.a * 0.95, glow * 0.75));
}
"""

static var _cache: Dictionary = {}
static var _waiting: Dictionary = {}
static var _queue: Array[String] = []
static var _busy: bool = false
static var _shader: Shader = null

var part_type: int = 0
var tier: bool = false
var accent_color: Color = Color(0.35, 0.8, 1.0)
var live: bool = false
var _image: TextureRect
var _viewport: SubViewport
var _pivot: Node3D
var _time_offset: float = 0.0
var _float_amount: float = 3.0
var _float_offset: float = 0.0


## size_px: görüntü boyutu • p_live: true ise model gerçek zamanlı döner (yalnızca detay panelinde kullan).
static func create(p_part_type: int, part: Dictionary, size_px: Vector2, p_live: bool = false) -> PartHologram:
	var holo: PartHologram = PartHologram.new()
	holo.part_type = p_part_type
	holo.tier = F1CarVisual.is_part_tier(part)
	var rarity_color: Color = GameConstants.get_rarity_color(int(part.get("rarity", 0)))
	holo.accent_color = rarity_color if REALISTIC_STYLE else rarity_color.lerp(Color(0.4, 0.85, 1.0), 0.25)
	holo.live = p_live
	holo.custom_minimum_size = size_px
	return holo


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_time_offset = randf() * TAU
	_float_amount = clampf(custom_minimum_size.y * 0.035, 1.5, 5.0)
	_image = TextureRect.new()
	_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var material_instance: ShaderMaterial = ShaderMaterial.new()
	material_instance.shader = _get_shader()
	material_instance.set_shader_parameter("time_offset", _time_offset)
	if not REALISTIC_STYLE:
		material_instance.set_shader_parameter("holo_color", accent_color)
	_image.material = material_instance
	add_child(_image)
	_layout_image()
	if live:
		_build_live_viewport()
	else:
		_request_texture()


## Süzülme CPU'da: gölge ile görselin yüksekliği aynı değerden hesaplanır.
func _process(delta: float) -> void:
	if live and _pivot != null:
		_pivot.rotation.y += delta * 0.6
	_float_offset = sin(float(Time.get_ticks_msec()) * 0.001 * FLOAT_SPEED + _time_offset) * _float_amount
	_layout_image()
	queue_redraw()


func _layout_image() -> void:
	if _image == null:
		return
	var lift: float = size.y * (0.16 if REALISTIC_STYLE else 0.12)
	_image.offset_top = _float_offset - lift * 0.35
	_image.offset_bottom = _float_offset - lift


func _draw() -> void:
	if REALISTIC_STYLE:
		_draw_showroom()
	else:
		_draw_projector()


## Üstten spot ışığı huzmesi + zemin ışığı + yüksekliğe göre değişen yumuşak gölge.
func _draw_showroom() -> void:
	var w: float = size.x
	var h: float = size.y
	var floor_y: float = h - h * 0.07
	# Spot ışığı: tavandaki küçük lamba → zemine doğru genişleyen sıcak huzme.
	var cone: PackedVector2Array = PackedVector2Array([
		Vector2(w * 0.44, 0.0), Vector2(w * 0.56, 0.0), Vector2(w * 0.90, floor_y), Vector2(w * 0.10, floor_y)])
	var warm: Color = Color(1.0, 0.95, 0.85)
	draw_polygon(cone, PackedColorArray([Color(warm, 0.16), Color(warm, 0.16), Color(warm, 0.02), Color(warm, 0.02)]))
	draw_line(Vector2(w * 0.43, 1.0), Vector2(w * 0.57, 1.0), Color(warm, 0.85), 2.0, true)
	# Zemin ışık havuzu (nadirlik renginde çok hafif) — dıştan içe katmanlı.
	for i: int in range(3):
		var k: float = 1.0 - float(i) * 0.28
		_draw_ellipse(Vector2(w * 0.5, floor_y), w * 0.40 * k, h * 0.06 * k, Color(accent_color, 0.05 + 0.04 * float(i)))
	# Gölge: parça yükseldikçe küçülür ve açılır.
	var height_norm: float = (_float_offset / maxf(_float_amount, 0.001)) * 0.5 + 0.5
	var shadow_scale: float = 1.0 - height_norm * 0.18
	for i: int in range(3):
		var k: float = (1.0 - float(i) * 0.3) * shadow_scale
		_draw_ellipse(Vector2(w * 0.5, floor_y), w * 0.24 * k, h * 0.035 * k, Color(0.0, 0.0, 0.0, (0.16 + 0.08 * float(i)) * (1.0 - height_norm * 0.35)))


## Hologram stili: projektör tabanı (elips) + yukarı doğru solan ışık huzmesi.
func _draw_projector() -> void:
	var w: float = size.x
	var h: float = size.y
	var base_center: Vector2 = Vector2(w * 0.5, h - h * 0.07)
	var pulse: float = 0.8 + 0.2 * sin(float(Time.get_ticks_msec()) * 0.004 + _time_offset)
	var beam: PackedVector2Array = PackedVector2Array([
		base_center + Vector2(-w * 0.18, 0.0), base_center + Vector2(w * 0.18, 0.0),
		Vector2(w * 0.86, h * 0.12), Vector2(w * 0.14, h * 0.12)])
	draw_colored_polygon(beam, Color(accent_color, 0.10 * pulse))
	_draw_ellipse(base_center, w * 0.26, h * 0.045, Color(accent_color, 0.22 * pulse))
	var ring: PackedVector2Array = PackedVector2Array()
	for i: int in range(25):
		var angle: float = TAU * float(i) / 24.0
		ring.append(base_center + Vector2(cos(angle) * w * 0.26, sin(angle) * h * 0.045))
	draw_polyline(ring, Color(accent_color, 0.75 * pulse), 1.5, true)


func _draw_ellipse(center: Vector2, rx: float, ry: float, color: Color) -> void:
	var points: PackedVector2Array = PackedVector2Array()
	for i: int in range(24):
		var angle: float = TAU * float(i) / 24.0
		points.append(center + Vector2(cos(angle) * rx, sin(angle) * ry))
	draw_colored_polygon(points, color)


# ==============================================================================
# CANLI MOD
# ==============================================================================
func _build_live_viewport() -> void:
	_viewport = SubViewport.new()
	_viewport.size = RENDER_SIZE
	_viewport.transparent_bg = true
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_viewport)
	var colors: Array[Color] = _get_livery()
	_pivot = _populate_scene(_viewport, part_type, tier, colors[0], colors[1])
	_image.texture = _viewport.get_texture()


# ==============================================================================
# STATİK MOD (önbellekli 3D fotoğraf)
# ==============================================================================
func _request_texture() -> void:
	var colors: Array[Color] = _get_livery()
	var key: String = "%d_%s_%s_%s" % [part_type, "t" if tier else "b", colors[0].to_html(false), colors[1].to_html(false)]
	if _cache.has(key):
		_image.texture = _cache[key]
		return
	if not _waiting.has(key):
		_waiting[key] = []
		_queue.append(key)
	(_waiting[key] as Array).append(weakref(_image))
	_process_queue()


## Aktif pilotun takım renkleri (Ayarlar'da takım renkleri kapalıysa AutoRace kırmızı / beyaz).
static func _get_livery() -> Array[Color]:
	var primary: Color = RaceGridData.PLAYER_PRIMARY
	var secondary: Color = RaceGridData.PLAYER_SECONDARY
	if REALISTIC_STYLE and GameState.use_driver_livery:
		var driver: Dictionary = GameState.get_active_driver_data()
		var p: Variant = driver.get("primary_color", primary)
		var s: Variant = driver.get("secondary_color", secondary)
		if p is Color:
			primary = p
		if s is Color:
			secondary = s
	return [primary, secondary]


static func _process_queue() -> void:
	if _busy or _queue.is_empty():
		return
	_busy = true
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	while not _queue.is_empty():
		var key: String = _queue.pop_front()
		var parts: PackedStringArray = key.split("_")
		var texture: Texture2D = await _render_once(tree, int(parts[0]), parts[1] == "t", Color.html(parts[2]), Color.html(parts[3]))
		if texture != null:
			_cache[key] = texture
		for ref: Variant in _waiting.get(key, []):
			var rect: TextureRect = (ref as WeakRef).get_ref() as TextureRect
			if rect != null and texture != null:
				rect.texture = texture
		_waiting.erase(key)
	_busy = false


static func _render_once(tree: SceneTree, p_part_type: int, p_tier: bool, primary: Color, secondary: Color) -> Texture2D:
	var viewport: SubViewport = SubViewport.new()
	viewport.size = RENDER_SIZE
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	tree.root.add_child(viewport)
	_populate_scene(viewport, p_part_type, p_tier, primary, secondary)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var texture: Texture2D = null
	var image: Image = viewport.get_texture().get_image()
	if image != null and not image.is_empty():
		texture = ImageTexture.create_from_image(image)
	viewport.queue_free()
	return texture


## Stüdyo ışıkları + kamera + parça modeli. Dönen: döndürülebilir pivot.
static func _populate_scene(viewport: SubViewport, p_part_type: int, p_tier: bool, primary: Color, secondary: Color) -> Node3D:
	var env_node: WorldEnvironment = WorldEnvironment.new()
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	if REALISTIC_STYLE:
		# Gerçekçi: daha düşük ortam ışığı (kontrast), sıcak gölgeli ana ışık, dolgu ve soğuk kenar ışığı.
		env.ambient_light_color = Color(0.42, 0.44, 0.5)
		env.ambient_light_energy = 0.55
	else:
		env.ambient_light_color = Color(0.55, 0.6, 0.7)
		env.ambient_light_energy = 0.9
	env_node.environment = env
	viewport.add_child(env_node)
	var key_light: DirectionalLight3D = DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-55.0, 25.0, 0.0)
	key_light.light_energy = 1.6 if REALISTIC_STYLE else 1.3
	key_light.light_color = Color(1.0, 0.96, 0.9) if REALISTIC_STYLE else Color.WHITE
	key_light.shadow_enabled = REALISTIC_STYLE
	viewport.add_child(key_light)
	var fill_light: DirectionalLight3D = DirectionalLight3D.new()
	fill_light.rotation_degrees = Vector3(-10.0, -70.0, 0.0)
	fill_light.light_energy = 0.4
	viewport.add_child(fill_light)
	var rim_light: DirectionalLight3D = DirectionalLight3D.new()
	rim_light.rotation_degrees = Vector3(-15.0, 200.0, 0.0)
	rim_light.light_energy = 1.1 if REALISTIC_STYLE else 0.9
	rim_light.light_color = Color(0.75, 0.85, 1.0) if REALISTIC_STYLE else Color(0.6, 0.85, 1.0)
	viewport.add_child(rim_light)

	var pivot: Node3D = Node3D.new()
	viewport.add_child(pivot)
	var model: Node3D = F1CarVisual.build_part_preview(p_part_type, primary, secondary, p_tier)
	pivot.add_child(model)
	# Modeli ortala.
	var bounds: AABB = AABB()
	var first: bool = true
	for child: Node in model.get_children():
		var instance: MeshInstance3D = child as MeshInstance3D
		if instance == null or instance.mesh == null:
			continue
		var box: AABB = instance.mesh.get_aabb()
		box.position += instance.position
		bounds = box if first else bounds.merge(box)
		first = false
	model.position = -bounds.get_center()
	pivot.rotation_degrees = Vector3(0.0, 35.0 if p_part_type != GameConstants.PartType.TIRE else 60.0, 0.0)

	var radius: float = maxf(bounds.size.length() * 0.5, 0.2)
	var camera: Camera3D = Camera3D.new()
	camera.fov = 30.0
	var distance: float = radius / sin(deg_to_rad(camera.fov * 0.5)) * 0.82
	camera.position = Vector3(0.0, distance * 0.42, distance * 0.92)
	viewport.add_child(camera)
	camera.look_at(Vector3.ZERO, Vector3.UP)
	camera.current = true
	return pivot


static func _get_shader() -> Shader:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = REAL_SHADER_CODE if REALISTIC_STYLE else HOLO_SHADER_CODE
	return _shader
