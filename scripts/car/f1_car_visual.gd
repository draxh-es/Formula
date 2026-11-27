class_name F1CarVisual
extends Node3D
## F1 AutoRace PC — Detaylı prosedürel 3D F1 aracı (harici model / doku YOK).
##
## Gerçek F1 oranları: uzunluk ~5.1 m (ön kanat ucu → arka kanat), genişlik 2.0 m, dingil mesafesi 3.6 m,
## dar ön (0.34 m) / geniş arka (0.44 m) lastikler, Ø 0.72 m. Yerel uzay: -Z ileri, +Z geri, +X sağ, +Y yukarı.
## Orijin zemindedir: 4 lastiğin alt noktası Y = 0.0 düzlemine oturur.
##
## Hiyerarşi:
##   self
##   ├─ chassis_root (gövde yatışı / burun dalışı / bordür titreşimi)
##   │   ├─ burun, monokok, undercut sidepod'lar, coke-bottle motor kapağı, airbox, köpekbalığı yüzgeci, T-cam,
##   │   │  kokpit, kask + vizör, 3 kollu Halo, aynalar, ERS vurgu şeritleri
##   │   ├─ front_wing_root (ana plaka + 2 flap + endplate + diveplane + pylon)
##   │   ├─ rear_wing_root  (kuğu boynu + beam wing + ana plaka + endplate + drs_flap_pivot)
##   │   ├─ floor_root      (taban + fence + difüzör + kaza yapısı + yağmur/ERS LED + egzoz)
##   │   └─ effects_root    (titanyum kıvılcımları)
##   ├─ suspension_root (çift salıncak kolları + direksiyon rotları + push-rod)
##   └─ wheels_root     (front_left_pivot / front_right_pivot / rear pivotlar → spinner + sabit fren diski)
##
## Performans (22 araç / 60+ FPS): parçalar malzeme grubuna göre tek ArrayMesh'te birleştirilir, tüm araçlar
## aynı mesh'leri ve ortak statik malzemeleri paylaşır; küçük detaylar uzakta çizilmez (visibility_range).

const WHEEL_RADIUS: float = 0.36
const FRONT_AXLE_Z: float = -1.75
const REAR_AXLE_Z: float = 1.85
const FRONT_TRACK_X: float = 0.80
const REAR_TRACK_X: float = 0.78
const FRONT_TIRE_WIDTH: float = 0.34
const REAR_TIRE_WIDTH: float = 0.44
const MAX_STEER_ANGLE: float = 0.22
## DRS: kapalıyken dik açı, açıkken ~24° yukarı yatar.
const DRS_CLOSED_ANGLE: float = -30.0
const DRS_OPEN_ANGLE: float = -6.0
const DRS_SPEED: float = 7.0
const MAX_ROLL: float = 0.028
const SPARK_SPEED_MPS: float = 73.0
const DETAIL_VISIBILITY_RANGE: float = 95.0
const TIER_LEVEL: int = 5

const COLOR_CARBON: Color = Color(0.075, 0.08, 0.09)
const COLOR_RUBBER: Color = Color(0.06, 0.06, 0.065)
const COLOR_RIM: Color = Color(0.14, 0.15, 0.17)
const COLOR_RAIN_LIGHT_OFF: Color = Color(0.22, 0.03, 0.03)
const COLOR_RAIN_LIGHT_ON: Color = Color(1.0, 0.08, 0.05)
const COLOR_BRAKE_COLD: Color = Color(0.16, 0.15, 0.15)
const COLOR_BRAKE_HOT: Color = Color(1.0, 0.36, 0.08)

# ---- Paylaşılan statik kaynaklar ----
static var _mesh_cache: Dictionary = {}
static var mat_carbon: StandardMaterial3D = null
static var mat_rubber: StandardMaterial3D = null
static var mat_rim: StandardMaterial3D = null
static var mat_rim_premium: StandardMaterial3D = null
static var mat_visor: StandardMaterial3D = null
static var mat_titanium: StandardMaterial3D = null
static var mat_gold_accent: StandardMaterial3D = null
static var _spark_process: ParticleProcessMaterial = null
static var _spark_mesh: BoxMesh = null

# ---- Araca özel malzemeler ----
var mat_primary: StandardMaterial3D = StandardMaterial3D.new()
var mat_secondary: StandardMaterial3D = StandardMaterial3D.new()
var mat_helmet: StandardMaterial3D = StandardMaterial3D.new()
var mat_tire_ring: StandardMaterial3D = StandardMaterial3D.new()
var mat_brake_disc: StandardMaterial3D = StandardMaterial3D.new()
var mat_rain_light: StandardMaterial3D = StandardMaterial3D.new()
var mat_ers: StandardMaterial3D = StandardMaterial3D.new()
## Görsel paket 3: desen (pattern) vurgu rengi.
var mat_accent: StandardMaterial3D = StandardMaterial3D.new()

# ---- Hiyerarşi ----
var chassis_root: Node3D
var front_wing_root: Node3D
var rear_wing_root: Node3D
var floor_root: Node3D
var wheels_root: Node3D
var suspension_root: Node3D
var effects_root: Node3D
var drs_flap_pivot: Node3D
var front_left_pivot: Node3D
var front_right_pivot: Node3D

var _wheel_spinners: Array[Node3D] = []
var _rim_instances: Array[MeshInstance3D] = []
var _front_wing_tip_left: MeshInstance3D
var _mirror_left: MeshInstance3D
var _tcam: MeshInstance3D
var _fw_tier: MeshInstance3D
var _fw_edge: MeshInstance3D
var _rw_tier: MeshInstance3D
var _rw_edge: MeshInstance3D
var _chassis_tier: MeshInstance3D
var _ers_strips: Array[MeshInstance3D] = []
var _design_instances: Array[MeshInstance3D] = []
var _halo: MeshInstance3D
var _pattern_mesh: MeshInstance3D
var _sparks: GPUParticles3D

var _wheel_angle: float = 0.0
var _steer_visual: float = 0.0
var _drs_blend: float = 0.0
var _pitch: float = 0.0
var _roll: float = 0.0
var _last_speed: float = 0.0
var _time: float = 0.0
var _kerb_vibration: float = 0.0
var _rain_light_state: int = -1
var _ers_state: int = -1
var _brake_heat: float = 0.0
var _brake_temp_external: float = 0.0
var _brake_shown: float = -1.0
var _sparks_enabled: bool = false
var _spark_burst_timer: float = 0.0
var _pit_limiter: bool = false
var _drs_locked: bool = false
var _fw_damage: float = 0.0
var _rw_damage: float = 0.0
var _chassis_damage: float = 0.0


func _init() -> void:
	_ensure_shared_resources()
	_setup_materials()
	_build()


# ==============================================================================
# GENEL API (geriye dönük uyumlu)
# ==============================================================================
func set_livery(primary_color: Color, secondary_color: Color, helmet_color: Color) -> void:
	mat_primary.albedo_color = primary_color
	mat_secondary.albedo_color = secondary_color
	mat_helmet.albedo_color = helmet_color


# ==============================================================================
# GÖRSEL PAKET 3 — TASARIM SEÇENEKLERİ (saf görsel, performansa etkisi yok)
# ==============================================================================
## Tasarıma bağlı mesh tabanları → kullandıkları etiket harfleri.
## n burun, s sidepod, e motor kapağı, f ön kanat, r arka kanat, w jant, p desen.
const DESIGN_LETTERS: Dictionary = {
	"chassis_primary": "nse", "chassis_secondary": "nse", "chassis_carbon": "nse", "chassis_dark": "s",
	"fw_carbon": "f", "fw_flap_secondary": "f", "fw_tip_left": "f",
	"rw_carbon": "r", "rw_primary": "r", "drs_flap": "r",
	"pattern": "pnse",
}
const DESIGN_KEY_LETTERS: Dictionary = {
	"n": "nose", "s": "sidepod", "e": "engine_cover", "f": "front_wing", "r": "rear_wing", "w": "wheel_cover", "p": "pattern",
}

var design: Dictionary = CarDesignDatabase.default_design()


## Tasarımı uygular: ilgili mesh'ler etiketli paylaşımlı mesh'lerle değişir, Halo malzemesi ve desen güncellenir.
func set_design(value: Dictionary) -> void:
	design = CarDesignDatabase.sanitize(value)
	for instance: MeshInstance3D in _design_instances:
		var base: String = String(instance.get_meta("design_base", instance.name))
		var letters: String = String(instance.get_meta("design_letters", ""))
		instance.mesh = _get_cached_mesh(base + "@" + design_tag(design, letters))
	match int(design.get("halo", 0)):
		1:
			_halo.material_override = mat_primary
		2:
			_halo.material_override = mat_titanium
		_:
			_halo.material_override = mat_carbon
	_pattern_mesh.visible = int(design.get("pattern", 0)) > 0


## Ana / ikincil / vurgu (desen) / kask renkleri.
func set_design_colors(primary_color: Color, secondary_color: Color, accent_color: Color, helmet_color: Color) -> void:
	set_livery(primary_color, secondary_color, helmet_color)
	mat_accent.albedo_color = accent_color


## "n1s2e0" biçiminde etiket (yalnızca verilen harfler).
static func design_tag(design_value: Dictionary, letters: String) -> String:
	var tag: String = ""
	for i: int in range(letters.length()):
		var letter: String = letters[i]
		tag += "%s%d" % [letter, int(design_value.get(String(DESIGN_KEY_LETTERS.get(letter, "")), 0))]
	return tag


## "n1s2e0" → {"n": 1, "s": 2, "e": 0}
static func _parse_tag(tag: String) -> Dictionary:
	var result: Dictionary = {}
	var i: int = 0
	while i < tag.length():
		var letter: String = tag[i]
		i += 1
		var digits: String = ""
		while i < tag.length() and tag[i] >= "0" and tag[i] <= "9":
			digits += tag[i]
			i += 1
		if not digits.is_empty():
			result[letter] = digits.to_int()
	return result


## Lastik yanak şeridi (Yumuşak kırmızı / Orta sarı / Sert beyaz; ileride Inter yeşil / Wet mavi).
func set_tire_compound_color(color: Color) -> void:
	mat_tire_ring.albedo_color = color
	mat_tire_ring.emission = color
	mat_tire_ring.emission_energy_multiplier = 0.15


## Bordür titreşimi (0..1). F1Car tarafından ayarlanır.
func set_kerb_vibration(amount: float) -> void:
	_kerb_vibration = clampf(amount, 0.0, 1.0)


## Pit limitörü: arka LED yanıp söner.
func set_pit_limiter_active(active: bool) -> void:
	_pit_limiter = active


## 0.0 soğuk → 1.0 aşırı ısınmış fren diski (dış kaynaklı taban değer; frenleme ısısı üstüne eklenir).
func set_brake_temperature(temp_norm: float) -> void:
	_brake_temp_external = clampf(temp_norm, 0.0, 1.0)


## Kıvılcımlar: oyuncu aracında tam, AI'da kapalı (22 araçta FPS korunur).
func set_sparks_enabled(enabled: bool) -> void:
	_sparks_enabled = enabled
	if _sparks != null:
		_sparks.visible = enabled
		if not enabled:
			_sparks.emitting = false


