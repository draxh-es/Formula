extends Node
## F1 AutoRace PC — Gamepad (oyun kolu) desteği (autoload "PadInput").
##
## • Son kullanılan girdi cihazını izler: kol mu, klavye/fare mi (`using_gamepad`, `device_changed`).
## • Kol kullanılırken menüler kolla gezilir: tüm butonlar odaklanabilir olur (UiKit butonları normalde
##   FOCUS_NONE), odakta parlak bir çerçeve görünür, odak yoksa / arkada kaldıysa en üstteki ekrandaki
##   uygun butona otomatik geçer. Fare / klavyeye dönünce odak bırakılır, eski davranış aynen sürer.
## • Fareyle tıklanan paneller (garaj parçaları, pilot kartları, lig kartları...) `make_clickable` ile
##   kolda da A ile seçilebilir.
## • Yarış sürerken otomatik odak kapalıdır (`focus_blocker` düğümü `pad_focus_blocked()` → true döndürür):
##   D-pad / A yarış girdisi olarak kalır, HUD butonlarına basılmaz.
## • `hint(action)` → ekranda gösterilecek tuş adı (klavye: "L", kol: "Y").
##
## Kol düzeni (Xbox adlarıyla; PlayStation: A=✕, B=○, X=□, Y=△):
##   Sol çubuk / D-pad ←→ direksiyon (analog), RT Atak, LT Yavaşla, X ERS, Y Oto çizgi, LB Pit,
##   RB Pilot yolu, Back Araç analizi, Start Duraklat; menüde A seç, B geri.

signal device_changed(using_gamepad: bool)

const AXIS_WAKE: float = 0.45
const FOCUS_CHECK_INTERVAL: float = 0.12
const RING_COLOR: Color = Color(1.0, 0.86, 0.25)

## Ekrandaki tuş adları: [klavye, kol].
const HINTS: Dictionary = {
	"steer": ["A/D", "Sol Çubuk"],
	"attack": ["W", "RT"],
	"slow_down": ["S", "LT"],
	"ers_boost": ["Q", "X"],
	"auto_racing_line": ["L", "Y"],
	"pit_request": ["P", "LB"],
	"pilot_path": ["F4", "RB"],
	"car_analysis": ["F3", "Back"],
	"standings": ["TAB", "—"],
	"pause_race": ["ESC", "Start"],
	"accept": ["Enter", "A"],
	"back": ["ESC", "B"],
	"reroll": ["R", "Y"],
	"restart_lap": ["R", "Y"],
}

var using_gamepad: bool = false
## Yarış sahnesi: `pad_focus_blocked() -> bool` metodu olan düğüm (serbest kalınca otomatik null sayılır).
var focus_blocker: Node = null

var _focus_timer: float = 0.0
var _ring_style: StyleBoxFlat = null
## Son odaklanan düğümün "pad_key" meta'sı: ekran yeniden kurulunca (parça / pilot kartları) aynı öğeye dönülür.
var _last_focus_key: String = ""
var _prev_focus: Control = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().node_added.connect(_on_node_added)
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	get_viewport().gui_focus_changed.connect(_on_focus_changed)
	# Godot varsayılanında ui_accept / ui_cancel'da kol tuşu yok: A = seç, B = geri.
	_add_joy_button("ui_accept", JOY_BUTTON_A)
	_add_joy_button("ui_cancel", JOY_BUTTON_B)


func _add_joy_button(action: String, button: int) -> void:
	if not InputMap.has_action(action):
		return
	for existing: InputEvent in InputMap.action_get_events(action):
		if existing is InputEventJoypadButton and (existing as InputEventJoypadButton).button_index == button:
			return
	var event: InputEventJoypadButton = InputEventJoypadButton.new()
	event.button_index = button as JoyButton
	event.device = -1
	InputMap.action_add_event(action, event)


func _on_focus_changed(control: Control) -> void:
	if not using_gamepad or control == null:
		return
	if control.has_meta("pad_key"):
		_last_focus_key = String(control.get_meta("pad_key"))
	AudioManager.play_ui_hover()
	_validate_focus.call_deferred(control)


## D-pad gezinmesi açık pencerenin arkasındaki bir butona kaçtıysa önceki geçerli odağa geri dön.
func _validate_focus(control: Control) -> void:
	if not is_instance_valid(control) or not control.has_focus() or _is_blocked():
		return
	var candidates: Array[Control] = _get_candidates()
	if candidates.is_empty() or candidates.has(control):
		_prev_focus = control
		return
	if is_instance_valid(_prev_focus) and candidates.has(_prev_focus):
		_prev_focus.grab_focus()
	else:
		control.release_focus()
		_ensure_focus()


