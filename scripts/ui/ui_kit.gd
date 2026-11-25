class_name UiKit
extends RefCounted
## F1 AutoRace PC — Yarış sahneleri için ortak arayüz yardımcıları (F1 telemetri teması).

const COLOR_BG: Color = Color(0.0667, 0.0745, 0.0941)
const COLOR_PANEL: Color = Color(0.1059, 0.1216, 0.1647, 0.90)
const COLOR_PANEL_SOLID: Color = Color(0.1059, 0.1216, 0.1647)
const COLOR_PANEL_LIGHT: Color = Color(0.1412, 0.1608, 0.2118)
const COLOR_ACCENT: Color = Color(0.8824, 0.0235, 0.0)
const COLOR_TEXT: Color = Color(0.93, 0.94, 0.96)
const COLOR_TEXT_DIM: Color = Color(0.58, 0.62, 0.70)
const COLOR_BORDER: Color = Color(0.20, 0.23, 0.30)
const COLOR_PLAYER: Color = Color(1.0, 0.84, 0.0)
const COLOR_PLAYER_TEXT: Color = Color(0.08, 0.08, 0.1)
const COLOR_SLIPSTREAM: Color = Color(0.25, 0.65, 1.0)
const COLOR_OVERTAKE: Color = Color(0.1, 0.9, 0.55)
const COLOR_BRAKE: Color = Color(1.0, 0.22, 0.18)
const COLOR_BLOCKED: Color = Color(1.0, 0.6, 0.1)
const COLOR_SUCCESS: Color = Color(0.2, 0.85, 0.45)
const COLOR_TRANSPARENT: Color = Color(0.0, 0.0, 0.0, 0.0)


static func make_style(bg_color: Color, radius: int = 8, border_color: Color = COLOR_TRANSPARENT, border_width: int = 0, pad_h: int = 12, pad_v: int = 8) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = bg_color
	style.set_corner_radius_all(radius)
	style.border_color = border_color
	style.set_border_width_all(border_width)
	style.content_margin_left = float(pad_h)
	style.content_margin_right = float(pad_h)
	style.content_margin_top = float(pad_v)
	style.content_margin_bottom = float(pad_v)
	style.anti_aliasing = true
	return style


static func make_label(text: String, font_size: int, color: Color, bold: bool = false) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if bold:
		label.add_theme_constant_override("outline_size", 1)
		label.add_theme_color_override("font_outline_color", color)
	return label


static func make_panel(bg_color: Color = COLOR_PANEL, radius: int = 10, pad_h: int = 14, pad_v: int = 12) -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", make_style(bg_color, radius, COLOR_BORDER, 1, pad_h, pad_v))
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	return panel


static func make_button(text: String, callback: Callable, accent: bool = false, font_size: int = 13, min_height: float = 34.0) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.custom_minimum_size = Vector2(0.0, min_height)
	var base: Color = COLOR_ACCENT if accent else COLOR_PANEL_LIGHT
	button.add_theme_stylebox_override("normal", make_style(base, 6, COLOR_BORDER, 0 if accent else 1, 12, 4))
	button.add_theme_stylebox_override("hover", make_style(base.lightened(0.15), 6, COLOR_ACCENT if not accent else Color.WHITE, 1, 12, 4))
	button.add_theme_stylebox_override("pressed", make_style(base.darkened(0.2), 6, COLOR_ACCENT, 1, 12, 4))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_font_size_override("font_size", font_size)
	button.add_theme_color_override("font_color", COLOR_TEXT if not accent else Color.WHITE)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)
	# Aşama 14: tüm menü düğmelerinde prosedürel tıklama sesi.
	button.pressed.connect(AudioManager.play_ui_click)
	button.pressed.connect(callback)
	return button


## Rozet: (panel, etiket) — durum değişince set_badge_active ile boyanır.
static func make_badge(text: String) -> PanelContainer:
	var badge: PanelContainer = PanelContainer.new()
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label: Label = make_label(text, 11, COLOR_TEXT_DIM, true)
	label.name = "Label"
	badge.add_child(label)
	set_badge_active(badge, false, COLOR_TEXT_DIM)
	return badge


