class_name SpeedFX
extends Node
## F1 AutoRace PC — Görsel hız hissi (ses-efekt dalı). Fizikten AYRI; yalnızca okur, yalnızca kamerayı etkiler.
##
## Okunan değerler (F1Car): current_speed, get_reference_top_speed_kmh(), surface (asfalt / kerb / çim),
## is_overtake_mode. Hız oranı = hız / referans azami hız.
##   1) FOV: oran arttıkça taban → azami FOV'a yumuşak (üstel yumuşatma) geçiş. Ani sıçrama yok.
##   2) Kenar efekti: oran ~%70'i geçince tam ekran shader (merkez temiz; kenarda radyal bulanıklık
##      ve/veya hız çizgileri). Yoğunluk hızla artar.
##   3) Kamera titreşimi: kerb'de kısa / hızlı, çimde düzensiz / güçlü, yüksek hızda asfaltta çok hafif.
##      Titreşim deterministik değildir ama YALNIZCA kamera konumunu etkiler (fizik / oyun mantığı değil).
## ChaseCamera.update_camera() her karede compute_camera(delta) çağırır (sıra: araç görseli → kamera).
##
## Stil (Ayarlar → Ekran → "Hız Efekti Görünümü"):
##   0 Çizgi + Bulanıklık, 1 Yalnızca Hız Çizgileri, 2 Yalnızca Kenar Bulanıklığı, 3 Sade (yalnızca FOV + titreşim)

const STYLE_NAMES: Array[String] = ["Çizgi + Bulanıklık", "Yalnızca Hız Çizgileri", "Yalnızca Kenar Bulanıklığı", "Sade (FOV + Titreşim)"]

# ------------------------------------------------------------------------------
# FOV
# ------------------------------------------------------------------------------
## Taban FOV (derece, Godot'ta DİKEY FOV). Eski sabit kameranın görünümü korunur.
@export var fov_base: float = 58.0
## Azami hızdaki FOV. (Dikey 72° ≈ 16:9'da yatay ~104°.)
@export var fov_max: float = 72.0
## Overtake / DRS modunda ek FOV.
@export var fov_overtake_bonus: float = 2.5
## FOV eğrisi üssü (>1: düşük hızda az, yüksek hızda belirgin artış).
@export var fov_curve: float = 1.35
## FOV yumuşatma hızı (1/sn). Küçük = daha yavaş, daha yumuşak.
@export var fov_smoothing: float = 2.2

# ------------------------------------------------------------------------------
# KENAR EFEKTİ (shader)
# ------------------------------------------------------------------------------
@export var style: int = 0
## Efektin başladığı ve tam yoğunluğa ulaştığı hız oranları.
@export_range(0.0, 1.0) var edge_start_ratio: float = 0.70
@export_range(0.0, 1.2) var edge_full_ratio: float = 1.0
## Azami yoğunluk (0..1) ve yoğunluk yumuşatma hızı.
@export_range(0.0, 1.0) var edge_max_intensity: float = 0.85
@export var edge_smoothing: float = 3.0
## Merkezde temiz kalan yarıçap ve efektin tam olduğu yarıçap (ekran yüksekliğine oranla).
@export var clear_radius: float = 0.34
@export var edge_radius: float = 0.92
## Radyal bulanıklığın uzunluğu (ekran oranı) ve hız çizgisi sıklığı / rengi.
@export var blur_length: float = 0.055
@export var line_density: float = 110.0
@export var line_color: Color = Color(1.0, 1.0, 1.0, 0.42)
## Görüş merkezi (ekran UV): çizgilerin kaçtığı nokta (araç önündeki yol).
@export var focus_point: Vector2 = Vector2(0.5, 0.42)
## Merkezin altındaki (oyuncu aracı) bölgede efektin ne kadar bastırılacağı (küçük = araç daha temiz).
@export var lower_squash: float = 0.45

# ------------------------------------------------------------------------------
# KAMERA TİTREŞİMİ
# ------------------------------------------------------------------------------
## Kerb: genlik (m), frekans (Hz) ve girişteki kısa darbenin büyüklüğü / süresi.
@export var kerb_shake_amp: float = 0.030
@export var kerb_shake_hz: float = 34.0
@export var kerb_hit_boost: float = 2.2
@export var kerb_hit_time: float = 0.22
## Çim: düzensiz, daha güçlü titreşim (genlik m, yön değiştirme sıklığı Hz).
@export var grass_shake_amp: float = 0.065
@export var grass_shake_rate: float = 13.0
## Asfalt yüksek hız: çok hafif titreşim (bu orandan sonra başlar).
@export var asphalt_shake_amp: float = 0.0045
@export var asphalt_shake_start_ratio: float = 0.65
## Titreşim seviyesinin değişim hızı (yumuşak giriş / çıkış).
@export var shake_fade: float = 14.0

var car: F1Car = null
var camera: ChaseCamera = null