## Bölgesel hasar (0..1). > 0.35: ön kanat yamulur ve sol uç plakası kopar; arka kanat eğilir ve DRS kilitlenir;
## gövdede sol ayna (> 0.35) ve T-cam (> 0.7) kopar. 0.0 = tamir edilmiş.
func set_part_damage(front_wing_dmg: float, rear_wing_dmg: float, chassis_dmg: float) -> void:
	_fw_damage = clampf(front_wing_dmg, 0.0, 1.0)
	_rw_damage = clampf(rear_wing_dmg, 0.0, 1.0)
	_chassis_damage = clampf(chassis_dmg, 0.0, 1.0)
	var fw_broken: bool = _fw_damage > 0.35
	front_wing_root.rotation_degrees = Vector3(-2.5 * _fw_damage, 0.0, 4.0 * _fw_damage) if fw_broken else Vector3.ZERO
	front_wing_root.position = Vector3(0.0, -0.03 * _fw_damage, 0.0) if fw_broken else Vector3.ZERO
	_front_wing_tip_left.visible = not fw_broken
	var rw_broken: bool = _rw_damage > 0.35
	rear_wing_root.rotation_degrees = Vector3(0.0, 0.0, -3.5 * _rw_damage) if rw_broken else Vector3.ZERO
	_drs_locked = rw_broken
	_mirror_left.visible = _chassis_damage <= 0.35
	_tcam.visible = _chassis_damage <= 0.7


## Takılı parçaların seviye / nadirliğine göre abartısız aero detayları (Seviye 5+ veya Epik+).
## Efsanevi parçalarda vurgu kenarları altın tonunda.
func apply_part_visual_tiers(equipped_parts: Dictionary) -> void:
	var front: Dictionary = _part_of(equipped_parts, GameConstants.PartType.FRONT_WING)
	var rear: Dictionary = _part_of(equipped_parts, GameConstants.PartType.REAR_WING)
	var ers: Dictionary = _part_of(equipped_parts, GameConstants.PartType.ERS)
	var tire: Dictionary = _part_of(equipped_parts, GameConstants.PartType.TIRE)
	var chassis: Dictionary = _part_of(equipped_parts, GameConstants.PartType.CHASSIS)
	_fw_tier.visible = _is_tier(front)
	_fw_edge.visible = _is_tier(front)
	_fw_edge.material_override = _accent_for(front)
	_rw_tier.visible = _is_tier(rear)
	_rw_edge.visible = _is_tier(rear)
	_rw_edge.material_override = _accent_for(rear)
	_chassis_tier.visible = _is_tier(chassis)
	_chassis_tier.material_override = _accent_for(chassis)
	for strip: MeshInstance3D in _ers_strips:
		strip.visible = _is_tier(ers)
	var rim: StandardMaterial3D = mat_rim_premium if _is_tier(tire) else mat_rim
	if int(tire.get("rarity", 0)) >= GameConstants.Rarity.LEGENDARY:
		rim = mat_gold_accent
	for instance: MeshInstance3D in _rim_instances:
		instance.material_override = rim


## is_overtake_active: DRS + ERS • is_on_kerb: kıvılcım ve titreşim.
func update_visuals(delta: float, speed_mps: float, steer_input: float, is_braking: bool, is_overtake_active: bool = false, is_card_boosting: bool = false, is_on_kerb: bool = false) -> void:
	_time += delta
	var dt_blend: float = clampf(delta * 8.0, 0.0, 1.0)

	# Tekerlek dönüşü (ileri hareket → X ekseni etrafında negatif dönüş) ve ön teker direksiyonu.
	_wheel_angle = fmod(_wheel_angle + speed_mps / WHEEL_RADIUS * delta, TAU)
	for spinner: Node3D in _wheel_spinners:
		spinner.rotation.x = -_wheel_angle
	_steer_visual = lerpf(_steer_visual, clampf(steer_input, -1.0, 1.0) * MAX_STEER_ANGLE, clampf(delta * 12.0, 0.0, 1.0))
	front_left_pivot.rotation.y = -_steer_visual
	front_right_pivot.rotation.y = -_steer_visual

	# Gövde: virajda dışa doğru hafif yatış, frende burun dalışı, hızlanmada arka çökme, bordürde titreşim.
	var speed_factor: float = clampf(speed_mps / 70.0, 0.0, 1.0)
	_roll = lerpf(_roll, clampf(steer_input, -1.0, 1.0) * MAX_ROLL * speed_factor, dt_blend)
	var accel: float = (speed_mps - _last_speed) / maxf(delta, 0.001)
	_last_speed = speed_mps
	var target_pitch: float = 0.0
	if is_braking:
		target_pitch = -0.014
	elif accel > 2.0 and speed_mps > 3.0:
		target_pitch = 0.006
	_pitch = lerpf(_pitch, target_pitch, dt_blend)
	chassis_root.rotation = Vector3(_pitch, 0.0, _roll)
	chassis_root.position.y = sin(_time * 58.0) * 0.012 * _kerb_vibration

	# DRS kanatçığı (hasarlı arka kanatta kilitli kalır).
	_drs_blend = move_toward(_drs_blend, 1.0 if is_overtake_active and not _drs_locked else 0.0, DRS_SPEED * delta)
	drs_flap_pivot.rotation_degrees.x = lerpf(DRS_CLOSED_ANGLE, DRS_OPEN_ANGLE, _drs_blend)

	# Fren diski ısısı: frenlemede hızla ısınır, düzlükte soğur.
	if is_braking and speed_mps > 15.0:
		_brake_heat = minf(_brake_heat + delta * 1.6, 1.0)
	else:
		_brake_heat = maxf(_brake_heat - delta * 0.45, 0.0)
	_apply_brake_glow(maxf(_brake_heat, _brake_temp_external))

	# Arka LED: frende sabit; DRS / ERS / kart boost / pit limitöründe yanıp söner.
	var energy_active: bool = is_overtake_active or is_card_boosting
	var light_state: int = 0
	if energy_active or _pit_limiter:
		light_state = 2 if fmod(_time, 0.24) < 0.12 else 0
	elif is_braking:
		light_state = 1
	_set_rain_light(light_state)
	_set_ers_glow(1 if energy_active else 0)

	# Titanyum kıvılcımları: yüksek hızda veya hızlıca bordüre çıkınca kısa patlamalar.
	if _sparks_enabled and _sparks != null:
		var trigger: bool = speed_mps > SPARK_SPEED_MPS or (is_on_kerb and speed_mps > 45.0)
		_spark_burst_timer -= delta
		if trigger and _spark_burst_timer <= 0.0:
			_spark_burst_timer = randf_range(0.25, 0.9)
			_sparks.restart()
			_sparks.emitting = true


# ==============================================================================
# İNŞA
# ==============================================================================
func _setup_materials() -> void:
	mat_primary.albedo_color = Color(0.88, 0.02, 0.0)
	mat_primary.metallic = 0.35
	mat_primary.roughness = 0.22
	mat_primary.clearcoat_enabled = true
	mat_primary.clearcoat = 0.85
	mat_primary.clearcoat_roughness = 0.15
	mat_secondary.albedo_color = Color(0.95, 0.95, 0.97)
	mat_secondary.metallic = 0.25
	mat_secondary.roughness = 0.28
	mat_helmet.albedo_color = Color(1.0, 0.85, 0.1)
	mat_helmet.metallic = 0.3
	mat_helmet.roughness = 0.2
	mat_helmet.clearcoat_enabled = true
	mat_helmet.clearcoat = 0.7
	mat_tire_ring.albedo_color = Color(1.0, 0.82, 0.1)
	mat_tire_ring.roughness = 0.45
	mat_tire_ring.emission_enabled = true
	mat_tire_ring.emission = Color(1.0, 0.82, 0.1)
	mat_tire_ring.emission_energy_multiplier = 0.15
	mat_brake_disc.albedo_color = COLOR_BRAKE_COLD
	mat_brake_disc.metallic = 0.4
	mat_brake_disc.roughness = 0.5
	mat_brake_disc.emission = COLOR_BRAKE_HOT
	mat_rain_light.albedo_color = COLOR_RAIN_LIGHT_OFF
	mat_rain_light.emission = Color(1.0, 0.05, 0.03)
	mat_ers.albedo_color = Color(0.08, 0.10, 0.14)
	mat_ers.metallic = 0.5
	mat_ers.roughness = 0.3
	mat_ers.emission_enabled = true
	mat_ers.emission = Color(0.3, 0.65, 1.0)
	mat_ers.emission_energy_multiplier = 0.35
	mat_accent.albedo_color = Color(1.0, 0.82, 0.1)
	mat_accent.metallic = 0.3
	mat_accent.roughness = 0.25
	mat_accent.clearcoat_enabled = true
	mat_accent.clearcoat = 0.8


func _build() -> void:
	chassis_root = _make_root(self, "chassis_root")
	front_wing_root = _make_root(chassis_root, "front_wing_root")
	rear_wing_root = _make_root(chassis_root, "rear_wing_root")
	floor_root = _make_root(chassis_root, "floor_root")
	effects_root = _make_root(chassis_root, "effects_root")
	suspension_root = _make_root(self, "suspension_root")
	wheels_root = _make_root(self, "wheels_root")

	# --- Gövde ---
	_add(chassis_root, "chassis_primary", mat_primary, true)
	_add(chassis_root, "chassis_secondary", mat_secondary, false)
	_add(chassis_root, "chassis_carbon", mat_carbon, true)
	_add(chassis_root, "chassis_dark", mat_visor, false)
	_halo = _add(chassis_root, "halo", mat_carbon, true)
	_pattern_mesh = _add(chassis_root, "pattern", mat_accent, false)
	_pattern_mesh.visible = false
	_add(chassis_root, "helmet", mat_helmet, false)
	_mirror_left = _add(chassis_root, "mirror_left", mat_carbon, false, true)
	_tcam = _add(chassis_root, "tcam", mat_secondary, false, true)
	_chassis_tier = _add(chassis_root, "chassis_tier", mat_titanium, false, true)
	_ers_strips.append(_add(chassis_root, "ers_strip_engine", mat_ers, false, true))

	# --- Ön kanat ---
	_add(front_wing_root, "fw_carbon", mat_carbon, true)
	_add(front_wing_root, "fw_flap_secondary", mat_secondary, false)
	_front_wing_tip_left = _add(front_wing_root, "fw_tip_left", mat_carbon, false)
	_fw_tier = _add(front_wing_root, "fw_tier", mat_carbon, false, true)
	_fw_edge = _add(front_wing_root, "fw_edge", mat_titanium, false, true)

	# --- Arka kanat + DRS ---
	_add(rear_wing_root, "rw_carbon", mat_carbon, true)
	_add(rear_wing_root, "rw_primary", mat_primary, false)
	_rw_tier = _add(rear_wing_root, "rw_tier", mat_carbon, false, true)
	_rw_edge = _add(rear_wing_root, "rw_edge", mat_titanium, false, true)
	drs_flap_pivot = Node3D.new()
	drs_flap_pivot.name = "drs_flap_pivot"
	drs_flap_pivot.position = Vector3(0.0, 1.05, 2.47)
	drs_flap_pivot.rotation_degrees.x = DRS_CLOSED_ANGLE
	rear_wing_root.add_child(drs_flap_pivot)
	_add(drs_flap_pivot, "drs_flap", mat_secondary, false)

	# --- Taban / difüzör / arka LED / egzoz ---
	_add(floor_root, "floor_carbon", mat_carbon, true)
	_add(floor_root, "floor_primary", mat_primary, false)
	_add(floor_root, "rain_light", mat_rain_light, false)
	_add(floor_root, "exhaust", mat_titanium, false)
	_add(floor_root, "ers_glow", mat_ers, false)
	_ers_strips.append(_add(floor_root, "ers_strip_diffuser", mat_ers, false, true))

	# --- Süspansiyon ---
	_add(suspension_root, "suspension", mat_carbon, false, true)

	# --- Tekerlekler: pivot (direksiyon) → spinner (dönüş) + sabit fren diski ---
	var layout: Array[Dictionary] = [
		{"x": -FRONT_TRACK_X, "z": FRONT_AXLE_Z, "front": true, "side": "L", "name": "front_left_pivot"},
		{"x": FRONT_TRACK_X, "z": FRONT_AXLE_Z, "front": true, "side": "R", "name": "front_right_pivot"},
		{"x": -REAR_TRACK_X, "z": REAR_AXLE_Z, "front": false, "side": "L", "name": "rear_left_pivot"},
		{"x": REAR_TRACK_X, "z": REAR_AXLE_Z, "front": false, "side": "R", "name": "rear_right_pivot"},
	]
	for wheel: Dictionary in layout:
		var axle: String = "front" if bool(wheel["front"]) else "rear"
		var side: String = String(wheel["side"])
		var pivot: Node3D = Node3D.new()
		pivot.name = String(wheel["name"])
		pivot.position = Vector3(float(wheel["x"]), WHEEL_RADIUS, float(wheel["z"]))
		wheels_root.add_child(pivot)
		var spinner: Node3D = Node3D.new()
		spinner.name = "spinner"
		pivot.add_child(spinner)
		_add(spinner, "tire_" + axle, mat_rubber, true)
		_add(spinner, "ring_" + axle, mat_tire_ring, false)
		_rim_instances.append(_add(spinner, "rim_%s_%s" % [axle, side], mat_rim, false))
		_add(pivot, "brake_%s_%s" % [axle, side], mat_brake_disc, false, true)
		_wheel_spinners.append(spinner)
		if bool(wheel["front"]):
			if side == "L":
				front_left_pivot = pivot
			else:
				front_right_pivot = pivot

	_build_sparks()
	# Başlangıçta tier detayları gizli (apply_part_visual_tiers açar).
	apply_part_visual_tiers({})