static func set_badge_active(badge: PanelContainer, active: bool, color: Color) -> void:
	if badge.has_meta("active") and bool(badge.get_meta("active")) == active:
		return
	badge.set_meta("active", active)
	var label: Label = badge.get_node("Label") as Label
	if active:
		badge.add_theme_stylebox_override("panel", make_style(color, 5, COLOR_TRANSPARENT, 0, 9, 3))
		label.add_theme_color_override("font_color", Color(0.05, 0.05, 0.07))
		label.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.07))
	else:
		badge.add_theme_stylebox_override("panel", make_style(Color(0.1, 0.11, 0.14, 0.75), 5, COLOR_BORDER, 1, 9, 3))
		label.add_theme_color_override("font_color", COLOR_TEXT_DIM.darkened(0.25))
		label.add_theme_color_override("font_outline_color", COLOR_TEXT_DIM.darkened(0.25))


## Ekranın üst ortasında kısa, oynanışı kapatmayan bildirim ("+1 SOLLAMA", "YENİ TUR").
static func flash_message(container: Control, text: String, color: Color, duration: float = 1.3) -> void:
	if container == null or not container.is_inside_tree():
		return
	while container.get_child_count() >= 3:
		var oldest: Node = container.get_child(0)
		container.remove_child(oldest)
		oldest.queue_free()
	var panel: PanelContainer = PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style: StyleBoxFlat = make_style(Color(0.06, 0.07, 0.09, 0.88), 8, color, 0, 18, 6)
	style.border_width_bottom = 3
	panel.add_theme_stylebox_override("panel", style)
	var label: Label = make_label(text, 22, color, true)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(label)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.modulate = Color(1.0, 1.0, 1.0, 0.0)
	container.add_child(panel)
	var tween: Tween = panel.create_tween()
	tween.tween_property(panel, "modulate:a", 1.0, 0.15)
	tween.tween_interval(duration)
	tween.tween_property(panel, "modulate:a", 0.0, 0.35)
	tween.tween_callback(panel.queue_free)


## Yarış kronometresi: 0:14.82
static func format_race_time(seconds: float) -> String:
	var total_cs: int = maxi(roundi(seconds * 100.0), 0)
	var minutes: int = total_cs / 6000
	var secs: int = (total_cs / 100) % 60
	var cs: int = total_cs % 100
	return "%d:%02d.%02d" % [minutes, secs, cs]


## Tur süresi: 1:16.234 (süre yoksa "-:--.---")
static func format_lap_time(seconds: float) -> String:
	if seconds <= 0.0:
		return "-:--.---"
	var total_ms: int = roundi(seconds * 1000.0)
	var minutes: int = total_ms / 60000
	var secs: int = (total_ms / 1000) % 60
	var ms: int = total_ms % 1000
	return "%d:%02d.%03d" % [minutes, secs, ms]


## Uzun yarış süresi: 1:23:45.678 veya 45:12.345
static func format_total_time(seconds: float) -> String:
	var total_ms: int = maxi(roundi(seconds * 1000.0), 0)
	var hours: int = total_ms / 3600000
	var minutes: int = (total_ms / 60000) % 60
	var secs: int = (total_ms / 1000) % 60
	var ms: int = total_ms % 1000
	if hours > 0:
		return "%d:%02d:%02d.%03d" % [hours, minutes, secs, ms]
	return "%d:%02d.%03d" % [minutes, secs, ms]


static func format_number(value: int) -> String:
	var digits: String = str(absi(value))
	var result: String = ""
	var count: int = 0
	for i: int in range(digits.length() - 1, -1, -1):
		result = digits[i] + result
		count += 1
		if count % 3 == 0 and i > 0:
			result = "." + result
	return ("-" if value < 0 else "") + result


## Tam ekran, ortalanmış katman kökü (CanvasLayer altına eklenir).
static func make_full_rect_root() -> Control:
	var root: Control = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return root


## Ekranın üst ortası için bildirim kabı.
static func make_flash_container() -> VBoxContainer:
	var box: VBoxContainer = VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.alignment = BoxContainer.ALIGNMENT_BEGIN
	box.add_theme_constant_override("separation", 6)
	box.set_anchor(SIDE_LEFT, 0.5)
	box.set_anchor(SIDE_RIGHT, 0.5)
	box.offset_left = -260.0
	box.offset_right = 260.0
	box.offset_top = 118.0
	box.offset_bottom = 300.0
	return box