var _layer: CanvasLayer = null
var _rect: ColorRect = null
var _material: ShaderMaterial = null
var _intensity: float = 0.0
var _flow: float = 0.0
var _time: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _last_surface: int = CarPhysics.Surface.ASPHALT
var _kerb_hit: float = 0.0
var _kerb_level: float = 0.0
var _grass_level: float = 0.0
var _asphalt_level: float = 0.0
var _grass_target: Vector2 = Vector2.ZERO
var _grass_offset: Vector2 = Vector2.ZERO
var _grass_timer: float = 0.0

## Test için son hesaplanan değerler.
var debug_state: Dictionary = {}


const SHADER_CODE: String = """
shader_type canvas_item;
// F1 AutoRace PC — hız efekti: merkez temiz, kenarlarda radyal bulanıklık + hız çizgileri.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform float blur_amount = 1.0;
uniform float lines_amount = 1.0;
uniform float clear_radius = 0.34;
uniform float edge_radius = 0.92;
uniform float blur_length = 0.055;
uniform float line_density = 110.0;
uniform float flow = 0.0;
uniform vec2 focus = vec2(0.5, 0.42);
uniform float lower_squash = 0.45;
uniform vec4 line_color : source_color = vec4(1.0, 1.0, 1.0, 0.42);

float hash(float n) { return fract(sin(n * 12.9898) * 43758.5453); }

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 d = uv - focus;
	float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	vec2 da = vec2(d.x * aspect, d.y);
	// Temiz bölge elips: aşağıda (oyuncu aracı) daha geniş → araç keskin kalır.
	vec2 dm = vec2(da.x, d.y > 0.0 ? d.y * lower_squash : d.y);
	float r = length(da);
	float mask = smoothstep(clear_radius, edge_radius, length(dm)) * intensity;
	vec3 col = texture(screen_tex, uv).rgb;
	if (blur_amount > 0.0 && mask > 0.002) {
		vec3 acc = col;
		for (int i = 1; i < 8; i++) {
			float t = float(i) / 7.0;
			acc += texture(screen_tex, uv - d * t * blur_length * mask * blur_amount * 4.0).rgb;
		}
		col = acc / 8.0;
	}
	if (lines_amount > 0.0 && mask > 0.002) {
		float ang = atan(da.y, da.x) / 6.2831853 + 0.5;
		float cell_f = ang * line_density;
		float cell = floor(cell_f);
		float h = hash(cell);
		float h2 = hash(cell + 31.7);
		// Hücre içinde ince çizgi (merkezde).
		float lane = 1.0 - smoothstep(0.0, 0.22 + 0.12 * h2, abs(fract(cell_f) - 0.5));
		// Dışa doğru akan çizgi parçası.
		float s = fract(r * (1.1 + h2 * 0.9) - flow * (0.9 + h * 0.8) + h * 7.0);
		float streak = smoothstep(0.0, 0.04, s) * (1.0 - smoothstep(0.10, 0.45, s));
		// Yoğunluk arttıkça daha çok hücrede çizgi.
		float on = step(1.0 - (0.25 + 0.45 * intensity), h);
		col = mix(col, line_color.rgb, lane * streak * on * mask * line_color.a * lines_amount);
	}
	COLOR = vec4(col, 1.0);
}
"""


func _ready() -> void:
	name = "SpeedFX"
	_rng.randomize()
	_build_overlay()


## parent_for_overlay boşsa kaplama bu düğümün altına kurulur (CanvasLayer -1: HUD'un altında, 3B'nin üstünde).
func setup(target_car: F1Car, target_camera: ChaseCamera, fx_style: int = 0) -> void:
	car = target_car
	camera = target_camera
	style = clampi(fx_style, 0, STYLE_NAMES.size() - 1)
	if camera != null:
		camera.speed_fx = self
	_apply_style()


func set_target(target_car: F1Car) -> void:
	car = target_car


func _build_overlay() -> void:
	_layer = CanvasLayer.new()
	_layer.name = "SpeedFXLayer"
	_layer.layer = -1
	add_child(_layer)
	_rect = ColorRect.new()
	_rect.name = "SpeedFXRect"
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader: Shader = Shader.new()
	shader.code = SHADER_CODE
	_material = ShaderMaterial.new()
	_material.shader = shader
	_rect.material = _material
	_rect.visible = false
	_layer.add_child(_rect)
	_apply_style()


func _apply_style() -> void:
	if _material == null:
		return
	var blur: float = 1.0 if style == 0 or style == 2 else 0.0
	var lines: float = 1.0 if style == 0 or style == 1 else 0.0
	_material.set_shader_parameter("blur_amount", blur)
	_material.set_shader_parameter("lines_amount", lines)
	_material.set_shader_parameter("clear_radius", clear_radius)
	_material.set_shader_parameter("edge_radius", edge_radius)
	_material.set_shader_parameter("blur_length", blur_length)
	_material.set_shader_parameter("line_density", line_density)
	_material.set_shader_parameter("line_color", line_color)
	_material.set_shader_parameter("focus", focus_point)
	_material.set_shader_parameter("lower_squash", lower_squash)


