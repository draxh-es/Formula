class_name GameTheme
extends RefCounted
## F1 AutoRace PC — Oyun arayüzü görsel dili (harici dosya YOK).
##
## • Yazı tipi: Windows'ta yerleşik "Bahnschrift" (F1 yayın grafiklerine yakın DIN tarzı), yoksa Segoe UI / Arial.
##   SystemFont ile koddan yüklenir; kalın / başlık varyantları FontVariation (wght / wdth eksenleri).
## • Butonlar: F1 tarzı eğik kesimli (StyleBoxFlat.skew), ana eylem kırmızı + alt pah + parlama,
##   ikincil koyu + ince çerçeve. Animasyon ve sesleri UiFx autoload'u tüm butonlara otomatik ekler.
## • Kök pencereye uygulanan Theme: varsayılan yazı tipi, kaydırma çubukları, açılır menü, ipucu, onay kutusu.

const FONT_NAMES: PackedStringArray = ["Bahnschrift", "Segoe UI", "Arial"]

const COLOR_BG: Color = Color(0.0667, 0.0745, 0.0941)
const COLOR_PANEL: Color = Color(0.1059, 0.1216, 0.1647)
const COLOR_PANEL_LIGHT: Color = Color(0.1412, 0.1608, 0.2118)
const COLOR_ACCENT: Color = Color(0.8824, 0.0235, 0.0)
const COLOR_ACCENT_DARK: Color = Color(0.55, 0.0, 0.0)
const COLOR_TEXT: Color = Color(0.93, 0.94, 0.96)
const COLOR_TEXT_DIM: Color = Color(0.58, 0.62, 0.70)
const COLOR_BORDER: Color = Color(0.20, 0.23, 0.30)
const COLOR_GOLD: Color = Color(1.0, 0.78, 0.20)

## Eğik kesim oranı (yükseklik başına yatay kayma). Ana butonlarda biraz daha belirgin.
const SKEW_PRIMARY: float = 0.22
const SKEW_SECONDARY: float = 0.14

enum Kind { PRIMARY, SECONDARY, GHOST, GOLD }

static var _regular: Font = null
static var _bold: Font = null
static var _title: Font = null
static var _theme: Theme = null


static func get_font() -> Font:
	if _regular == null:
		var font: SystemFont = SystemFont.new()
		font.font_names = FONT_NAMES
		font.font_weight = 400
		font.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		font.hinting = TextServer.HINTING_LIGHT
		font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
		_regular = font
	return _regular


## Kalın (yarı kalın) — eski "ince kontur" kalınlık hilesinin yerine.
static func get_bold_font() -> Font:
	if _bold == null:
		_bold = _make_variation(650, 100)
	return _bold


## Başlık: kalın + dar (condensed) — F1 grafik başlıkları gibi.
static func get_title_font() -> Font:
	if _title == null:
		_title = _make_variation(700, 80)
	return _title


static func _make_variation(weight: int, width: int) -> Font:
	var variation: FontVariation = FontVariation.new()
	variation.base_font = get_font()
	variation.variation_opentype = {
		TextServerManager.get_primary_interface().name_to_tag("wght"): weight,
		TextServerManager.get_primary_interface().name_to_tag("wdth"): width,
	}
	# Değişken eksen yoksa (Bahnschrift bulunamadı) yapay kalınlık.
	variation.variation_embolden = 0.0
	return variation


static func make_style(bg: Color, radius: int = 6, border: Color = Color(0, 0, 0, 0), border_width: int = 0, pad_h: int = 14, pad_v: int = 6) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = bg
	style.set_corner_radius_all(radius)
	style.border_color = border
	style.set_border_width_all(border_width)
	style.content_margin_left = float(pad_h)
	style.content_margin_right = float(pad_h)
	style.content_margin_top = float(pad_v)
	style.content_margin_bottom = float(pad_v)
	style.anti_aliasing = true
	return style


## Eğik kesimli buton stilleri: normal / hover / pressed / disabled / focus.
static func apply_button_style(button: Button, kind: int = Kind.SECONDARY, base_override: Color = Color(0, 0, 0, 0)) -> void:
	var base: Color
	var border: Color
	var text: Color = COLOR_TEXT
	var skew: float = SKEW_SECONDARY
	match kind:
		Kind.PRIMARY:
			base = COLOR_ACCENT
			border = Color(1.0, 0.45, 0.4)
			text = Color.WHITE
			skew = SKEW_PRIMARY
		Kind.GOLD:
			base = Color(0.85, 0.62, 0.08)
			border = Color(1.0, 0.9, 0.5)
			text = Color(0.10, 0.07, 0.02)
			skew = SKEW_PRIMARY
		Kind.GHOST:
			base = Color(0.0, 0.0, 0.0, 0.0)
			border = COLOR_BORDER
		_:
			base = COLOR_PANEL_LIGHT
			border = COLOR_BORDER
	if base_override.a > 0.0:
		base = base_override
	var pad_h: int = 18 if kind == Kind.PRIMARY or kind == Kind.GOLD else 14
	var normal: StyleBoxFlat = make_style(base, 3, border, 0, pad_h, 6)
	normal.skew = Vector2(skew, 0.0)
	if kind == Kind.PRIMARY or kind == Kind.GOLD:
		# Alt pah: koyu alt kenar → basılabilir, kabarık görünüm.
		normal.border_width_bottom = 3
		normal.border_color = base.darkened(0.45)
	else:
		normal.set_border_width_all(1)
		normal.border_color = border
	var hover: StyleBoxFlat = normal.duplicate() as StyleBoxFlat
	hover.bg_color = base.lightened(0.14) if base.a > 0.0 else Color(1, 1, 1, 0.06)
	if kind == Kind.PRIMARY or kind == Kind.GOLD:
		hover.shadow_color = Color(base.r, base.g, base.b, 0.55)
		hover.shadow_size = 10
	else:
		hover.border_color = COLOR_ACCENT
	var pressed: StyleBoxFlat = normal.duplicate() as StyleBoxFlat
	pressed.bg_color = base.darkened(0.18) if base.a > 0.0 else Color(1, 1, 1, 0.10)
	pressed.border_width_bottom = 1
	pressed.content_margin_top = normal.content_margin_top + 2.0
	pressed.content_margin_bottom = maxf(normal.content_margin_bottom - 2.0, 0.0)
	var disabled: StyleBoxFlat = normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(0.13, 0.14, 0.18, 0.85)
	disabled.border_color = Color(0.2, 0.22, 0.27)
	disabled.shadow_size = 0
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("hover_pressed", pressed)
	button.add_theme_stylebox_override("disabled", disabled)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_color_override("font_color", text)
	button.add_theme_color_override("font_hover_color", Color.WHITE if kind != Kind.GOLD else text)
	button.add_theme_color_override("font_pressed_color", Color.WHITE if kind != Kind.GOLD else text)
	button.add_theme_color_override("font_hover_pressed_color", Color.WHITE if kind != Kind.GOLD else text)
	button.add_theme_color_override("font_disabled_color", Color(0.45, 0.48, 0.55))
	button.add_theme_font_override("font", get_bold_font())
	button.set_meta("ui_kind", kind)