func _make_root(parent: Node3D, root_name: String) -> Node3D:
	var node: Node3D = Node3D.new()
	node.name = root_name
	parent.add_child(node)
	return node


func _add(parent: Node3D, key: String, material: Material, cast_shadow: bool, detail: bool = false) -> MeshInstance3D:
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.name = key
	instance.mesh = _get_cached_mesh(key)
	# Görsel paket 3: tasarıma bağlı parçalar set_design ile etiketli mesh alır.
	var letters: String = String(DESIGN_LETTERS.get(key, "w" if key.begins_with("rim_") else ""))
	if not letters.is_empty():
		instance.set_meta("design_base", key)
		instance.set_meta("design_letters", letters)
		_design_instances.append(instance)
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if detail:
		instance.visibility_range_end = DETAIL_VISIBILITY_RANGE
	parent.add_child(instance)
	return instance


func _build_sparks() -> void:
	_sparks = GPUParticles3D.new()
	_sparks.name = "titanium_sparks"
	_sparks.amount = 28
	_sparks.lifetime = 0.32
	_sparks.one_shot = true
	_sparks.explosiveness = 0.55
	_sparks.local_coords = false
	_sparks.emitting = false
	_sparks.process_material = _spark_process
	_sparks.draw_pass_1 = _spark_mesh
	_sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sparks.position = Vector3(0.0, 0.03, 1.55)
	_sparks.visibility_aabb = AABB(Vector3(-3.0, -1.0, -3.0), Vector3(6.0, 3.0, 9.0))
	_sparks.visible = false
	effects_root.add_child(_sparks)


static func _part_of(parts: Dictionary, part_type: int) -> Dictionary:
	var value: Variant = parts.get(part_type, parts.get(str(part_type), {}))
	return value if value is Dictionary else {}


## Parça Seviye 5+ veya Epik+ mı (garaj hologramı ve araç detayları aynı kuralı kullanır).
static func is_part_tier(part: Dictionary) -> bool:
	return _is_tier(part)


static func _is_tier(part: Dictionary) -> bool:
	if part.is_empty():
		return false
	return int(part.get("level", 1)) >= TIER_LEVEL or int(part.get("rarity", 0)) >= GameConstants.Rarity.EPIC


static func _accent_for(part: Dictionary) -> StandardMaterial3D:
	return mat_gold_accent if int(part.get("rarity", 0)) >= GameConstants.Rarity.LEGENDARY else mat_titanium


func _apply_brake_glow(temp: float) -> void:
	if absf(temp - _brake_shown) < 0.03:
		return
	_brake_shown = temp
	mat_brake_disc.albedo_color = COLOR_BRAKE_COLD.lerp(Color(0.55, 0.18, 0.06), temp)
	mat_brake_disc.emission_enabled = temp > 0.08
	mat_brake_disc.emission_energy_multiplier = temp * temp * 3.2


func _set_rain_light(state: int) -> void:
	if state == _rain_light_state:
		return
	_rain_light_state = state
	match state:
		0:
			mat_rain_light.albedo_color = COLOR_RAIN_LIGHT_OFF
			mat_rain_light.emission_enabled = false
		1:
			mat_rain_light.albedo_color = COLOR_RAIN_LIGHT_ON
			mat_rain_light.emission_enabled = true
			mat_rain_light.emission_energy_multiplier = 2.5
		_:
			mat_rain_light.albedo_color = COLOR_RAIN_LIGHT_ON
			mat_rain_light.emission_enabled = true
			mat_rain_light.emission_energy_multiplier = 4.0


func _set_ers_glow(state: int) -> void:
	if state == _ers_state:
		return
	_ers_state = state
	mat_ers.emission_energy_multiplier = 2.2 if state == 1 else 0.35


# ==============================================================================
# GARAJ HOLOGRAMI — tek parça önizleme modeli (Aşama 16 görsel paket)
# ==============================================================================
## Parça türünün 3D modelini (aynı paylaşımlı mesh'lerle) ayrı bir düğüm olarak üretir.
## primary / secondary: hologram veya livery renkleri.
static func build_part_preview(part_type: int, primary: Color, secondary: Color, accent_tier: bool = false) -> Node3D:
	_ensure_shared_resources()
	var root: Node3D = Node3D.new()
	root.name = "PartPreview"
	var prim: StandardMaterial3D = StandardMaterial3D.new()
	prim.albedo_color = primary
	prim.metallic = 0.4
	prim.roughness = 0.22
	prim.clearcoat_enabled = true
	prim.clearcoat = 0.8
	var sec: StandardMaterial3D = StandardMaterial3D.new()
	sec.albedo_color = secondary
	sec.metallic = 0.3
	sec.roughness = 0.28
	var ring: StandardMaterial3D = StandardMaterial3D.new()
	ring.albedo_color = Color(1.0, 0.82, 0.1)
	ring.emission_enabled = true
	ring.emission = Color(1.0, 0.82, 0.1)
	ring.emission_energy_multiplier = 0.3
	var ers: StandardMaterial3D = StandardMaterial3D.new()
	ers.albedo_color = Color(0.08, 0.1, 0.14)
	ers.emission_enabled = true
	ers.emission = Color(0.3, 0.65, 1.0)
	ers.emission_energy_multiplier = 2.0
	var pieces: Array = []   # [mesh_key, material, offset]
	match part_type:
		GameConstants.PartType.TIRE:
			pieces = [["tire_rear", mat_rubber, Vector3.ZERO], ["ring_rear", ring, Vector3.ZERO], ["rim_rear_R", mat_rim_premium if accent_tier else mat_rim, Vector3.ZERO],
				["brake_rear_R", mat_titanium, Vector3.ZERO]]
		GameConstants.PartType.FRONT_WING:
			pieces = [["fw_carbon", mat_carbon, Vector3(0, 0, 2.48)], ["fw_flap_secondary", sec, Vector3(0, 0, 2.48)], ["fw_tip_left", mat_carbon, Vector3(0, 0, 2.48)]]
			if accent_tier:
				pieces.append(["fw_tier", mat_carbon, Vector3(0, 0, 2.48)])
				pieces.append(["fw_edge", mat_titanium, Vector3(0, 0, 2.48)])
		GameConstants.PartType.REAR_WING:
			pieces = [["rw_carbon", mat_carbon, Vector3(0, -0.55, -2.3)], ["rw_primary", prim, Vector3(0, -0.55, -2.3)], ["drs_flap_static", sec, Vector3(0, -0.55, -2.3)]]
			if accent_tier:
				pieces.append(["rw_tier", mat_carbon, Vector3(0, -0.55, -2.3)])
				pieces.append(["rw_edge", mat_titanium, Vector3(0, -0.55, -2.3)])
		GameConstants.PartType.ENGINE:
			pieces = [["engine_block", mat_titanium, Vector3.ZERO], ["engine_carbon", mat_carbon, Vector3.ZERO], ["exhaust", mat_titanium, Vector3(0, -0.4, -1.9)]]
		GameConstants.PartType.CHASSIS:
			pieces = [["chassis_primary", prim, Vector3(0, -0.4, 0.3)], ["chassis_secondary", sec, Vector3(0, -0.4, 0.3)], ["chassis_carbon", mat_carbon, Vector3(0, -0.4, 0.3)],
				["chassis_dark", mat_visor, Vector3(0, -0.4, 0.3)], ["floor_carbon", mat_carbon, Vector3(0, -0.4, 0.3)]]
			if accent_tier:
				pieces.append(["chassis_tier", mat_titanium, Vector3(0, -0.4, 0.3)])
		GameConstants.PartType.ERS:
			pieces = [["ers_battery", mat_carbon, Vector3.ZERO], ["ers_cells", ers, Vector3.ZERO]]
	for piece: Array in pieces:
		var instance: MeshInstance3D = MeshInstance3D.new()
		instance.mesh = _get_cached_mesh(String(piece[0]))
		instance.material_override = piece[1]
		instance.position = piece[2]
		root.add_child(instance)
	return root