## Hız oranı (0..~1.1): hız / referans azami hız.
func get_speed_ratio() -> float:
	if car == null or not is_instance_valid(car):
		return 0.0
	return car.current_speed / maxf(car.get_reference_top_speed_kmh() / 3.6, 30.0)


## Kamera her karede çağırır. Dönen: {"fov": float, "shake": Vector2 (yatay, dikey; metre)}.
func compute_camera(delta: float, current_fov: float) -> Dictionary:
	var dt: float = minf(delta, 0.05)
	_time += dt
	var ratio: float = get_speed_ratio()

	# 1) FOV — üstel yumuşatma (kare hızından bağımsız, ani sıçrama yok).
	var t: float = pow(clampf(ratio, 0.0, 1.0), fov_curve)
	var target_fov: float = lerpf(fov_base, fov_max, t)
	if car != null and car.is_overtake_mode:
		target_fov += fov_overtake_bonus
	var fov: float = lerpf(current_fov, target_fov, 1.0 - exp(-fov_smoothing * dt))

	# 2) Kenar efekti yoğunluğu.
	var edge_t: float = clampf((ratio - edge_start_ratio) / maxf(edge_full_ratio - edge_start_ratio, 0.01), 0.0, 1.0)
	var edge_target: float = edge_t * edge_t * edge_max_intensity if style != 3 else 0.0
	_intensity = lerpf(_intensity, edge_target, 1.0 - exp(-edge_smoothing * dt))
	_flow += dt * (0.6 + ratio * 2.4)
	if _material != null:
		var overlay_on: bool = _intensity > 0.004
		if _rect.visible != overlay_on:
			_rect.visible = overlay_on
		if overlay_on:
			_material.set_shader_parameter("intensity", _intensity)
			_material.set_shader_parameter("flow", _flow)

	# 3) Titreşim.
	var shake: Vector2 = _compute_shake(dt, ratio)
	debug_state = {"ratio": ratio, "fov": fov, "target_fov": target_fov, "edge": _intensity, "shake": shake.length()}
	return {"fov": fov, "shake": shake}


func _compute_shake(dt: float, ratio: float) -> Vector2:
	if car == null or not is_instance_valid(car):
		return Vector2.ZERO
	var surface: int = car.surface
	var speed: float = car.current_speed
	var moving: bool = speed > 4.0
	if surface == CarPhysics.Surface.KERB and _last_surface != CarPhysics.Surface.KERB and moving:
		_kerb_hit = kerb_hit_time  # kerb'e giriş: kısa sert darbe
	_last_surface = surface
	_kerb_hit = maxf(_kerb_hit - dt, 0.0)

	var kerb_target: float = clampf(speed / 45.0, 0.35, 1.0) if surface == CarPhysics.Surface.KERB and moving else 0.0
	var grass_target: float = clampf(speed / 25.0, 0.5, 1.0) if surface == CarPhysics.Surface.GRASS and moving else 0.0
	var asphalt_target: float = smoothstep(asphalt_shake_start_ratio, 1.0, ratio) if surface == CarPhysics.Surface.ASPHALT else 0.0
	var k: float = 1.0 - exp(-shake_fade * dt)
	_kerb_level = lerpf(_kerb_level, kerb_target, k)
	_grass_level = lerpf(_grass_level, grass_target, k)
	_asphalt_level = lerpf(_asphalt_level, asphalt_target, k * 0.5)

	var out: Vector2 = Vector2.ZERO
	# Kerb: kısa ve hızlı, ağırlıkla dikey (bordür dişleri).
	if _kerb_level > 0.001:
		var boost: float = 1.0 + (kerb_hit_boost - 1.0) * (_kerb_hit / maxf(kerb_hit_time, 0.001))
		var a: float = kerb_shake_amp * _kerb_level * boost
		out += Vector2(sin(_time * TAU * kerb_shake_hz * 0.73) * 0.35, sin(_time * TAU * kerb_shake_hz)) * a
	# Çim: düzensiz, güçlü; rastgele hedefe kayan ofset + ara sıra tümsek.
	if _grass_level > 0.001:
		_grass_timer -= dt
		if _grass_timer <= 0.0:
			_grass_timer = 1.0 / maxf(grass_shake_rate * _rng.randf_range(0.6, 1.4), 0.1)
			_grass_target = Vector2(_rng.randf_range(-0.8, 0.8), _rng.randf_range(-1.0, 1.0))
			if _rng.randf() < 0.12:
				_grass_target.y *= 2.2  # tümsek
		_grass_offset = _grass_offset.lerp(_grass_target, 1.0 - exp(-38.0 * dt))
		out += _grass_offset * grass_shake_amp * _grass_level
	# Asfalt, yüksek hız: çok hafif titreşim.
	if _asphalt_level > 0.001:
		out += Vector2(sin(_time * 53.0) * 0.4 + sin(_time * 31.0) * 0.3, sin(_time * 71.0) * 0.6 + sin(_time * 43.0) * 0.4) * asphalt_shake_amp * _asphalt_level
	return out


## Efekt yoğunluğu (test için).
func get_edge_intensity() -> float:
	return _intensity