## Kök pencereye uygulanacak tema (bir kez kurulur).
static func get_theme() -> Theme:
	if _theme != null:
		return _theme
	var theme: Theme = Theme.new()
	theme.default_font = get_font()
	theme.default_font_size = 14

	theme.set_color("font_color", "Label", COLOR_TEXT)
	# Not: pencere temasındaki default_font, tür bazlı aramada kullanılmaz → yazı tipini her türe açıkça ver.
	for type_name: String in ["Label", "LineEdit", "TextEdit", "PopupMenu", "TooltipLabel", "ItemList", "Tree",
			"TabBar", "TabContainer", "ProgressBar", "SpinBox", "CodeEdit", "GraphNode"]:
		theme.set_font("font", type_name, get_font())
	theme.set_font("normal_font", "RichTextLabel", get_font())
	theme.set_font("bold_font", "RichTextLabel", get_bold_font())

	# Varsayılan buton (özel stil verilmemiş tüm Button / OptionButton / MenuButton).
	var probe: Button = Button.new()
	apply_button_style(probe, Kind.SECONDARY)
	for type_name: String in ["Button", "OptionButton", "MenuButton"]:
		for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			theme.set_stylebox(state, type_name, probe.get_theme_stylebox(state))
		theme.set_color("font_color", type_name, COLOR_TEXT)
		theme.set_color("font_hover_color", type_name, Color.WHITE)
		theme.set_color("font_pressed_color", type_name, Color.WHITE)
		theme.set_font("font", type_name, get_bold_font())
	probe.free()

	# Açılır menü.
	var popup: StyleBoxFlat = make_style(Color(0.09, 0.10, 0.13, 0.98), 4, COLOR_BORDER, 1, 8, 6)
	theme.set_stylebox("panel", "PopupMenu", popup)
	var popup_hover: StyleBoxFlat = make_style(COLOR_ACCENT, 2, Color(0, 0, 0, 0), 0, 8, 4)
	theme.set_stylebox("hover", "PopupMenu", popup_hover)
	theme.set_color("font_color", "PopupMenu", COLOR_TEXT)
	theme.set_color("font_hover_color", "PopupMenu", Color.WHITE)

	# İpucu.
	theme.set_stylebox("panel", "TooltipPanel", make_style(Color(0.06, 0.07, 0.09, 0.96), 4, COLOR_ACCENT, 1, 10, 6))
	theme.set_color("font_color", "TooltipLabel", COLOR_TEXT)

	# İnce, oyun tarzı kaydırma çubukları.
	for bar: String in ["VScrollBar", "HScrollBar"]:
		var track: StyleBoxFlat = make_style(Color(1, 1, 1, 0.03), 3, Color(0, 0, 0, 0), 0, 3, 3)
		var grabber: StyleBoxFlat = make_style(Color(0.35, 0.38, 0.46, 0.8), 3, Color(0, 0, 0, 0), 0, 3, 3)
		var grabber_hot: StyleBoxFlat = make_style(COLOR_ACCENT, 3, Color(0, 0, 0, 0), 0, 3, 3)
		theme.set_stylebox("scroll", bar, track)
		theme.set_stylebox("scroll_focus", bar, track)
		theme.set_stylebox("grabber", bar, grabber)
		theme.set_stylebox("grabber_highlight", bar, grabber_hot)
		theme.set_stylebox("grabber_pressed", bar, grabber_hot)

	# Onay kutuları / anahtarlar.
	for type_name: String in ["CheckBox", "CheckButton"]:
		theme.set_color("font_color", type_name, COLOR_TEXT)
		theme.set_color("font_hover_color", type_name, Color.WHITE)
		theme.set_color("font_pressed_color", type_name, COLOR_TEXT)
		theme.set_font("font", type_name, get_bold_font())

	# Metin kutusu.
	var edit: StyleBoxFlat = make_style(Color(0.07, 0.08, 0.10), 3, COLOR_BORDER, 1, 10, 6)
	theme.set_stylebox("normal", "LineEdit", edit)
	var edit_focus: StyleBoxFlat = make_style(Color(0.07, 0.08, 0.10), 3, COLOR_ACCENT, 1, 10, 6)
	theme.set_stylebox("focus", "LineEdit", edit_focus)
	_theme = theme
	return theme