# ==============================================================================
# PAYLAŞILAN KAYNAKLAR (statik önbellek)
# ==============================================================================
static func _ensure_shared_resources() -> void:
	if mat_carbon != null:
		return
	mat_carbon = StandardMaterial3D.new()
	mat_carbon.albedo_color = COLOR_CARBON
	mat_carbon.metallic = 0.15
	mat_carbon.roughness = 0.48
	mat_rubber = StandardMaterial3D.new()
	mat_rubber.albedo_color = COLOR_RUBBER
	mat_rubber.roughness = 0.88
	mat_rim = StandardMaterial3D.new()
	mat_rim.albedo_color = COLOR_RIM
	mat_rim.metallic = 0.65
	mat_rim.roughness = 0.32
	mat_rim_premium = StandardMaterial3D.new()
	mat_rim_premium.albedo_color = Color(0.46, 0.48, 0.52)
	mat_rim_premium.metallic = 0.85
	mat_rim_premium.roughness = 0.18
	mat_visor = StandardMaterial3D.new()
	mat_visor.albedo_color = Color(0.02, 0.02, 0.025)
	mat_visor.metallic = 0.6
	mat_visor.roughness = 0.08
	mat_titanium = StandardMaterial3D.new()
	mat_titanium.albedo_color = Color(0.62, 0.64, 0.68)
	mat_titanium.metallic = 0.9
	mat_titanium.roughness = 0.22
	mat_gold_accent = StandardMaterial3D.new()
	mat_gold_accent.albedo_color = Color(0.85, 0.66, 0.24)
	mat_gold_accent.metallic = 0.9
	mat_gold_accent.roughness = 0.2

	_spark_process = ParticleProcessMaterial.new()
	_spark_process.direction = Vector3(0.0, 0.35, 1.0)
	_spark_process.spread = 22.0
	_spark_process.initial_velocity_min = 5.0
	_spark_process.initial_velocity_max = 12.0
	_spark_process.gravity = Vector3(0.0, -9.8, 0.0)
	_spark_process.scale_min = 0.6
	_spark_process.scale_max = 1.2
	_spark_process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_spark_process.emission_box_extents = Vector3(0.45, 0.01, 0.2)
	var spark_material: StandardMaterial3D = StandardMaterial3D.new()
	spark_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_material.albedo_color = Color(1.0, 0.72, 0.28)
	spark_material.emission_enabled = true
	spark_material.emission = Color(1.0, 0.55, 0.12)
	spark_material.emission_energy_multiplier = 4.0
	_spark_mesh = BoxMesh.new()
	_spark_mesh.size = Vector3(0.012, 0.012, 0.075)
	_spark_mesh.material = spark_material


static func _get_cached_mesh(key: String) -> Mesh:
	if not _mesh_cache.has(key):
		_mesh_cache[key] = _create_mesh(key)
	return _mesh_cache[key]


## Mesh anahtarı: "taban@etiket" — etiket tasarım seçeneklerini taşır (ör. "chassis_primary@n1s2e0", "fw_carbon@f3").
## Aynı tasarımı kullanan tüm araçlar aynı mesh'i paylaşır.
static func _create_mesh(key: String) -> Mesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base: String = key.get_slice("@", 0)
	var d: Dictionary = _parse_tag(key.get_slice("@", 1) if key.contains("@") else "")
	var n: int = int(d.get("n", 0))
	var s: int = int(d.get("s", 0))
	var e: int = int(d.get("e", 0))
	var f: int = int(d.get("f", 0))
	var r: int = int(d.get("r", 0))
	match base:
		# ------------------------------------------------------------------ GÖVDE
		"chassis_primary":
			_nose_body(st, n)
			# Monokok ön bölüm → kokpit
			_taper_arr(st, MONO_T)
			_box(st, Vector3(0.64, 0.44, 0.44), Vector3(0.0, 0.44, -0.16))
			# Coke-bottle motor kapağı (yüzgeçsiz tasarımda biraz daha alçak)
			_taper_arr(st, _cover_t(e))
			# Airbox / roll hoop gövdesi
			_taper(st, -0.04, 0.42, 0.30, 0.22, 0.66, 0.98, 0.70, 0.90)
			_sidepod_body(st, s)
		"chassis_secondary":
			_nose_tip(st, n)
			_box(st, Vector3(0.36, 0.02, 0.30), Vector3(0.0, 0.47, -1.55), Vector3(10.0, 0.0, 0.0))
			_sidepod_stripes(st, s)
			if e == 0:
				_hexa(st, [
					Vector3(-0.012, 0.66, 0.45), Vector3(0.012, 0.66, 0.45), Vector3(0.012, 0.92, 0.55), Vector3(-0.012, 0.92, 0.55),
					Vector3(-0.012, 0.52, 1.70), Vector3(0.012, 0.52, 1.70), Vector3(0.012, 0.66, 1.70), Vector3(-0.012, 0.66, 1.70)])
			elif e == 2:
				_hexa(st, [
					Vector3(-0.012, 0.66, 0.45), Vector3(0.012, 0.66, 0.45), Vector3(0.012, 0.93, 0.55), Vector3(-0.012, 0.93, 0.55),
					Vector3(-0.012, 0.50, 2.12), Vector3(0.012, 0.50, 2.12), Vector3(0.012, 0.74, 2.12), Vector3(-0.012, 0.74, 2.12)])
		"chassis_carbon":
			# Kokpit kenarı ve direksiyon silueti
			for side: float in [-1.0, 1.0]:
				_box(st, Vector3(0.05, 0.05, 0.72), Vector3(side * 0.27, 0.665, -0.52))
			_box(st, Vector3(0.56, 0.05, 0.05), Vector3(0.0, 0.665, -0.88))
			_box(st, Vector3(0.24, 0.10, 0.03), Vector3(0.0, 0.64, -0.74), Vector3(-25.0, 0.0, 0.0))
			# Sağ ayna (sol ayna hasar için ayrı mesh)
			_beam(st, Vector3(0.30, 0.62, -0.84), Vector3(0.43, 0.70, -0.88), 0.012)
			_box(st, Vector3(0.16, 0.07, 0.04), Vector3(0.48, 0.71, -0.89))
			# Roll hoop üst kenarı ve airbox çevresi
			_box(st, Vector3(0.26, 0.04, 0.24), Vector3(0.0, 0.985, 0.14))
			_sidepod_frames(st, s)
			# Kısa / yüksek burunda kanada uzanan dikmeler
			if n == 1:
				for side: float in [-1.0, 1.0]:
					_beam(st, Vector3(side * 0.07, 0.25, -2.10), Vector3(side * 0.07, 0.12, -2.40), 0.016)
			elif n == 3:
				for side: float in [-1.0, 1.0]:
					_beam(st, Vector3(side * 0.06, 0.35, -2.22), Vector3(side * 0.06, 0.11, -2.42), 0.016)
			# T-kanat
			if e == 2:
				_box(st, Vector3(0.44, 0.015, 0.10), Vector3(0.0, 0.76, 1.98), Vector3(-6.0, 0.0, 0.0))
				for side: float in [-1.0, 1.0]:
					_box(st, Vector3(0.012, 0.08, 0.06), Vector3(side * 0.20, 0.72, 1.98))
		"halo":
			# 3 kollu Halo: ön dikme + iki yan kol + arka bağlantılar
			_beam(st, Vector3(0.0, 0.62, -0.98), Vector3(0.0, 0.87, -0.80), 0.024)
			for side: float in [-1.0, 1.0]:
				var a: Vector3 = Vector3(0.0, 0.87, -0.80)
				var b: Vector3 = Vector3(side * 0.17, 0.885, -0.66)
				var c: Vector3 = Vector3(side * 0.25, 0.875, -0.44)
				var dd: Vector3 = Vector3(side * 0.26, 0.82, -0.22)
				var ee: Vector3 = Vector3(side * 0.28, 0.66, -0.15)
				_beam(st, a, b, 0.022)
				_beam(st, b, c, 0.022)
				_beam(st, c, dd, 0.022)
				_beam(st, dd, ee, 0.022)
		"chassis_dark":
			# Sidepod soğutma girişleri (iç boşluk), airbox ağzı ve kask vizörü
			_sidepod_intakes(st, s)
			_box(st, Vector3(0.20, 0.15, 0.03), Vector3(0.0, 0.84, -0.05))
			_box(st, Vector3(0.20, 0.055, 0.03), Vector3(0.0, 0.735, -0.575))
		"pattern":
			_pattern(st, int(d.get("p", 0)), n, s, e)
		"helmet":
			_sphere(st, 0.135, Vector3(0.0, 0.72, -0.46))
		"mirror_left":
			_beam(st, Vector3(-0.30, 0.62, -0.84), Vector3(-0.43, 0.70, -0.88), 0.012)
			_box(st, Vector3(0.16, 0.07, 0.04), Vector3(-0.48, 0.71, -0.89))
		"tcam":
			_box(st, Vector3(0.17, 0.045, 0.07), Vector3(0.0, 1.035, 0.16))
		"chassis_tier":
			# Sidepod üzerinde ince titanyum aero kenarları + küçük dikey vane'ler
			for side: float in [-1.0, 1.0]:
				_box(st, Vector3(0.012, 0.012, 1.0), Vector3(side * 0.69, 0.50, 0.0), Vector3(5.0, side * 4.0, 0.0))
				_box(st, Vector3(0.012, 0.16, 0.18), Vector3(side * 0.80, 0.34, -0.80))
				_box(st, Vector3(0.012, 0.12, 0.14), Vector3(side * 0.84, 0.30, -0.98))
		"ers_strip_engine":
			for side: float in [-1.0, 1.0]:
				_box(st, Vector3(0.016, 0.016, 1.3), Vector3(side * 0.21, 0.66, 0.95), Vector3(9.0, side * -5.5, 0.0))
		# -------------------------------------------------------------- ÖN KANAT
		"fw_carbon":
			_front_wing_carbon(st, f)
		"fw_flap_secondary":
			_front_wing_secondary(st, f)
		"fw_tip_left":
			_front_wing_endplate(st, f, -1.0)
		"fw_tier":
			for side: float in [-1.0, 1.0]:
				_box(st, Vector3(0.14, 0.012, 0.09), Vector3(side * 0.85, 0.295, -2.40), Vector3(-12.0, 0.0, 0.0))
				_box(st, Vector3(0.10, 0.012, 0.08), Vector3(side * 0.99, 0.13, -2.36), Vector3(0.0, 0.0, side * -28.0))
		"fw_edge":
			_box(st, Vector3(1.86, 0.008, 0.014), Vector3(0.0, 0.118, -2.69))
		# ------------------------------------------------------------- ARKA KANAT
		"rw_carbon":
			_rear_wing_carbon(st, r)
		"rw_primary":
			var panel_h: float = [0.20, 0.24, 0.14, 0.20][r]
			var panel_y: float = [1.07, 1.10, 1.02, 1.07][r]
			var panel_l: float = [0.66, 0.70, 0.56, 0.66][r]
			for side: float in [-1.0, 1.0]:
				_box(st, Vector3(0.03, panel_h, panel_l), Vector3(side * 0.49, panel_y, 2.32))
		"rw_tier":
			for side: float in [-1.0, 1.0]:
				_box(st, Vector3(0.12, 0.012, 0.14), Vector3(side * 0.43, 1.18, 2.30), Vector3(-6.0, 0.0, 0.0))
				_box(st, Vector3(0.012, 0.10, 0.20), Vector3(side * 0.515, 0.62, 2.40))
		"rw_edge":
			_box(st, Vector3(0.96, 0.008, 0.014), Vector3(0.0, 0.945, 2.445))
		"drs_flap":
			# Menteşe firar kenarında; kanatçık ileri (-Z) uzanır.
			var flap_l: float = [0.24, 0.28, 0.16, 0.24][r]
			var flap_t: float = [0.03, 0.035, 0.022, 0.03][r]
			_box(st, Vector3(0.94, flap_t, flap_l), Vector3(0.0, 0.0, -flap_l * 0.5))
		"drs_flap_static":
			_box(st, Vector3(0.94, 0.03, 0.24), Vector3(0.0, 1.11, 2.37), Vector3(-30.0, 0.0, 0.0))
		# --------------------------------------------------- TABAN / DİFÜZÖR / LED
		"floor_carbon":
			_box(st, Vector3(1.40, 0.03, 3.20), Vector3(0.0, 0.075, 0.40))
			# Ön kenar aero çitleri (floor fences)
			for x: float in [-0.62, -0.46, 0.46, 0.62]:
				_box(st, Vector3(0.012, 0.08, 0.30), Vector3(x, 0.12, -1.05), Vector3(0.0, signf(x) * 6.0, 0.0))
			# Çok kanallı difüzör: yukarı açılı tavan + 4 dikey kanatçık + yan duvarlar
			_box(st, Vector3(1.02, 0.025, 0.72), Vector3(0.0, 0.20, 2.04), Vector3(-20.0, 0.0, 0.0))
			for x: float in [-0.33, -0.11, 0.11, 0.33]:
				_box(st, Vector3(0.018, 0.20, 0.66), Vector3(x, 0.13, 2.04), Vector3(-20.0, 0.0, 0.0))
			for side: float in [-1.0, 1.0]:
				_box(st, Vector3(0.025, 0.26, 0.72), Vector3(side * 0.51, 0.16, 2.04), Vector3(-20.0, 0.0, 0.0))
			# Arka kaza yapısı (crash structure)
			_taper(st, 1.88, 2.40, 0.24, 0.16, 0.32, 0.52, 0.34, 0.48)
		"floor_primary":
			for side: float in [-1.0, 1.0]:
				_box(st, Vector3(0.025, 0.035, 2.80), Vector3(side * 0.70, 0.095, 0.30))
		"rain_light":
			_box(st, Vector3(0.06, 0.13, 0.03), Vector3(0.0, 0.40, 2.415))
		"exhaust":
			_cylinder(st, 0.045, 0.05, 0.16, 16, Vector3(0.0, 0.535, 2.20), Vector3(90.0, 0.0, 0.0))
		"ers_glow":
			_cylinder(st, 0.028, 0.028, 0.02, 12, Vector3(0.0, 0.535, 2.285), Vector3(90.0, 0.0, 0.0))
		"ers_strip_diffuser":
			_box(st, Vector3(0.98, 0.014, 0.02), Vector3(0.0, 0.33, 2.38))
		# --------------------------------------------------------- SÜSPANSİYON
		"suspension":
			for side: float in [-1.0, 1.0]:
				var fh: float = side * (FRONT_TRACK_X - FRONT_TIRE_WIDTH * 0.5 - 0.05)
				var rh: float = side * (REAR_TRACK_X - REAR_TIRE_WIDTH * 0.5 - 0.05)
				# Ön: üst + alt salıncak (V), direksiyon rotu, push-rod
				_beam(st, Vector3(side * 0.17, 0.50, -1.55), Vector3(fh, 0.47, -1.75), 0.014)
				_beam(st, Vector3(side * 0.17, 0.50, -1.95), Vector3(fh, 0.47, -1.75), 0.014)
				_beam(st, Vector3(side * 0.17, 0.27, -1.50), Vector3(fh, 0.24, -1.75), 0.014)
				_beam(st, Vector3(side * 0.17, 0.27, -2.00), Vector3(fh, 0.24, -1.75), 0.014)
				_beam(st, Vector3(side * 0.17, 0.38, -1.86), Vector3(fh, 0.36, -1.87), 0.011)
				_beam(st, Vector3(fh * 0.97, 0.26, -1.72), Vector3(side * 0.20, 0.52, -1.62), 0.011)
				# Arka: üst + alt salıncak, toe link
				_beam(st, Vector3(side * 0.15, 0.50, 1.65), Vector3(rh, 0.48, 1.85), 0.014)
				_beam(st, Vector3(side * 0.15, 0.50, 2.02), Vector3(rh, 0.48, 1.85), 0.014)
				_beam(st, Vector3(side * 0.15, 0.24, 1.60), Vector3(rh, 0.22, 1.85), 0.014)
				_beam(st, Vector3(side * 0.15, 0.24, 2.06), Vector3(rh, 0.22, 1.85), 0.014)
				_beam(st, Vector3(side * 0.15, 0.36, 2.02), Vector3(rh, 0.36, 1.98), 0.011)
				# Göbek (upright) blokları
				_box(st, Vector3(0.05, 0.26, 0.10), Vector3(fh, 0.36, -1.75))
				_box(st, Vector3(0.05, 0.28, 0.10), Vector3(rh, 0.36, 1.85))
		# --------------------------------------------------------- TEKERLEKLER
		"tire_front":
			_cylinder(st, WHEEL_RADIUS, WHEEL_RADIUS, FRONT_TIRE_WIDTH, 24, Vector3.ZERO, Vector3(0.0, 0.0, 90.0))
		"tire_rear":
			_cylinder(st, WHEEL_RADIUS, WHEEL_RADIUS, REAR_TIRE_WIDTH, 24, Vector3.ZERO, Vector3(0.0, 0.0, 90.0))
		"ring_front", "ring_rear":
			# İç + dış yanakta hamur şeridi halkası + renkli bijon somunu (dış yüz).
			var width: float = FRONT_TIRE_WIDTH if key == "ring_front" else REAR_TIRE_WIDTH
			var face: float = width * 0.5
			for outward: float in [-1.0, 1.0]:
				_cylinder(st, 0.315, 0.315, 0.012, 24, Vector3(outward * (face + 0.003), 0.0, 0.0), Vector3(0.0, 0.0, 90.0))
				_cylinder(st, 0.048, 0.048, 0.05, 16, Vector3(outward * (face + 0.034), 0.0, 0.0), Vector3(0.0, 0.0, 90.0))
		"engine_block":
			# Garaj hologramı: V6 turbo hibrit güç ünitesi
			_box(st, Vector3(0.50, 0.40, 0.80), Vector3(0.0, 0.0, 0.0))
			for side: float in [-1.0, 1.0]:
				_box(st, Vector3(0.20, 0.22, 0.74), Vector3(side * 0.24, 0.24, 0.0), Vector3(0.0, 0.0, side * -30.0))
				for i: int in range(3):
					_cylinder(st, 0.045, 0.045, 0.24, 16, Vector3(side * 0.36, 0.08, -0.25 + 0.25 * float(i)), Vector3(0.0, 0.0, 90.0))
			_cylinder(st, 0.14, 0.14, 0.22, 20, Vector3(0.0, 0.10, 0.52), Vector3(90.0, 0.0, 0.0))
		"engine_carbon":
			_box(st, Vector3(0.58, 0.06, 0.88), Vector3(0.0, -0.23, 0.0))
			_box(st, Vector3(0.34, 0.12, 0.30), Vector3(0.0, 0.40, -0.10))
		"ers_battery":
			_box(st, Vector3(0.70, 0.18, 0.46), Vector3.ZERO)
			_box(st, Vector3(0.18, 0.14, 0.18), Vector3(0.0, 0.16, 0.10))
		"ers_cells":
			for i: int in range(5):
				_box(st, Vector3(0.10, 0.03, 0.40), Vector3(-0.26 + 0.13 * float(i), 0.105, 0.0))
			_cylinder(st, 0.05, 0.05, 0.12, 16, Vector3(0.0, 0.26, 0.10), Vector3.ZERO)
		_:
			_create_wheel_detail(st, base, int(d.get("w", 0)))
	return st.commit()


