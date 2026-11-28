class_name StoryCard
extends Control
## Full-screen story card between missions: a header (what just finished), the
## mission's stats, 1-3 lines from story/cards.json revealed one by one, an
## optional image, then "CONTINUE · SPACE". In --demo it continues by itself
## after Tuning.CARD_AUTO_CONTINUE_DEMO_S. Owner: A.

signal continued

const BG := Color(0.02, 0.03, 0.055, 1.0)
const WIDTH := 860.0

var _lines: Array[Label] = []
var _prompt: Label
var _bar: ColorRect
var _t := 0.0
var _done := false
var _auto := -1.0


## header: e.g. "LAUNCH COMPLETE". stats: one line, may be "". rows: extra
## [label, value] pairs (the end card's per-mission table).
func setup(header: String, stats: String, card_id: String, rows: Array = []) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(centre)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", HudStyle.panel(HudStyle.BORDER, Color(0.04, 0.06, 0.1, 0.95), 0.0))
	panel.custom_minimum_size.x = WIDTH
	centre.add_child(panel)
	var margin := MarginContainer.new()
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 48)
	for side: String in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 40)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	margin.add_child(box)

	box.add_child(HudStyle.label("INCOMING TRANSMISSION", 12, HudStyle.AMBER, "caps"))
	box.add_child(HudStyle.label(header, 34, HudStyle.TEXT, "bold"))
	if stats != "":
		box.add_child(HudStyle.label(stats, 15, HudStyle.CYAN, "mono"))
	for row: Array in rows:
		var r := HBoxContainer.new()
		var k := HudStyle.label(str(row[0]), 15, HudStyle.TEXT_DIM, "mono")
		k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(k)
		r.add_child(HudStyle.label(str(row[1]), 15, HudStyle.TEXT, "mono_bold"))
		box.add_child(r)
	var rule := ColorRect.new()
	rule.color = HudStyle.BORDER
	rule.custom_minimum_size.y = 1.0
	box.add_child(rule)

	var image_path := StoryCards.image(card_id)
	if image_path != "" and ResourceLoader.exists(image_path):
		var img := TextureRect.new()
		img.texture = load(image_path)
		img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		img.custom_minimum_size = Vector2(WIDTH - 96.0, 260.0)
		box.add_child(img)
	for text in StoryCards.lines(card_id):
		var l := HudStyle.label(text, 22, HudStyle.TEXT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = WIDTH - 96.0
		l.modulate.a = 0.0
		box.add_child(l)
		_lines.append(l)

	var foot := HBoxContainer.new()
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(spacer)
	_prompt = HudStyle.label("CONTINUE · SPACE", 13, HudStyle.CYAN, "caps")
	_prompt.modulate.a = 0.0
	foot.add_child(_prompt)
	box.add_child(foot)
	_bar = ColorRect.new()
	_bar.color = Color(HudStyle.CYAN, 0.6)
	_bar.custom_minimum_size = Vector2(0.0, 2.0)
	_bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	box.add_child(_bar)
	if GameState.demo_mode or GameState.has_arg("--autoplay"):
		_auto = Tuning.CARD_AUTO_CONTINUE_DEMO_S


func _process(delta: float) -> void:
	_t += delta
	for i in _lines.size():
		_lines[i].modulate.a = clampf((_t - 0.3 - i * Tuning.CARD_LINE_REVEAL_S) / 0.4, 0.0, 1.0)
	var ready_at := 0.3 + _lines.size() * Tuning.CARD_LINE_REVEAL_S
	if _t >= ready_at:
		_prompt.modulate.a = 0.55 + 0.45 * sin((_t - ready_at) * 4.0)
	if _auto > 0.0:
		_bar.custom_minimum_size.x = (WIDTH - 96.0) * clampf(_t / _auto, 0.0, 1.0)
		if _t >= _auto:
			proceed()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("primary") or event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		# First press reveals every line; the next one continues.
		if _t < 0.3 + _lines.size() * Tuning.CARD_LINE_REVEAL_S:
			_t = 0.3 + _lines.size() * Tuning.CARD_LINE_REVEAL_S
		else:
			proceed()


func proceed() -> void:
	if _done:
		return
	_done = true
	Audio.sfx("click")
	continued.emit()


## "TIME 0:42.3 · HITS 1 · ORE 3" from a Mission.finish() result.
static func stats_text(result: Dictionary) -> String:
	if result.get("skipped", false):
		return "SKIPPED"
	var parts := PackedStringArray()
	if result.has("time"):
		parts.append("TIME " + time_text(float(result["time"])))
	if result.has("hits"):
		parts.append("HITS %d" % int(result["hits"]))
	if result.has("ore"):
		parts.append("ORE %d" % int(result["ore"]))
	return " · ".join(parts)


static func time_text(seconds: float) -> String:
	return "%d:%04.1f" % [int(seconds / 60.0), fmod(seconds, 60.0)]
