class_name CrateOpeningOverlay
extends Control
## F1 AutoRace PC — Kutu / sandık açılış ekranı (Aşama 8).
##
## 1'li veya 5'li açılış sonuçlarını koyu yarı saydam pencerede gösterir. Kartlar 0.12 sn arayla
## büyüyerek belirir; Mitik / Efsanevi çıkınca parlayan kenarlık ve özel başlık gösterilir.
## Garanti / pity etiketi YOKTUR: her sonuç bağımsız bir çekiliştir.

signal reopen_requested(crate_id: String, count: int)
signal closed()

const CARD_SIZE: Vector2 = Vector2(200.0, 272.0)
const CARD_DELAY: float = 0.12
const COLOR_NEW: Color = Color(0.25, 1.0, 0.5)
const COLOR_MASTERY: Color = Color(1.0, 0.80, 0.18)
const COLOR_MAXED: Color = Color(1.0, 0.55, 0.15)

var _crate_id: String = ""
var _count: int = 1
var _results: Array[Dictionary] = []
var _card_styles: Array[StyleBoxFlat] = []
var _card_rarities: Array[int] = []
var _time: float = 0.0
var _built: bool = false

var _title_label: Label
var _highlight_label: Label
var _cards_row: HBoxContainer
var _reopen_button: Button
var _close_button: Button
var _content: VBoxContainer


func _ready() -> void:
	_build()
	visible = false


# ==============================================================================
# GENEL API
# ==============================================================================
## crate_data: CrateManager kutu sözlüğü. results: GameState'in işlediği ödüller.
## can_reopen: oyuncunun tekrar açmaya yetecek parası/elması veya ücretsiz kutusu var mı.
func show_results(crate_data: Dictionary, results: Array[Dictionary], can_reopen: bool, reopen_label: String) -> void:
	_build()
	_crate_id = String(crate_data.get("id", ""))
	_count = maxi(results.size(), 1)
	_results = results.duplicate()
	_time = 0.0
	_title_label.text = "%s  •  %d ÖDÜL" % [_upper_tr(String(crate_data.get("name", "KUTU"))), results.size()]

	var best: int = 0
	for result: Dictionary in results:
		best = maxi(best, int(result.get("rarity", 0)))
	if best == GameConstants.Rarity.LEGENDARY:
		_set_highlight("★ EFSANEVİ ÇIKTI! ★", GameConstants.get_rarity_color(best))
	elif best == GameConstants.Rarity.MYTHIC:
		_set_highlight("★ MİTİK ÇIKTI! ★", GameConstants.get_rarity_color(best))
	elif best == GameConstants.Rarity.EPIC:
		_set_highlight("EPİK ÖDÜL!", GameConstants.get_rarity_color(best))
	else:
		_highlight_label.visible = false

	_rebuild_cards()
	_reopen_button.text = reopen_label if not reopen_label.is_empty() else "Tekrar Aç"
	_reopen_button.disabled = not can_reopen
	visible = true
	modulate = Color(1.0, 1.0, 1.0, 0.0)
	var tween: Tween = create_tween()
	tween.tween_property(self, "modulate:a", 1.0, 0.15)


func close() -> void:
	if not visible:
		return
	visible = false
	_results.clear()
	closed.emit()


# ==============================================================================
# GİRDİ / ANİMASYON
# ==============================================================================
func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause_race"):
		get_viewport().set_input_as_handled()
		close()


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	for i: int in range(_card_styles.size()):
		var rarity: int = _card_rarities[i]
		if rarity < GameConstants.Rarity.MYTHIC:
			continue
		var color: Color = GameConstants.get_rarity_color(rarity)
		var pulse: float = 0.5 + 0.5 * sin(_time * (4.0 + float(rarity)) + float(i))
		_card_styles[i].shadow_color = Color(color.r, color.g, color.b, lerpf(0.35, 0.8, pulse))
		_card_styles[i].shadow_size = int(lerpf(10.0, 24.0, pulse))