## "rim_front_L" (dış yüz aero jant kapağı + dönüşü gösteren kol + iç yüz koyu disk) veya
## "brake_rear_R" (göbeğin iç tarafındaki sabit karbon fren diski).
static func _create_wheel_detail(st: SurfaceTool, key: String, w: int = 0) -> void:
	var parts: PackedStringArray = key.split("_")
	if parts.size() < 3:
		_box(st, Vector3(0.01, 0.01, 0.01), Vector3.ZERO)
		return
	var width: float = FRONT_TIRE_WIDTH if parts[1] == "front" else REAR_TIRE_WIDTH
	var outward: float = -1.0 if parts[2] == "L" else 1.0
	var face: float = width * 0.5
	var axis_rot: Vector3 = Vector3(0.0, 0.0, 90.0)
	if parts[0] == "rim":
		var x_face: float = outward * (face + 0.010)
		var x_detail: float = outward * (face + 0.019)
		# İç yüz koyu disk her tasarımda aynı.
		_cylinder(st, 0.25, 0.25, 0.014, 24, Vector3(-outward * (face + 0.010), 0.0, 0.0), axis_rot)
		match w:
			1:
				# 5 kollu açık jant: dış halka (ince disk) + göbek + 5 kol.
				_cylinder(st, 0.25, 0.25, 0.006, 24, Vector3(outward * (face + 0.004), 0.0, 0.0), axis_rot)
				_cylinder(st, 0.065, 0.065, 0.03, 16, Vector3(x_detail, 0.0, 0.0), axis_rot)
				for k: int in range(5):
					var a: float = TAU * float(k) / 5.0
					_box(st, Vector3(0.016, 0.20, 0.05), Vector3(x_detail, cos(a) * 0.14, sin(a) * 0.14), Vector3(rad_to_deg(a), 0.0, 0.0))
			2:
				# Çift katmanlı kapak: dış disk + kabartmalı iç disk + 5 bijon.
				_cylinder(st, 0.25, 0.25, 0.014, 24, Vector3(x_face, 0.0, 0.0), axis_rot)
				_cylinder(st, 0.15, 0.15, 0.022, 20, Vector3(outward * (face + 0.024), 0.0, 0.0), axis_rot)
				for k: int in range(5):
					var b: float = TAU * float(k) / 5.0
					_box(st, Vector3(0.018, 0.035, 0.035), Vector3(outward * (face + 0.038), cos(b) * 0.09, sin(b) * 0.09))
				_box(st, Vector3(0.012, 0.44, 0.03), Vector3(x_detail, 0.0, 0.0))
			3:
				# 10 ince kollu hafif jant.
				_cylinder(st, 0.25, 0.25, 0.006, 24, Vector3(outward * (face + 0.004), 0.0, 0.0), axis_rot)
				_cylinder(st, 0.05, 0.05, 0.03, 16, Vector3(x_detail, 0.0, 0.0), axis_rot)
				for k: int in range(10):
					var c: float = TAU * float(k) / 10.0
					_box(st, Vector3(0.012, 0.20, 0.018), Vector3(x_detail, cos(c) * 0.14, sin(c) * 0.14), Vector3(rad_to_deg(c), 0.0, 0.0))
			_:
				# Düz aero kapak + dönüşü gösteren kol.
				_cylinder(st, 0.25, 0.25, 0.014, 24, Vector3(x_face, 0.0, 0.0), axis_rot)
				_box(st, Vector3(0.012, 0.40, 0.045), Vector3(x_detail, 0.0, 0.0))
	elif parts[0] == "brake":
		_cylinder(st, 0.17, 0.17, 0.035, 20, Vector3(-outward * (face + 0.03), 0.0, 0.0), axis_rot)
		_box(st, Vector3(0.05, 0.10, 0.08), Vector3(-outward * (face + 0.03), 0.10, 0.10))
	else:
		_box(st, Vector3(0.01, 0.01, 0.01), Vector3.ZERO)


