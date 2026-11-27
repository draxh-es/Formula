extends Node
## F1 AutoRace PC — Oyun arayüzü efektleri (autoload "UiFx").
##
## • Kök pencereye GameTheme uygular (Bahnschrift yazı tipi, kaydırma çubukları, açılır menü...).
## • Sahneye eklenen HER Button'a otomatik: üzerine gelince hafif büyüme + yumuşak ses, basınca içe basılma,
##   bırakınca yaylanma; ana eylem butonlarında (GameTheme.Kind.PRIMARY / GOLD) onay sesi.
##   Buton "ui_no_fx" meta'sı taşıyorsa dokunulmaz.
## • Yardımcılar: ekran giriş animasyonu (enter), sayarak artan sayı (count_up), dikkat çekme (pulse).

const HOVER_GROW_PX: float = 5.0          # büyüme en fazla bu kadar piksel (geniş butonlar az büyür)
const HOVER_MAX_SCALE: float = 1.045
const PRESS_SCALE: float = 0.95
const ANIM_TIME: float = 0.09


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().root.theme = GameTheme.get_theme()
	get_tree().node_added.connect(_on_node_added)


func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		_attach_button_fx(node as BaseButton)


func _attach_button_fx(button: BaseButton) -> void:
	if button.has_meta("ui_fx_attached") or button.has_meta("ui_no_fx"):
		return
	button.set_meta("ui_fx_attached", true)
	if button.mouse_default_cursor_shape == Control.CURSOR_ARROW:
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.mouse_entered.connect(_on_hover.bind(button, true))
	button.mouse_exited.connect(_on_hover.bind(button, false))
	button.pressed.connect(_on_pressed.bind(button))
	# Ölçek animasyonu yalnızca düz butonlarda (onay kutusu / anahtar / sekme sabit kalır).
	if button is CheckBox or button is CheckButton or button.has_meta("ui_tab"):
		return
	button.button_down.connect(_scale_to.bind(button, PRESS_SCALE, 0.05))
	button.button_up.connect(func() -> void:
		_scale_to(button, _hover_scale(button) if button.is_hovered() else 1.0, 0.12))
	button.resized.connect(func() -> void: button.pivot_offset = button.size * 0.5)
	button.pivot_offset = button.size * 0.5


func _hover_scale(button: BaseButton) -> float:
	var width: float = maxf(button.size.x, 1.0)
	return minf(HOVER_MAX_SCALE, 1.0 + HOVER_GROW_PX * 2.0 / width)


func _on_hover(button: BaseButton, entered: bool) -> void:
	if not is_instance_valid(button) or button.disabled:
		return
	if entered:
		AudioManager.play_ui_hover()
	if button is CheckBox or button is CheckButton or button.has_meta("ui_tab"):
		return
	_scale_to(button, _hover_scale(button) if entered else 1.0, ANIM_TIME)


func _on_pressed(button: BaseButton) -> void:
	if not is_instance_valid(button):
		return
	var kind: int = int(button.get_meta("ui_kind", GameTheme.Kind.SECONDARY))
	if kind == GameTheme.Kind.PRIMARY or kind == GameTheme.Kind.GOLD:
		AudioManager.play_ui_confirm()
	else:
		AudioManager.play_ui_click()


func _scale_to(control: Control, target: float, duration: float) -> void:
	if not is_instance_valid(control) or not control.is_inside_tree():
		return
	control.pivot_offset = control.size * 0.5
	var previous: Variant = control.get_meta("ui_fx_tween") if control.has_meta("ui_fx_tween") else null
	if previous is Tween and (previous as Tween).is_valid():
		(previous as Tween).kill()
	var tween: Tween = control.create_tween()
	tween.set_trans(Tween.TRANS_BACK if target > 1.0 else Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(control, "scale", Vector2(target, target), duration)
	control.set_meta("ui_fx_tween", tween)


# ==============================================================================
# YARDIMCILAR
# ==============================================================================
## Ekran / panel girişi: saydamdan belirir ve hafifçe kayarak yerine oturur.
## Konteyner içindeki düğümlerde konum düzeni bozulmasın diye kaydırma yerine yalnızca saydamlık + ölçek kullanılır.
func enter(control: Control, delay: float = 0.0, duration: float = 0.22) -> void:
	if control == null:
		return
	control.modulate.a = 0.0
	var tween: Tween = control.create_tween()
	if delay > 0.0:
		tween.tween_interval(delay)
	tween.tween_property(control, "modulate:a", 1.0, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## Kartların sırayla belirmesi (her biri biraz gecikmeli).
func enter_staggered(controls: Array, step: float = 0.04, duration: float = 0.2) -> void:
	var delay: float = 0.0
	for item: Variant in controls:
		if item is Control:
			enter(item as Control, delay, duration)
			delay += step


## Sayarak artan / azalan sayı (para, ödül, PR). formatter: int → String (null ise binlik ayraç).
func count_up(label: Label, from_value: int, to_value: int, duration: float = 0.6, prefix: String = "", suffix: String = "", tick_sound: bool = false) -> Tween:
	if label == null:
		return null
	var previous: Variant = label.get_meta("ui_count_tween") if label.has_meta("ui_count_tween") else null
	if previous is Tween and (previous as Tween).is_valid():
		(previous as Tween).kill()
	label.set_meta("ui_count_last_tick", -1)
	var tween: Tween = label.create_tween()
	tween.tween_method(func(value: float) -> void:
		if not is_instance_valid(label):
			return
		var shown: int = roundi(value)
		label.text = prefix + UiKit.format_number(shown) + suffix
		if tick_sound:
			var step: int = int(Time.get_ticks_msec() / 60)
			if step != int(label.get_meta("ui_count_last_tick", -1)):
				label.set_meta("ui_count_last_tick", step)
				AudioManager.play_ui_tick(),
		float(from_value), float(to_value), duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	label.set_meta("ui_count_tween", tween)
	return tween


## Dikkat çekme: kısa büyüyüp küçülme.
func pulse(control: Control, amount: float = 1.12, duration: float = 0.28) -> void:
	if control == null or not control.is_inside_tree():
		return
	control.pivot_offset = control.size * 0.5
	var tween: Tween = control.create_tween()
	tween.tween_property(control, "scale", Vector2(amount, amount), duration * 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(control, "scale", Vector2.ONE, duration * 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
