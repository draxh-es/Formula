class_name CarAnalysisPanel
extends PanelContainer
## F1 AutoRace PC — Araç Analizi paneli (oyun tasarımı aracı, yarışta F3).
## CarAnalysis.build(car) çıktısını gösterir: her özellik için taban → şu anki değer (% fark) ve değişikliğe
## katkı veren kaynaklar (Parça, Pilot, Kart, Lastik, Sınır...). Yalnızca 1.0'dan farklı katkılar listelenir;
## SINIR (tavana takılan, etkisiz kalan bonus) kırmızı gösterilir. Altta pilot pasifleri, toplanan kartlar ve
## süreli etkiler. Saniyede 4 kez yenilenir (yalnızca görünürken).

## Oturum boyunca açık / kapalı tercihi (yarıştan yarışa korunur).
static var remember_visible: bool = false

const REFRESH_INTERVAL: float = 0.25
const C_UP: String = "#4ade80"
const C_DOWN: String = "#f87171"
const C_DIM: String = "#94a3b8"
const C_GOLD: String = "#fbbf24"
const C_BLUE: String = "#60a5fa"

var _car: F1Car = null
var _text: RichTextLabel
var _timer: float = 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style: StyleBoxFlat = GameTheme.make_style(Color(0.04, 0.05, 0.07, 0.9), 6, Color(0.25, 0.6, 1.0), 0, 14, 10)
	style.border_width_left = 4
	add_theme_stylebox_override("panel", style)
	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.fit_content = true
	_text.scroll_active = false
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.custom_minimum_size = Vector2(560, 0)
	_text.add_theme_font_size_override("normal_font_size", 12)
	_text.add_theme_constant_override("line_separation", 1)
	_text.add_theme_font_size_override("bold_font_size", 13)
	add_child(_text)


func set_car(car: F1Car) -> void:
	_car = car
	_refresh()


func _process(delta: float) -> void:
	if not visible or _car == null:
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer = REFRESH_INTERVAL
		_refresh()


func _refresh() -> void:
	if _car == null or not is_instance_valid(_car):
		return
	var data: Dictionary = CarAnalysis.build(_car)
	var lines: PackedStringArray = []
	var driver: Dictionary = DriverDatabase.get_driver_by_id(String(data.get("driver_id", "")))
	lines.append("[b][color=%s]ARAÇ ANALİZİ[/color][/b]  [color=%s]F3 kapat  •  fizikte kullanılan değerler[/color]" % [C_BLUE, C_DIM])
	var card_timed: Array[Dictionary] = _car.card_manager.get_active_timed_effects() if _car.card_manager != null else []
	lines.append("[color=%s]Pilot: %s  •  genel bonus %+.1f%%  •  kart: %d  •  süreli: %d[/color]" % [C_DIM, String(driver.get("name", "-")),
		float(data.get("driver_all", 0.0)) * 100.0, (data["cards"] as Array).size(), card_timed.size() + (data["timed"] as Array).size()])
	# Her özellik tek satır: ad, taban → şu an (%), sonra yalnızca etkisi olan kaynaklar.
	var neutral: PackedStringArray = []
	for row: Dictionary in data["rows"]:
		var chips: String = _format_factors(row)
		if chips.is_empty() and absf(float(row["total"]) - float(row["base"])) < 0.0005 * maxf(absf(float(row["base"])), 1.0):
			neutral.append(String(row["name"]))
			continue
		lines.append(_format_row(row) + ("   " + chips if not chips.is_empty() else ""))
	if not neutral.is_empty():
		lines.append("[color=%s]Değişmeyen: %s[/color]" % [C_DIM, ", ".join(neutral)])
	lines.append("[b]PİLOT PASİFLERİ[/b]  [color=%s]%s[/color]" % [C_DIM, "  •  ".join(data["passives"])])
	var cards: Array = data["cards"]
	if not cards.is_empty():
		var names: PackedStringArray = []
		for card: Variant in cards:
			var entry: Dictionary = card
			names.append("%s (%s)" % [String(entry.get("name", entry.get("id", ""))), String(entry.get("rarity_label", ""))])
		lines.append("[b]KARTLAR[/b]  [color=%s]%s[/color]" % [C_DIM, ", ".join(names)])
	var timed_texts: PackedStringArray = []
	for effect: Dictionary in card_timed:
		timed_texts.append("%s hız %+.1f%% ivme %+.1f%% (%.1f sn)" % [String(effect.get("label", "")), float(effect.get("top_speed", 0.0)) * 100.0,
			float(effect.get("acceleration", 0.0)) * 100.0, float(effect.get("remaining", 0.0))])
	for modifier: Variant in data["timed"]:
		var m: Dictionary = modifier
		timed_texts.append("%s ×%.3f (%.1f sn)" % [String(m.get("stat_key", "")), float(m.get("multiplier", 1.0)), float(m.get("remaining", 0.0))])
	if not timed_texts.is_empty():
		lines.append("[b]SÜRELİ ETKİLER[/b]  [color=%s]%s[/color]" % [C_GOLD, "  •  ".join(timed_texts)])
	_text.text = "\n".join(lines)


func _format_row(row: Dictionary) -> String:
	var base: float = float(row["base"])
	var total: float = float(row["total"])
	var change: float = total / maxf(absf(base), 0.0001) - 1.0
	var better: bool = (change > 0.0) == bool(row["higher_is_better"])
	var color: String = C_DIM if absf(change) < 0.0005 else (C_UP if better else C_DOWN)
	var unit: String = String(row["unit"])
	var value_text: String = "%.3f" % total if unit == "x" else "%.1f %s" % [total, unit]
	var base_text: String = "%.3f" % base if unit == "x" else "%.1f" % base
	return "[b]%s[/b]  [color=%s]%s → [/color][b]%s[/b]  [color=%s](%+.1f%%)[/color]" % [
		String(row["name"]), C_DIM, base_text, value_text, color, change * 100.0]


## Yalnızca etkisi olan (1.0'dan farklı) kaynaklar.
func _format_factors(row: Dictionary) -> String:
	var chips: PackedStringArray = []
	var higher_better: bool = bool(row["higher_is_better"])
	for factor: Dictionary in row["factors"]:
		if factor.has("parts"):
			var parts: float = float(factor["parts"])
			var driver: float = float(factor["driver"])
			var clamp_value: float = float(factor["clamp"])
			if absf(parts - 1.0) > 0.0005:
				chips.append(_chip("Parça", parts, higher_better))
			if absf(driver - 1.0) > 0.0005:
				chips.append(_chip("Pilot", driver, higher_better))
			if clamp_value < 0.9995:
				chips.append("[color=%s]SINIR %+.1f%% (bonus etkisiz)[/color]" % [C_DOWN, (clamp_value - 1.0) * 100.0])
			continue
		var value: float = float(factor["value"])
		if absf(value - 1.0) <= 0.0005:
			continue
		var source: String = String(factor["source"])
		if source.begins_with("SINIR") or source.contains("tavan"):
			chips.append("[color=%s]%s %+.1f%%[/color]" % [C_DOWN, source, (value - 1.0) * 100.0])
		else:
			chips.append(_chip(source, value, higher_better))
	return "   ".join(chips)


func _chip(source: String, value: float, higher_better: bool) -> String:
	var better: bool = (value > 1.0) == higher_better
	return "[color=%s]%s[/color] [color=%s]%+.1f%%[/color]" % [C_DIM, source, C_UP if better else C_DOWN, (value - 1.0) * 100.0]