# ==============================================================================
# GEOMETRİ YARDIMCILARI
# ==============================================================================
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
	mesh.radial_segments = 16
	mesh.rings = 8
	st.append_from(mesh, 0, _make_transform(at, Vector3.ZERO))


## a → b arasında ince silindir (süspansiyon kolu, Halo, ayna sapı).
static func _beam(st: SurfaceTool, a: Vector3, b: Vector3, radius: float) -> void:
	var dir: Vector3 = b - a
	var length: float = dir.length()
	if length < 0.001:
		return
	var y_axis: Vector3 = dir / length
	var helper: Vector3 = Vector3.FORWARD if absf(y_axis.dot(Vector3.FORWARD)) < 0.95 else Vector3.RIGHT
	var x_axis: Vector3 = y_axis.cross(helper).normalized()
	var z_axis: Vector3 = x_axis.cross(y_axis).normalized()
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = length
	mesh.radial_segments = 6
	mesh.rings = 1
	st.append_from(mesh, 0, Transform3D(Basis(x_axis, y_axis, z_axis), (a + b) * 0.5))


## Z boyunca daralan kutu (burun, motor kapağı): ön/arka genişlik ve alt/üst yükseklikler.
static func _taper(st: SurfaceTool, z_front: float, z_back: float, w_front: float, w_back: float, y_front_bottom: float, y_front_top: float, y_back_bottom: float, y_back_top: float) -> void:
	var hf: float = w_front * 0.5
	var hb: float = w_back * 0.5
	_hexa(st, [
		Vector3(-hf, y_front_bottom, z_front), Vector3(hf, y_front_bottom, z_front), Vector3(hf, y_front_top, z_front), Vector3(-hf, y_front_top, z_front),
		Vector3(-hb, y_back_bottom, z_back), Vector3(hb, y_back_bottom, z_back), Vector3(hb, y_back_top, z_back), Vector3(-hb, y_back_top, z_back)])


## 8 köşeli dışbükey gövde: [ön: alt-sol, alt-sağ, üst-sağ, üst-sol, arka: aynı sıra].
## Ayrı bir ArrayMesh olarak kurulur ve diğer parçalarla aynı vertex biçiminde (normal + uv + tangent) birleştirilir.
static func _hexa(st: SurfaceTool, c: Array) -> void:
	var center: Vector3 = Vector3.ZERO
	for corner: Variant in c:
		center += corner as Vector3
	center /= 8.0
	var faces: Array = [[0, 1, 2, 3], [5, 4, 7, 6], [4, 0, 3, 7], [1, 5, 6, 2], [3, 2, 6, 7], [4, 5, 1, 0]]
	var part: SurfaceTool = SurfaceTool.new()
	part.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face: Array in faces:
		var a: Vector3 = c[face[0]]
		var b: Vector3 = c[face[1]]
		var cc: Vector3 = c[face[2]]
		var d: Vector3 = c[face[3]]
		_tri(part, a, b, cc, center)
		_tri(part, a, cc, d, center)
	# Primitive mesh'ler (BoxMesh vb.) indekslidir; birleştirmede üçgenlerin düşmemesi için bu da indekslenir.
	part.index()
	st.append_from(part.commit(), 0, Transform3D.IDENTITY)


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, center: Vector3) -> void:
	var normal: Vector3 = (b - a).cross(c - a)
	if normal.length_squared() < 1e-12:
		return
	var outward: Vector3 = (a + b + c) / 3.0 - center
	# Godot ön yüzü saat yönünde: (b-a)x(c-a) yüzeyin içine bakmalı.
	if normal.dot(outward) > 0.0:
		var tmp: Vector3 = b
		b = c
		c = tmp
	var n: Vector3 = normal.normalized()
	if n.dot(outward) < 0.0:
		n = -n
	for v: Vector3 in [a, b, c]:
		st.set_normal(n)
		st.set_uv(Vector2.ZERO)
		st.set_tangent(Plane(Vector3.RIGHT if absf(n.x) < 0.9 else Vector3.UP, 1.0))
		st.add_vertex(v)


static func _make_transform(at: Vector3, rotation_deg: Vector3) -> Transform3D:
	var euler: Vector3 = Vector3(deg_to_rad(rotation_deg.x), deg_to_rad(rotation_deg.y), deg_to_rad(rotation_deg.z))
	return Transform3D(Basis.from_euler(euler), at)


# ==============================================================================
# GÖRSEL PAKET 3 — TASARIM GEOMETRİLERİ
# Gövde parametreleri T = [z_ön, z_arka, gen_ön, gen_arka, y_ön_alt, y_ön_üst, y_arka_alt, y_arka_üst]
# Sidepod parametreleri P = [z_ön, z_arka, x_ön_iç, x_ön_dış, y_ön_alt, y_ön_üst, x_arka_iç, x_arka_dış, y_arka_alt, y_arka_üst]
# ==============================================================================
const MONO_T: Array = [-1.35, -0.38, 0.34, 0.64, 0.30, 0.55, 0.22, 0.66]
const NOSE_T: Array = [
	[-2.42, -1.35, 0.13, 0.34, 0.20, 0.29, 0.30, 0.55],   # 0 Uzun İnce Burun
	[-2.05, -1.35, 0.22, 0.34, 0.26, 0.37, 0.30, 0.55],   # 1 Kısa Küt Burun
	[-2.45, -1.35, 0.30, 0.36, 0.18, 0.25, 0.30, 0.55],   # 2 Geniş Ördek Gagası
	[-2.30, -1.35, 0.16, 0.34, 0.34, 0.44, 0.32, 0.56],   # 3 Yüksek Burun
]
## Sidepod gövde parçaları (her tasarım 1–2 parça). Alt panel _sidepod_body içinde.
const POD_P: Array = [
	[[-0.64, 1.30, 0.33, 0.76, 0.27, 0.58, 0.28, 0.46, 0.17, 0.40]],
	[[-0.56, 1.20, 0.30, 0.54, 0.30, 0.52, 0.26, 0.36, 0.20, 0.36]],
	[[-0.64, 0.15, 0.33, 0.76, 0.27, 0.62, 0.31, 0.70, 0.24, 0.60], [0.15, 1.30, 0.31, 0.70, 0.24, 0.60, 0.28, 0.44, 0.17, 0.27]],
	[[-0.64, 1.30, 0.33, 0.76, 0.27, 0.50, 0.28, 0.46, 0.17, 0.36], [-0.64, 1.30, 0.70, 0.76, 0.50, 0.61, 0.42, 0.46, 0.36, 0.45]],
]


static func _cover_t(e: int) -> Array:
	if e == 1:
		return [0.06, 1.90, 0.60, 0.24, 0.22, 0.76, 0.30, 0.47]
	return [0.06, 1.90, 0.60, 0.24, 0.22, 0.80, 0.30, 0.50]


static func _nose_t(n: int) -> Array:
	return NOSE_T[clampi(n, 0, NOSE_T.size() - 1)]


static func _taper_arr(st: SurfaceTool, t: Array) -> void:
	_taper(st, t[0], t[1], t[2], t[3], t[4], t[5], t[6], t[7])


## Bir yandaki sidepod parçası (P), side = -1 / +1.
static func _pod_hexa(st: SurfaceTool, p: Array, side: float) -> void:
	_hexa(st, [
		Vector3(side * p[2], p[4], p[0]), Vector3(side * p[3], p[4], p[0]), Vector3(side * p[3], p[5], p[0]), Vector3(side * p[2], p[5], p[0]),
		Vector3(side * p[6], p[8], p[1]), Vector3(side * p[7], p[8], p[1]), Vector3(side * p[7], p[9], p[1]), Vector3(side * p[6], p[9], p[1])])


# ---------------------------------------------------------------- BURUN
static func _nose_body(st: SurfaceTool, n: int) -> void:
	_taper_arr(st, _nose_t(n))


static func _nose_tip(st: SurfaceTool, n: int) -> void:
	match n:
		1:
			_box(st, Vector3(0.23, 0.11, 0.05), Vector3(0.0, 0.315, -2.06))
		2:
			_box(st, Vector3(0.32, 0.035, 0.12), Vector3(0.0, 0.22, -2.42))
		3:
			_box(st, Vector3(0.17, 0.10, 0.08), Vector3(0.0, 0.39, -2.29))
		_:
			_box(st, Vector3(0.14, 0.05, 0.14), Vector3(0.0, 0.26, -2.40))


# -------------------------------------------------------------- SIDEPOD
static func _sidepod_body(st: SurfaceTool, s: int) -> void:
	var pieces: Array = POD_P[clampi(s, 0, POD_P.size() - 1)]
	for side: float in [-1.0, 1.0]:
		for p: Variant in pieces:
			_pod_hexa(st, p as Array, side)
		# Undercut altındaki içe çekik alt panel (sıfır-pod tasarımında daha dar).
		var w: float = 0.44 if s == 1 else 0.58
		var top: float = 0.30 if s == 1 else 0.27
		_hexa(st, [
			Vector3(side * 0.30, 0.09, -0.40), Vector3(side * w, 0.09, -0.40), Vector3(side * (w + 0.04), top, -0.56), Vector3(side * 0.30, top, -0.56),
			Vector3(side * 0.28, 0.09, 0.60), Vector3(side * (w - 0.02), 0.09, 0.60), Vector3(side * (w + 0.02), 0.22, 0.60), Vector3(side * 0.28, 0.22, 0.60)])


static func _sidepod_stripes(st: SurfaceTool, s: int) -> void:
	for side: float in [-1.0, 1.0]:
		match s:
			1:
				_box(st, Vector3(0.10, 0.02, 1.0), Vector3(side * 0.41, 0.475, -0.02), Vector3(6.0, 0.0, 0.0))
			2:
				_box(st, Vector3(0.36, 0.02, 0.72), Vector3(side * 0.545, 0.618, -0.25), Vector3(1.5, 0.0, 0.0))
			3:
				_hexa(st, [
					Vector3(side * 0.70, 0.612, -0.64), Vector3(side * 0.76, 0.612, -0.64), Vector3(side * 0.76, 0.628, -0.64), Vector3(side * 0.70, 0.628, -0.64),
					Vector3(side * 0.42, 0.452, 1.30), Vector3(side * 0.46, 0.452, 1.30), Vector3(side * 0.46, 0.468, 1.30), Vector3(side * 0.42, 0.468, 1.30)])
			_:
				_box(st, Vector3(0.30, 0.02, 1.10), Vector3(side * 0.52, 0.56, -0.05), Vector3(5.0, 0.0, 0.0))


static func _sidepod_frames(st: SurfaceTool, s: int) -> void:
	for side: float in [-1.0, 1.0]:
		match s:
			1:
				_box(st, Vector3(0.26, 0.03, 0.05), Vector3(side * 0.42, 0.525, -0.565))
				_box(st, Vector3(0.26, 0.03, 0.05), Vector3(side * 0.42, 0.295, -0.565))
			2:
				_box(st, Vector3(0.45, 0.035, 0.05), Vector3(side * 0.545, 0.625, -0.645))
				_box(st, Vector3(0.45, 0.035, 0.05), Vector3(side * 0.545, 0.265, -0.645))
			3:
				_box(st, Vector3(0.45, 0.035, 0.05), Vector3(side * 0.545, 0.505, -0.645))
				_box(st, Vector3(0.45, 0.035, 0.05), Vector3(side * 0.545, 0.265, -0.645))
			_:
				_box(st, Vector3(0.45, 0.035, 0.05), Vector3(side * 0.545, 0.585, -0.645))
				_box(st, Vector3(0.45, 0.035, 0.05), Vector3(side * 0.545, 0.265, -0.645))


