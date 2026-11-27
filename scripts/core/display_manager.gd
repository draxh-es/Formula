class_name DisplayManager
extends RefCounted
## F1 AutoRace PC — Ekran / grafik ayarları (Aşama 15).
## window_mode: 0 Pencere, 1 Tam Ekran, 2 Kenarlıksız Pencere • quality: 0 Düşük, 1 Orta, 2 Yüksek.

const RESOLUTIONS: Array[String] = ["1280x720", "1366x768", "1600x900", "1920x1080", "2560x1440"]
const FPS_OPTIONS: Array[int] = [60, 120, 144, 180, 0]
const WINDOW_MODE_NAMES: Array[String] = ["Pencere", "Tam Ekran", "Kenarlıksız Pencere"]
const QUALITY_NAMES: Array[String] = ["Düşük", "Orta", "Yüksek"]
const DEFAULTS: Dictionary = {
	"window_mode": 0,
	"resolution": "1280x720",
	"vsync": true,
	"max_fps": 120,
	"quality": 1,
	"show_fps": false,
	"rear_mirror": true,
	## ses-efekt: hız + ses efektleri bayrağı (düşük donanım / online için kapatılabilir) ve görsel stil.
	"effects": true,
	"speed_fx_style": 0,
	## Otomatik yarış çizgisi (L tuşu): A/D basılı değilken oyuncu aracı yarış çizgisini izler.
	"auto_racing_line": false,
	## Savrulma (oversteer) sertliği: 0 Kapalı, 1 Hafif, 2 Gerçekçi (CarOversteer.Mode).
	"spin_mode": 1,
}


static func get_default_settings() -> Dictionary:
	return DEFAULTS.duplicate(true)


static func sanitize_settings(value: Variant) -> Dictionary:
	var result: Dictionary = get_default_settings()
	if not (value is Dictionary):
		return result
	var source: Dictionary = value
	result["window_mode"] = clampi(int(source.get("window_mode", 0)) if (source.get("window_mode", 0) is int or source.get("window_mode", 0) is float) else 0, 0, 2)
	var resolution: String = String(source.get("resolution", "1280x720")) if source.get("resolution", "") is String else "1280x720"
	result["resolution"] = resolution if RESOLUTIONS.has(resolution) else "1280x720"
	result["vsync"] = bool(source.get("vsync", true)) if source.get("vsync", true) is bool else true
	var fps: int = int(source.get("max_fps", 120)) if (source.get("max_fps", 120) is int or source.get("max_fps", 120) is float) else 120
	result["max_fps"] = fps if FPS_OPTIONS.has(fps) else 120
	result["quality"] = clampi(int(source.get("quality", 1)) if (source.get("quality", 1) is int or source.get("quality", 1) is float) else 1, 0, 2)
	result["show_fps"] = bool(source.get("show_fps", false)) if source.get("show_fps", false) is bool else false
	result["rear_mirror"] = bool(source.get("rear_mirror", true)) if source.get("rear_mirror", true) is bool else true
	result["effects"] = bool(source.get("effects", true)) if source.get("effects", true) is bool else true
	var style_value: Variant = source.get("speed_fx_style", 0)
	result["speed_fx_style"] = clampi(int(style_value), 0, 3) if (style_value is int or style_value is float) else 0
	result["auto_racing_line"] = bool(source.get("auto_racing_line", false)) if source.get("auto_racing_line", false) is bool else false
	var spin_value: Variant = source.get("spin_mode", 1)
	result["spin_mode"] = clampi(int(spin_value), 0, 2) if (spin_value is int or spin_value is float) else 1
	return result


static func parse_resolution(text: String) -> Vector2i:
	var parts: PackedStringArray = text.split("x")
	if parts.size() == 2 and parts[0].is_valid_int() and parts[1].is_valid_int():
		return Vector2i(parts[0].to_int(), parts[1].to_int())
	return Vector2i(1280, 720)


static func get_fps_label(fps: int) -> String:
	return "Sınırsız" if fps <= 0 else "%d FPS" % fps


## Ayarları pencereye ve render'a uygular. Headless (test) ortamında pencere işlemleri atlanır.
static func apply_display_settings(settings: Dictionary, window: Window) -> void:
	var s: Dictionary = sanitize_settings(settings)
	Engine.max_fps = int(s["max_fps"])
	var headless: bool = DisplayServer.get_name() == "headless"
	if not headless:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if bool(s["vsync"]) else DisplayServer.VSYNC_DISABLED)
		match int(s["window_mode"]):
			1:
				DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
			2:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
				DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
				var screen: Vector2i = DisplayServer.screen_get_size()
				DisplayServer.window_set_size(screen)
				DisplayServer.window_set_position(DisplayServer.screen_get_position())
			_:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
				DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
				var size: Vector2i = parse_resolution(String(s["resolution"]))
				var screen_size: Vector2i = DisplayServer.screen_get_size()
				size = Vector2i(mini(size.x, screen_size.x), mini(size.y, screen_size.y))
				DisplayServer.window_set_size(size)
				DisplayServer.window_set_position(DisplayServer.screen_get_position() + (screen_size - size) / 2)
	if window == null:
		return
	match int(s["quality"]):
		0:
			window.msaa_3d = Viewport.MSAA_DISABLED
			window.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
			window.scaling_3d_scale = 0.75
			RenderingServer.directional_shadow_atlas_set_size(1024, true)
		2:
			window.msaa_3d = Viewport.MSAA_4X
			window.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			window.scaling_3d_scale = 1.0
			RenderingServer.directional_shadow_atlas_set_size(4096, true)
		_:
			window.msaa_3d = Viewport.MSAA_2X
			window.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
			window.scaling_3d_scale = 1.0
			RenderingServer.directional_shadow_atlas_set_size(2048, true)