func _on_joy_connection_changed(_device: int, connected: bool) -> void:
	if not connected and Input.get_connected_joypads().is_empty() and using_gamepad:
		_set_gamepad(false)


# ==============================================================================
# CİHAZ ALGILAMA
# ==============================================================================
func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton:
		if (event as InputEventJoypadButton).pressed:
			_set_gamepad(true)
	elif event is InputEventJoypadMotion:
		if absf((event as InputEventJoypadMotion).axis_value) > AXIS_WAKE:
			_set_gamepad(true)
	elif event is InputEventKey or event is InputEventMouseButton:
		if event.is_pressed():
			_set_gamepad(false)
	elif event is InputEventMouseMotion:
		if (event as InputEventMouseMotion).relative.length() > 6.0:
			_set_gamepad(false)


func _set_gamepad(active: bool) -> void:
	if using_gamepad == active:
		return
	using_gamepad = active
	if active:
		_apply_focus_mode_to_tree(get_tree().root)
		_focus_timer = 0.0
	else:
		var owner_control: Control = get_viewport().gui_get_focus_owner()
		if owner_control != null:
			owner_control.release_focus()
	device_changed.emit(active)


## Ekranda gösterilecek tuş adı (cihaza göre).
func hint(action: String) -> String:
	var pair: Array = HINTS.get(action, [action, action])
	return String(pair[1] if using_gamepad else pair[0])


# ==============================================================================
# ODAK (menüler)
# ==============================================================================
func _on_node_added(node: Node) -> void:
	if node is ScrollContainer:
		(node as ScrollContainer).follow_focus = true
	if using_gamepad and node is Control:
		_prepare_control(node as Control)


func _apply_focus_mode_to_tree(root: Node) -> void:
	if root is Control:
		_prepare_control(root as Control)
	for child: Node in root.get_children():
		_apply_focus_mode_to_tree(child)


## Kol modunda buton / tıklanabilir paneli odaklanabilir yapar ve odak çerçevesi verir.
func _prepare_control(control: Control) -> void:
	if control.has_meta("pad_skip"):
		return
	if control is BaseButton:
		if control.focus_mode == Control.FOCUS_NONE:
			control.focus_mode = Control.FOCUS_ALL
		if control is Button and not control.has_meta("pad_ring"):
			control.set_meta("pad_ring", true)
			control.add_theme_stylebox_override("focus", _make_ring_for(control as Button))
	elif control.has_meta("pad_clickable"):
		control.focus_mode = Control.FOCUS_ALL


func _make_ring_for(button: Button) -> StyleBoxFlat:
	if _ring_style == null:
		_ring_style = StyleBoxFlat.new()
		_ring_style.draw_center = false
		_ring_style.set_border_width_all(2)
		_ring_style.border_color = RING_COLOR
		_ring_style.set_corner_radius_all(4)
		_ring_style.set_expand_margin_all(3.0)
		_ring_style.shadow_color = Color(RING_COLOR.r, RING_COLOR.g, RING_COLOR.b, 0.35)
		_ring_style.shadow_size = 6
	# Eğik F1 butonlarında çerçeve de aynı eğimde.
	var normal: StyleBox = button.get_theme_stylebox("normal")
	if normal is StyleBoxFlat and not is_zero_approx((normal as StyleBoxFlat).skew.x):
		var ring: StyleBoxFlat = _ring_style.duplicate() as StyleBoxFlat
		ring.skew = (normal as StyleBoxFlat).skew
		return ring
	return _ring_style


## Fareyle tıklanan bir paneli (PanelContainer vb.) kolda da seçilebilir yapar: odaklanınca çerçeve, A ile callback.
func make_clickable(control: Control, callback: Callable) -> void:
	control.set_meta("pad_clickable", true)
	if using_gamepad:
		control.focus_mode = Control.FOCUS_ALL
	var ring: Panel = Panel.new()
	ring.name = "PadRing"
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ring.offset_left = -3.0
	ring.offset_top = -3.0
	ring.offset_right = 3.0
	ring.offset_bottom = 3.0
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.draw_center = false
	style.set_border_width_all(3)
	style.border_color = RING_COLOR
	style.set_corner_radius_all(8)
	ring.add_theme_stylebox_override("panel", style)
	ring.visible = false
	ring.top_level = false
	# PanelContainer çocukları kaplar; çerçeve en üstte çizilsin diye ayrı bir Control kökü altında tutulur.
	var holder: Control = Control.new()
	holder.name = "PadRingHolder"
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.set_meta("pad_skip", true)
	holder.z_index = 2
	control.add_child(holder)
	holder.add_child(ring)
	var sync: Callable = func() -> void:
		if is_instance_valid(holder):
			holder.position = Vector2.ZERO
			holder.size = control.size
	control.resized.connect(sync)
	sync.call()
	control.focus_entered.connect(func() -> void: ring.visible = true)
	control.focus_exited.connect(func() -> void: ring.visible = false)
	control.gui_input.connect(func(event: InputEvent) -> void:
		if event.is_action_pressed("ui_accept") and not event.is_echo() and control.has_focus():
			control.accept_event()
			AudioManager.play_ui_click()
			callback.call())