static func _sidepod_intakes(st: SurfaceTool, s: int) -> void:
	for side: float in [-1.0, 1.0]:
		match s:
			1:
				_box(st, Vector3(0.22, 0.19, 0.03), Vector3(side * 0.42, 0.41, -0.57))
			2:
				_box(st, Vector3(0.40, 0.32, 0.03), Vector3(side * 0.545, 0.445, -0.65))
			3:
				_box(st, Vector3(0.40, 0.20, 0.03), Vector3(side * 0.545, 0.385, -0.65))
			_:
				_box(st, Vector3(0.40, 0.27, 0.03), Vector3(side * 0.545, 0.425, -0.65))


# ------------------------------------------------------------- ÖN KANAT
static func _front_wing_carbon(st: SurfaceTool, f: int) -> void:
	# Öne ok şeklinde iki yarım ana plaka (kaşık kanatta uçlar yukarı kıvrık).
	var roll: float = 7.0 if f == 1 else 0.0
	var depth: float = 0.30 if f == 4 else 0.36
	for side: float in [-1.0, 1.0]:
		_box(st, Vector3(0.95, 0.03, depth), Vector3(side * 0.47, 0.10, -2.50), Vector3(0.0, side * -5.0, side * roll))
	match f:
		1:
			for side: float in [-1.0, 1.0]:
				_box(st, Vector3(0.87, 0.024, 0.15), Vector3(side * 0.435, 0.16, -2.36), Vector3(-16.0, 0.0, side * 7.0))
		2:
			_box(st, Vector3(1.74, 0.022, 0.12), Vector3(0.0, 0.145, -2.40), Vector3(-12.0, 0.0, 0.0))
			_box(st, Vector3(1.72, 0.022, 0.12), Vector3(0.0, 0.19, -2.33), Vector3(-20.0, 0.0, 0.0))
		3:
			_box(st, Vector3(1.74, 0.026, 0.16), Vector3(0.0, 0.165, -2.36), Vector3(-22.0, 0.0, 0.0))
		4:
			_box(st, Vector3(1.74, 0.018, 0.10), Vector3(0.0, 0.135, -2.40), Vector3(-9.0, 0.0, 0.0))
		_:
			_box(st, Vector3(1.74, 0.024, 0.15), Vector3(0.0, 0.155, -2.36), Vector3(-16.0, 0.0, 0.0))
	# Sağ uç plakası (sol taraf hasar için ayrı mesh) + burun altı çift pylon.
	_front_wing_endplate(st, f, 1.0)
	for side: float in [-1.0, 1.0]:
		_box(st, Vector3(0.025, 0.12, 0.14), Vector3(side * 0.06, 0.16, -2.32))


static func _front_wing_secondary(st: SurfaceTool, f: int) -> void:
	match f:
		1:
			for side: float in [-1.0, 1.0]:
				_box(st, Vector3(0.85, 0.022, 0.13), Vector3(side * 0.425, 0.225, -2.27), Vector3(-28.0, 0.0, side * 7.0))
		2:
			_box(st, Vector3(1.68, 0.02, 0.11), Vector3(0.0, 0.235, -2.27), Vector3(-30.0, 0.0, 0.0))
			_box(st, Vector3(1.64, 0.02, 0.10), Vector3(0.0, 0.275, -2.21), Vector3(-38.0, 0.0, 0.0))
		3:
			_box(st, Vector3(1.70, 0.024, 0.14), Vector3(0.0, 0.235, -2.26), Vector3(-34.0, 0.0, 0.0))
		4:
			_box(st, Vector3(1.60, 0.015, 0.08), Vector3(0.0, 0.18, -2.31), Vector3(-14.0, 0.0, 0.0))
		_:
			_box(st, Vector3(1.70, 0.022, 0.13), Vector3(0.0, 0.215, -2.27), Vector3(-28.0, 0.0, 0.0))


static func _front_wing_endplate(st: SurfaceTool, f: int, side: float) -> void:
	match f:
		1:
			_box(st, Vector3(0.025, 0.26, 0.50), Vector3(side * 0.93, 0.20, -2.44), Vector3(0.0, side * -4.0, 0.0))
			_box(st, Vector3(0.12, 0.014, 0.10), Vector3(side * 0.98, 0.24, -2.52), Vector3(0.0, 0.0, side * -20.0))
		2:
			_box(st, Vector3(0.025, 0.24, 0.52), Vector3(side * 0.93, 0.17, -2.44), Vector3(0.0, side * -4.0, 0.0))
			_box(st, Vector3(0.12, 0.014, 0.10), Vector3(side * 0.98, 0.21, -2.52), Vector3(0.0, 0.0, side * -20.0))
			_box(st, Vector3(0.10, 0.012, 0.09), Vector3(side * 0.98, 0.14, -2.48), Vector3(0.0, 0.0, side * -14.0))
		3:
			_box(st, Vector3(0.025, 0.36, 0.60), Vector3(side * 0.93, 0.21, -2.44), Vector3(0.0, side * -4.0, 0.0))
			_box(st, Vector3(0.13, 0.014, 0.10), Vector3(side * 0.99, 0.27, -2.54), Vector3(0.0, 0.0, side * -22.0))
			_box(st, Vector3(0.12, 0.014, 0.10), Vector3(side * 0.99, 0.17, -2.52), Vector3(0.0, 0.0, side * -18.0))
		4:
			_box(st, Vector3(0.025, 0.16, 0.40), Vector3(side * 0.93, 0.14, -2.46), Vector3(0.0, side * -4.0, 0.0))
		_:
			_box(st, Vector3(0.025, 0.24, 0.52), Vector3(side * 0.93, 0.17, -2.44), Vector3(0.0, side * -4.0, 0.0))
			_box(st, Vector3(0.12, 0.014, 0.10), Vector3(side * 0.98, 0.21, -2.52), Vector3(0.0, 0.0, side * -20.0))


# ----------------------------------------------------------- ARKA KANAT
static func _rear_wing_carbon(st: SurfaceTool, r: int) -> void:
	# Kuğu boynu dikmeleri (tek dikmeli tasarımda ortada tek kalın dikme).
	if r == 3:
		_beam(st, Vector3(0.0, 0.48, 2.12), Vector3(0.0, 0.90, 2.16), 0.032)
		_beam(st, Vector3(0.0, 0.90, 2.16), Vector3(0.0, 1.0, 2.30), 0.03)
		_beam(st, Vector3(0.0, 1.0, 2.30), Vector3(0.0, 0.955, 2.34), 0.028)
	else:
		for side: float in [-1.0, 1.0]:
			_beam(st, Vector3(side * 0.06, 0.48, 2.15), Vector3(side * 0.06, 0.88, 2.18), 0.018)
			_beam(st, Vector3(side * 0.06, 0.88, 2.18), Vector3(side * 0.06, 1.0, 2.30), 0.018)
			_beam(st, Vector3(side * 0.06, 1.0, 2.30), Vector3(side * 0.06, 0.955, 2.34), 0.018)
	# Beam wing (yüksek basmada çift, Monza'da ince).
	if r == 2:
		_box(st, Vector3(0.86, 0.016, 0.10), Vector3(0.0, 0.52, 2.36), Vector3(-6.0, 0.0, 0.0))
	else:
		_box(st, Vector3(0.86, 0.022, 0.14), Vector3(0.0, 0.52, 2.36), Vector3(-10.0, 0.0, 0.0))
	if r == 1:
		_box(st, Vector3(0.86, 0.022, 0.12), Vector3(0.0, 0.60, 2.32), Vector3(-14.0, 0.0, 0.0))
	# Ana plaka.
	match r:
		1:
			_box(st, Vector3(0.96, 0.045, 0.38), Vector3(0.0, 0.90, 2.30), Vector3(-14.0, 0.0, 0.0))
		2:
			_box(st, Vector3(0.96, 0.025, 0.22), Vector3(0.0, 0.94, 2.32), Vector3(-4.0, 0.0, 0.0))
		_:
			_box(st, Vector3(0.96, 0.035, 0.30), Vector3(0.0, 0.92, 2.30), Vector3(-8.0, 0.0, 0.0))
	# Uç plakaları + kesikli alt bölüm.
	var idx: int = clampi(r, 0, 3)
	var ep_h: float = [0.46, 0.56, 0.40, 0.46][idx]
	var ep_l: float = [0.66, 0.74, 0.56, 0.62][idx]
	var ep_y: float = [0.74, 0.76, 0.76, 0.74][idx]
	for side: float in [-1.0, 1.0]:
		_box(st, Vector3(0.025, ep_h, ep_l), Vector3(side * 0.49, ep_y, 2.32))
		_box(st, Vector3(0.025, 0.12, 0.42), Vector3(side * 0.49, 0.46, 2.42))
		if r == 3:
			# Yuvarlatılmış uç plakası ön köşesi.
			_box(st, Vector3(0.025, 0.10, 0.22), Vector3(side * 0.49, 0.95, 2.04), Vector3(38.0, 0.0, 0.0))
	# DRS aktüatörü.
	_box(st, Vector3(0.05, 0.09, 0.05), Vector3(0.0, 0.99, 2.38))


# ----------------------------------------------------------- DESENLER
## Gövde (T) üst yüzünde ince şerit. xa0..xa1 (za'da) ve xb0..xb1 (zb'de): yarım genişlik oranı (-1..1).
static func _top_strip(st: SurfaceTool, t: Array, za: float, zb: float, xa0: float, xa1: float, xb0: float, xb1: float) -> void:
	za = clampf(za, t[0], t[1])
	zb = clampf(zb, t[0], t[1])
	if zb - za < 0.005:
		return
	var ka: float = (za - float(t[0])) / (float(t[1]) - float(t[0]))
	var kb: float = (zb - float(t[0])) / (float(t[1]) - float(t[0]))
	var ha: float = lerpf(t[2], t[3], ka) * 0.5
	var hb: float = lerpf(t[2], t[3], kb) * 0.5
	var ya: float = lerpf(t[5], t[7], ka) + 0.003
	var yb: float = lerpf(t[5], t[7], kb) + 0.003
	_hexa(st, [
		Vector3(xa0 * ha, ya, za), Vector3(xa1 * ha, ya, za), Vector3(xa1 * ha, ya + 0.006, za), Vector3(xa0 * ha, ya + 0.006, za),
		Vector3(xb0 * hb, yb, zb), Vector3(xb1 * hb, yb, zb), Vector3(xb1 * hb, yb + 0.006, zb), Vector3(xb0 * hb, yb + 0.006, zb)])