# ==============================================================================
# İNŞA
# ==============================================================================
func _build() -> void:
	if _built:
		return
	_built = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var dim: ColorRect = ColorRect.new()
	dim.color = Color(0.01, 0.015, 0.03, 0.82)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_content = VBoxContainer.new()
	_content.add_theme_constant_override("separation", 14)
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_content)

	var accent: ColorRect = ColorRect.new()
	accent.color = UiKit.COLOR_ACCENT
	accent.custom_minimum_size = Vector2(72.0, 4.0)
	accent.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_content.add_child(accent)

	_title_label = UiKit.make_label("", 26, UiKit.COLOR_TEXT, true)
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_content.add_child(_title_label)

	_highlight_label = UiKit.make_label("", 22, COLOR_MASTERY, true)
	_highlight_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_highlight_label.visible = false
	_content.add_child(_highlight_label)

	_cards_row = HBoxContainer.new()
	_cards_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_cards_row.add_theme_constant_override("separation", 12)
	_cards_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(_cards_row)

	var footer: HBoxContainer = HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.add_theme_constant_override("separation", 14)
	_content.add_child(footer)
	_reopen_button = UiKit.make_button("Tekrar Aç", _on_reopen_pressed, false, 15, 44.0)
	_reopen_button.custom_minimum_size.x = 260.0
	_reopen_button.add_theme_stylebox_override("disabled", UiKit.make_style(Color(0.09, 0.10, 0.12), 6, UiKit.COLOR_BORDER, 1, 12, 4))
	_reopen_button.add_theme_color_override("font_disabled_color", UiKit.COLOR_TEXT_DIM.darkened(0.2))
	footer.add_child(_reopen_button)
	_close_button = UiKit.make_button("Topla & Kapat", close, true, 15, 44.0)
	_close_button.custom_minimum_size.x = 220.0
	footer.add_child(_close_button)

	var hint: Label = UiKit.make_label("Her açılış bağımsız şanstır  •  Parçalar Garaj envanterine, pilotlar Pilotlar sekmesine eklendi", 11, UiKit.COLOR_TEXT_DIM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_content.add_child(hint)


func _set_highlight(text: String, color: Color) -> void:
	_highlight_label.text = text
	_highlight_label.add_theme_color_override("font_color", color)
	_highlight_label.add_theme_color_override("font_outline_color", color)
	_highlight_label.visible = true
	_highlight_label.pivot_offset = Vector2(160.0, 14.0)
	_highlight_label.scale = Vector2(0.6, 0.6)
	var tween: Tween = _highlight_label.create_tween()
	tween.tween_interval(CARD_DELAY * float(_results.size()))
	tween.tween_property(_highlight_label, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _rebuild_cards() -> void:
	for child: Node in _cards_row.get_children():
		_cards_row.remove_child(child)
		child.queue_free()
	_card_styles.clear()
	_card_rarities.clear()
	for i: int in range(_results.size()):
		var card: Control = _create_card(_results[i])
		_cards_row.add_child(card)
		# Akıcı açılış: 0.12 sn arayla büyüyerek görünür.
		card.pivot_offset = CARD_SIZE * 0.5
		card.scale = Vector2(0.4, 0.4)
		card.modulate = Color(1.0, 1.0, 1.0, 0.0)
		var tween: Tween = card.create_tween()
		tween.tween_interval(CARD_DELAY * float(i))
		tween.set_parallel(true)
		tween.tween_property(card, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(card, "modulate:a", 1.0, 0.18)


func _create_card(result: Dictionary) -> Control:
	var rarity: int = int(result.get("rarity", 0))
	var rarity_color: Color = GameConstants.get_rarity_color(rarity)
	var style: StyleBoxFlat = UiKit.make_style(Color(0.075, 0.085, 0.115, 0.98), 12, rarity_color, 2 if rarity < GameConstants.Rarity.MYTHIC else 3, 14, 12)
	style.shadow_color = Color(rarity_color.r, rarity_color.g, rarity_color.b, 0.25 + 0.08 * float(rarity))
	style.shadow_size = 4 + rarity * 3
	_card_styles.append(style)
	_card_rarities.append(rarity)

	var card: PanelContainer = PanelContainer.new()
	card.custom_minimum_size = CARD_SIZE
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_theme_stylebox_override("panel", style)
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	card.add_child(vbox)

	var top: HBoxContainer = HBoxContainer.new()
	top.add_child(_make_chip(SkillCardDatabase.get_rarity_label(rarity), rarity_color, Color(0.05, 0.05, 0.07)))
	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	top.add_child(UiKit.make_label("PARÇA" if String(result.get("kind", "")) == "part" else "PİLOT", 10, UiKit.COLOR_TEXT_DIM, true))
	vbox.add_child(top)

	if String(result.get("kind", "")) == "part":
		_fill_part_card(vbox, result, rarity_color)
	else:
		_fill_driver_card(vbox, result, rarity_color)
	_ignore_mouse_recursive(vbox)
	return card


func _fill_part_card(vbox: VBoxContainer, result: Dictionary, rarity_color: Color) -> void:
	var part: Dictionary = result.get("part", {})
	var part_type: int = int(result.get("part_type", 0))
	var code: Label = UiKit.make_label(_upper_tr(GameConstants.get_part_name(part_type)), 26, rarity_color, true)
	code.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(code)
	var level: Label = UiKit.make_label("Seviye %d / %d" % [int(result.get("level", 1)), GameConstants.MAX_PART_LEVEL], 17, UiKit.COLOR_TEXT, true)
	level.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(level)
	var pr: Label = UiKit.make_label("%d PR" % PartManager.get_part_power_rating(part), 16, UiKit.COLOR_PLAYER, true)
	pr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(pr)
	var line: ColorRect = ColorRect.new()
	line.color = Color(rarity_color.r, rarity_color.g, rarity_color.b, 0.6)
	line.custom_minimum_size = Vector2(0.0, 2.0)
	vbox.add_child(line)
	var bonuses: Array = PartManager.get_part_stat_bonuses(part).get("bonuses", [])
	for bonus: Variant in bonuses:
		var entry: Dictionary = bonus
		# Sv.1 Sıradan parçanın kazancı 0'dır (bonuslar Sv.1 Sıradan'a göre ölçülür): stat adını göster.
		var text: String = String(entry.get("text", ""))
		if absf(float(entry.get("value", 0.0))) < 0.0005:
			text = "%s (temel)" % String(entry.get("name", ""))
		var label: Label = UiKit.make_label("%s: %s" % [String(entry.get("role", "")), text], 11, UiKit.COLOR_TEXT)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.custom_minimum_size = Vector2(CARD_SIZE.x - 30.0, 0.0)
		vbox.add_child(label)
	var filler: Control = Control.new()
	filler.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(filler)
	var status: Label = UiKit.make_label("Garaj envanterine eklendi", 10, UiKit.COLOR_TEXT_DIM, true)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(status)


func _fill_driver_card(vbox: VBoxContainer, result: Dictionary, rarity_color: Color) -> void:
	var driver_id: String = String(result.get("driver_id", ""))
	var driver: Dictionary = DriverDatabase.get_driver_by_id(driver_id)
	var outcome: Dictionary = result.get("outcome", {})
	var mastery: int = maxi(int(outcome.get("mastery_level", 1)), 1)

	var livery: HBoxContainer = HBoxContainer.new()
	livery.add_theme_constant_override("separation", 0)
	for key: String in ["primary_color", "secondary_color", "helmet_color"]:
		var block: ColorRect = ColorRect.new()
		block.color = driver.get(key, Color.WHITE)
		block.custom_minimum_size = Vector2(0.0, 6.0)
		block.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		block.size_flags_stretch_ratio = 3.0 if key == "primary_color" else 1.0
		livery.add_child(block)
	vbox.add_child(livery)

	var name_label: Label = UiKit.make_label(String(driver.get("name", "Pilot")), 19, UiKit.COLOR_TEXT, true)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_label.custom_minimum_size = Vector2(CARD_SIZE.x - 30.0, 0.0)
	vbox.add_child(name_label)
	var short_label: Label = UiKit.make_label("%s  •  %s" % [String(driver.get("short_name", "")), String(driver.get("team_name", ""))], 11, UiKit.COLOR_TEXT_DIM, true)
	short_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(short_label)
	var pr: Label = UiKit.make_label("PR %d" % DriverDatabase.get_driver_pr(driver_id, mastery), 16, UiKit.COLOR_PLAYER, true)
	pr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(pr)
	var special: Label = UiKit.make_label(String(driver.get("special_name", "")), 12, rarity_color.lightened(0.15), true)
	special.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	special.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	special.custom_minimum_size = Vector2(CARD_SIZE.x - 30.0, 0.0)
	vbox.add_child(special)
	var filler: Control = Control.new()
	filler.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(filler)

	var status_text: String = "YENİ PİLOT!"
	var status_color: Color = COLOR_NEW
	match String(outcome.get("result", "unlocked")):
		"mastery_up":
			status_text = "USTALIK +1 (Sv. %d/%d)" % [mastery, DriverDatabase.MASTERY_MAX]
			status_color = COLOR_MASTERY
		"compensated":
			status_text = "MAKS USTALIK (+%s Para)" % UiKit.format_number(int(outcome.get("coins_awarded", 0)))
			status_color = COLOR_MAXED
	var status: PanelContainer = _make_chip(status_text, status_color, Color(0.05, 0.05, 0.07))
	status.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vbox.add_child(status)


func _on_reopen_pressed() -> void:
	if _crate_id.is_empty():
		return
	reopen_requested.emit(_crate_id, _count)


# ==============================================================================
# YARDIMCILAR
# ==============================================================================
func _make_chip(text: String, bg: Color, fg: Color) -> PanelContainer:
	var chip: PanelContainer = PanelContainer.new()
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.add_theme_stylebox_override("panel", UiKit.make_style(bg, 4, UiKit.COLOR_TRANSPARENT, 0, 7, 2))
	chip.add_child(UiKit.make_label(text, 11, fg, true))
	return chip


func _upper_tr(text: String) -> String:
	return text.replace("i", "İ").replace("ı", "I").to_upper()


func _ignore_mouse_recursive(node: Node) -> void:
	if node is Control:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child: Node in node.get_children():
		_ignore_mouse_recursive(child)