func _process(delta: float) -> void:
	if not using_gamepad:
		return
	_focus_timer -= delta
	if _focus_timer > 0.0:
		return
	_focus_timer = FOCUS_CHECK_INTERVAL
	_ensure_focus()


func _is_blocked() -> bool:
	if focus_blocker == null:
		return false
	if not is_instance_valid(focus_blocker) or not focus_blocker.is_inside_tree():
		focus_blocker = null
		return false
	return bool(focus_blocker.call("pad_focus_blocked"))


## Odak yoksa ya da odaklı düğüm gizlendiyse / üstte yeni bir ekran açıldıysa en uygun düğüme odaklan.
func _ensure_focus() -> void:
	var viewport: Viewport = get_viewport()
	var current: Control = viewport.gui_get_focus_owner()
	if _is_blocked():
		if current != null:
			current.release_focus()
		return
	var candidates: Array[Control] = _get_candidates()
	if candidates.is_empty():
		if current != null and not _is_usable(current):
			current.release_focus()
		return
	var top_layer: int = -1000000
	for c: Control in candidates:
		top_layer = maxi(top_layer, _layer_of(c))
	if current != null and candidates.has(current) and _layer_of(current) >= top_layer:
		return
	var best: Control = null
	var best_score: int = -1
	for c: Control in candidates:
		if _layer_of(c) != top_layer:
			continue
		var score: int = 0
		var kind: int = int(c.get_meta("ui_kind", -1))
		if kind == GameTheme.Kind.PRIMARY or kind == GameTheme.Kind.GOLD:
			score = 2
		if c.has_meta("pad_default"):
			score = 3
		if not _last_focus_key.is_empty() and String(c.get_meta("pad_key", "")) == _last_focus_key:
			score = 4
		if best == null or score > best_score:
			best = c
			best_score = score
	if best != null:
		best.grab_focus()


func _get_candidates() -> Array[Control]:
	var out: Array[Control] = []
	_collect_candidates(get_tree().root, out)
	# Yalnızca en üst katmandakiler (üstte açık pencere varsa alttakiler seçilemez).
	var top_layer: int = -1000000
	for c: Control in out:
		top_layer = maxi(top_layer, _layer_of(c))
	return out.filter(func(c: Control) -> bool: return _layer_of(c) == top_layer)


func _collect_candidates(node: Node, out: Array[Control]) -> void:
	if node is CanvasItem and not (node as CanvasItem).visible:
		return
	if node is Control:
		var control: Control = node as Control
		if _is_screen_blocker(control):
			# Tam ekran, fareyi tutan katman (açılır pencere / overlay): aynı katmanda ondan ÖNCE
			# çizilen (arkasında kalan) düğümler seçilemez.
			var layer: int = _layer_of(control)
			for i: int in range(out.size() - 1, -1, -1):
				if _layer_of(out[i]) == layer:
					out.remove_at(i)
		if _is_usable(control):
			out.append(control)
	for child: Node in node.get_children():
		_collect_candidates(child, out)


func _is_screen_blocker(control: Control) -> bool:
	if control.mouse_filter != Control.MOUSE_FILTER_STOP or control is BaseButton:
		return false
	var view: Rect2 = control.get_viewport_rect()
	var rect: Rect2 = control.get_global_rect()
	return rect.size.x >= view.size.x * 0.98 and rect.size.y >= view.size.y * 0.98


func _is_usable(control: Control) -> bool:
	if not is_instance_valid(control) or not control.is_visible_in_tree() or control.has_meta("pad_skip"):
		return false
	if control.focus_mode == Control.FOCUS_NONE:
		return false
	if control is BaseButton:
		if (control as BaseButton).disabled:
			return false
	elif not control.has_meta("pad_clickable"):
		return false
	if control.modulate.a < 0.05:
		return false
	return control.get_global_rect().intersects(control.get_viewport_rect())


func _layer_of(control: Control) -> int:
	var node: Node = control
	while node != null:
		if node is CanvasLayer:
			return (node as CanvasLayer).layer
		node = node.get_parent()
	return 0