## Gövde (T) yan yüzünde şerit. ya0..ya1 / yb0..yb1: alt → üst yükseklik oranı (0..1).
static func _side_strip(st: SurfaceTool, t: Array, side: float, za: float, zb: float, ya0: float, ya1: float, yb0: float, yb1: float) -> void:
	za = clampf(za, t[0], t[1])
	zb = clampf(zb, t[0], t[1])
	if zb - za < 0.005:
		return
	var ka: float = (za - float(t[0])) / (float(t[1]) - float(t[0]))
	var kb: float = (zb - float(t[0])) / (float(t[1]) - float(t[0]))
	var xa: float = side * (lerpf(t[2], t[3], ka) * 0.5 + 0.003)
	var xb: float = side * (lerpf(t[2], t[3], kb) * 0.5 + 0.003)
	_side_panel(st, side, za, zb, xa, xb, lerpf(t[4], t[6], ka), lerpf(t[5], t[7], ka), lerpf(t[4], t[6], kb), lerpf(t[5], t[7], kb), ya0, ya1, yb0, yb1)


## Sidepod (P) dış yan yüzünde şerit (yükseklik oranları 0..1).
static func _pod_side_strip(st: SurfaceTool, p: Array, side: float, za: float, zb: float, ya0: float, ya1: float, yb0: float, yb1: float) -> void:
	za = clampf(za, p[0], p[1])
	zb = clampf(zb, p[0], p[1])
	if zb - za < 0.005:
		return
	var ka: float = (za - float(p[0])) / (float(p[1]) - float(p[0]))
	var kb: float = (zb - float(p[0])) / (float(p[1]) - float(p[0]))
	var xa: float = side * (lerpf(p[3], p[7], ka) + 0.003)
	var xb: float = side * (lerpf(p[3], p[7], kb) + 0.003)
	_side_panel(st, side, za, zb, xa, xb, lerpf(p[4], p[8], ka), lerpf(p[5], p[9], ka), lerpf(p[4], p[8], kb), lerpf(p[5], p[9], kb), ya0, ya1, yb0, yb1)


static func _side_panel(st: SurfaceTool, side: float, za: float, zb: float, xa: float, xb: float, a_lo: float, a_hi: float, b_lo: float, b_hi: float, ya0: float, ya1: float, yb0: float, yb1: float) -> void:
	var out: float = side * 0.006
	_hexa(st, [
		Vector3(xa, lerpf(a_lo, a_hi, ya0), za), Vector3(xa + out, lerpf(a_lo, a_hi, ya0), za), Vector3(xa + out, lerpf(a_lo, a_hi, ya1), za), Vector3(xa, lerpf(a_lo, a_hi, ya1), za),
		Vector3(xb, lerpf(b_lo, b_hi, yb0), zb), Vector3(xb + out, lerpf(b_lo, b_hi, yb0), zb), Vector3(xb + out, lerpf(b_lo, b_hi, yb1), zb), Vector3(xb, lerpf(b_lo, b_hi, yb1), zb)])


## Sidepod (P) üst yüzünde şerit; x oranı 0 = iç kenar, 1 = dış kenar.
static func _pod_top_strip(st: SurfaceTool, p: Array, side: float, za: float, zb: float, xa0: float, xa1: float, xb0: float, xb1: float) -> void:
	za = clampf(za, p[0], p[1])
	zb = clampf(zb, p[0], p[1])
	if zb - za < 0.005:
		return
	var ka: float = (za - float(p[0])) / (float(p[1]) - float(p[0]))
	var kb: float = (zb - float(p[0])) / (float(p[1]) - float(p[0]))
	var ia: float = lerpf(p[2], p[6], ka)
	var oa: float = lerpf(p[3], p[7], ka)
	var ib: float = lerpf(p[2], p[6], kb)
	var ob: float = lerpf(p[3], p[7], kb)
	var ya: float = lerpf(p[5], p[9], ka) + 0.003
	var yb: float = lerpf(p[5], p[9], kb) + 0.003
	_hexa(st, [
		Vector3(side * lerpf(ia, oa, xa0), ya, za), Vector3(side * lerpf(ia, oa, xa1), ya, za), Vector3(side * lerpf(ia, oa, xa1), ya + 0.006, za), Vector3(side * lerpf(ia, oa, xa0), ya + 0.006, za),
		Vector3(side * lerpf(ib, ob, xb0), yb, zb), Vector3(side * lerpf(ib, ob, xb1), yb, zb), Vector3(side * lerpf(ib, ob, xb1), yb + 0.006, zb), Vector3(side * lerpf(ib, ob, xb0), yb + 0.006, zb)])


## Desen (vurgu rengi) katmanı: seçilen burun / sidepod / motor kapağı şekline oturur.
static func _pattern(st: SurfaceTool, p: int, n: int, s: int, e: int) -> void:
	var nose: Array = _nose_t(n)
	var cover: Array = _cover_t(e)
	var mono: Array = MONO_T
	var bodies: Array = [nose, mono, cover]
	var pods: Array = POD_P[clampi(s, 0, POD_P.size() - 1)]
	var main_pod: Array = pods[0]
	var sides: Array[float] = [-1.0, 1.0]
	match p:
		1:  # Orta yarış şeridi
			for t: Variant in bodies:
				_top_strip(st, t, t[0], t[1], -0.30, 0.30, -0.30, 0.30)
		2:  # Çift ince şerit
			for t: Variant in bodies:
				for sd: float in sides:
					_top_strip(st, t, t[0], t[1], sd * 0.14, sd * 0.30, sd * 0.14, sd * 0.30)
		3:  # Ön / arka iki ton
			_top_strip(st, nose, nose[0], nose[1], -1.0, 1.0, -1.0, 1.0)
			_top_strip(st, mono, mono[0], -0.95, -1.0, 1.0, -1.0, 1.0)
			for sd: float in sides:
				_side_strip(st, nose, sd, nose[0], nose[1], 0.0, 1.0, 0.0, 1.0)
				_side_strip(st, mono, sd, mono[0], -0.95, 0.0, 1.0, 0.0, 1.0)
		4:  # Alt / üst iki ton
			for sd: float in sides:
				for t: Variant in bodies:
					_side_strip(st, t, sd, t[0], t[1], 0.0, 0.45, 0.0, 0.45)
				for pod: Variant in pods:
					_pod_side_strip(st, pod, sd, pod[0], pod[1], 0.0, 0.5, 0.0, 0.5)
		5:  # Çapraz hız çizgisi
			for sd: float in sides:
				_pod_side_strip(st, main_pod, sd, main_pod[0], main_pod[1], 0.05, 0.28, 0.66, 0.90)
				_side_strip(st, cover, sd, 0.3, 1.8, 0.35, 0.55, 0.72, 0.95)
				_side_strip(st, mono, sd, -1.2, -0.5, 0.05, 0.22, 0.30, 0.50)
		6:  # Ok (chevron) şeritleri
			for z: float in [0.35, 0.85, 1.35]:
				for sd: float in sides:
					_top_strip(st, cover, z, z + 0.22, sd * 0.02, sd * 0.24, sd * 0.72, sd * 0.98)
			var nz: float = lerpf(nose[0], nose[1], 0.35)
			for sd: float in sides:
				_top_strip(st, nose, nz, nz + 0.22, sd * 0.02, sd * 0.30, sd * 0.70, sd * 1.0)
		7:  # Renk geçişi (arkaya doğru kalınlaşan bantlar)
			for i: int in range(6):
				var z0: float = -0.30 + 0.36 * float(i)
				var length: float = 0.05 + 0.05 * float(i)
				for t: Variant in [mono, cover]:
					_top_strip(st, t, z0, z0 + length, -1.0, 1.0, -1.0, 1.0)
					for sd: float in sides:
						_side_strip(st, t, sd, z0, z0 + length, 0.0, 1.0, 0.0, 1.0)
		8:  # Klasik kokpit bandı + burun ucu
			_top_strip(st, mono, -1.08, -0.55, -1.0, 1.0, -1.0, 1.0)
			for sd: float in sides:
				_side_strip(st, mono, sd, -1.08, -0.55, 0.0, 1.0, 0.0, 1.0)
			_top_strip(st, nose, nose[0], float(nose[0]) + 0.25, -1.0, 1.0, -1.0, 1.0)
		9:  # Şimşek çizgisi (zikzak)
			for sd: float in sides:
				var segs: int = 6
				for i: int in range(segs):
					var za: float = lerpf(main_pod[0], main_pod[1], float(i) / float(segs))
					var zb: float = lerpf(main_pod[0], main_pod[1], float(i + 1) / float(segs))
					var y_a: float = 0.62 if i % 2 == 0 else 0.30
					var y_b: float = 0.30 if i % 2 == 0 else 0.62
					_pod_side_strip(st, main_pod, sd, za, zb, y_a, y_a + 0.10, y_b, y_b + 0.10)
		10:  # Dijital kamuflaj (sabit tohumlu piksel bloklar)
			var rng: RandomNumberGenerator = RandomNumberGenerator.new()
			rng.seed = 1977 + n * 7 + s * 13 + e * 31
			for i: int in range(46):
				var t: Array = bodies[rng.randi_range(0, 2)]
				var zc: float = rng.randf_range(t[0], float(t[1]) - 0.12)
				var xc: float = rng.randf_range(-0.85, 0.55)
				var wfrac: float = rng.randf_range(0.18, 0.40)
				_top_strip(st, t, zc, zc + rng.randf_range(0.06, 0.14), xc, xc + wfrac, xc, xc + wfrac)
			for i: int in range(18):
				var sd: float = sides[i % 2]
				var zc2: float = rng.randf_range(main_pod[0], float(main_pod[1]) - 0.15)
				var yc: float = rng.randf_range(0.0, 0.75)
				_pod_side_strip(st, main_pod, sd, zc2, zc2 + rng.randf_range(0.08, 0.16), yc, yc + 0.22, yc, yc + 0.22)
		11:  # Yan hız bandı
			for sd: float in sides:
				_pod_side_strip(st, main_pod, sd, main_pod[0], main_pod[1], 0.35, 0.75, 0.35, 0.75)
				_side_strip(st, cover, sd, cover[0], 1.2, 0.35, 0.70, 0.35, 0.70)
		12:  # Kareli bayrak kuyruk
			var cols: int = 4
			for row: int in range(6):
				var z_a: float = 1.05 + 0.14 * float(row)
				for col: int in range(cols):
					if (row + col) % 2 == 0:
						continue
					var x0: float = -1.0 + 2.0 * float(col) / float(cols)
					var x1: float = -1.0 + 2.0 * float(col + 1) / float(cols)
					_top_strip(st, cover, z_a, z_a + 0.14, x0, x1, x0, x1)
		13:  # Dikey bantlar
			for z: float in [-2.10, -1.65, -1.10, 0.30, 0.80, 1.30]:
				for t: Variant in bodies:
					if z < float(t[0]) or z > float(t[1]):
						continue
					_top_strip(st, t, z, z + 0.08, -1.0, 1.0, -1.0, 1.0)
					for sd: float in sides:
						_side_strip(st, t, sd, z, z + 0.08, 0.0, 1.0, 0.0, 1.0)
		14:  # Kenar vurgusu
			for t: Variant in bodies:
				for sd: float in sides:
					_top_strip(st, t, t[0], t[1], sd * 0.86, sd * 1.0, sd * 0.86, sd * 1.0)
			for sd: float in sides:
				_pod_top_strip(st, main_pod, sd, main_pod[0], main_pod[1], 0.86, 1.0, 0.86, 1.0)
		_:
			# Düz renk: görünmez minik parça (boş mesh oluşmasın).
			_box(st, Vector3(0.001, 0.001, 0.001), Vector3(0.0, 0.4, 0.0))
