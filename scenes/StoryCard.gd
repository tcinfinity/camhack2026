class_name StoryCard
extends Control
## Full-screen story card between missions: a header (what just finished), the
## mission's stats, 1-3 lines from story/cards.json revealed one by one, an
## optional image, then "CONTINUE · SPACE". In --demo it continues by itself
## after Tuning.CARD_AUTO_CONTINUE_DEMO_S. Owner: A.

signal continued

const BG := Color("03050a")
const BG_TOP := Color("0a0f1a")
const WIDTH := 820.0  # the content column; no panel around it (CB-001 §4)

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
	_build_backdrop()
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(centre)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = WIDTH
	box.add_theme_constant_override("separation", 18)
	centre.add_child(box)

	# Header: a thin amber accent bar beside the label, title and stats.
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 18)
	var accent := ColorRect.new()
	accent.color = HudStyle.AMBER
	accent.custom_minimum_size.x = 2.0
	head.add_child(accent)
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", 4)
	titles.add_child(HudStyle.text("Incoming transmission", 13, HudStyle.AMBER, "caps"))
	titles.add_child(HudStyle.text(header, 46, HudStyle.TEXT, "bold"))
	if stats != "":
		titles.add_child(HudStyle.text(stats, 14, HudStyle.CYAN, "caps"))
	head.add_child(titles)
	box.add_child(head)

	# The end card's per-mission table: thin rules between rows, no box.
	if not rows.is_empty():
		var table := VBoxContainer.new()
		table.add_theme_constant_override("separation", 0)
		for row: Array in rows:
			table.add_child(_rule(0.12))
			var r := HBoxContainer.new()
			r.custom_minimum_size.y = 34.0
			var k := HudStyle.text(str(row[0]), 13, HudStyle.TEXT_DIM, "caps")
			k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			k.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			r.add_child(k)
			var v := HudStyle.text(str(row[1]), 17, HudStyle.TEXT, "mono")
			v.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			r.add_child(v)
			table.add_child(r)
		table.add_child(_rule(0.12))
		box.add_child(table)
	else:
		box.add_child(_rule(0.22))

	var image_path := StoryCards.image(card_id)
	if image_path != "" and ResourceLoader.exists(image_path):
		var img := TextureRect.new()
		img.texture = load(image_path)
		img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		img.custom_minimum_size = Vector2(WIDTH, 300.0)
		box.add_child(img)
	var story := VBoxContainer.new()
	story.add_theme_constant_override("separation", 10)
	for text in StoryCards.lines(card_id):
		var l := HudStyle.text(text, 26, HudStyle.TEXT, "label")
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = WIDTH
		l.modulate.a = 0.0
		story.add_child(l)
		_lines.append(l)
	box.add_child(story)

	# Footer: CONTINUE on the right, auto-continue progress on a thin track.
	var gap := Control.new()
	gap.custom_minimum_size.y = 12.0
	box.add_child(gap)
	var foot := HBoxContainer.new()
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(spacer)
	_prompt = HudStyle.text("Continue · space", 13, HudStyle.CYAN, "caps")
	_prompt.modulate.a = 0.0
	foot.add_child(_prompt)
	box.add_child(foot)
	var track := ColorRect.new()
	track.color = Color(HudStyle.TEXT, 0.1)
	track.custom_minimum_size = Vector2(WIDTH, 1.0)
	box.add_child(track)
	_bar = ColorRect.new()
	_bar.color = HudStyle.CYAN
	_bar.size = Vector2(0.0, 2.0)
	_bar.position = Vector2(0.0, -0.5)
	track.add_child(_bar)
	HudStyle.ignore_mouse(box)
	var spoken := Audio.voice_lines(StoryCards.spoken(card_id), "narrator", StoryCards.spoken_ids(card_id))
	if GameState.demo_mode or GameState.has_arg("--autoplay"):
		# wait for the narrator, but not more than one extra card's worth
		_auto = clampf(spoken + 0.8, Tuning.CARD_AUTO_CONTINUE_DEMO_S, Tuning.CARD_AUTO_CONTINUE_DEMO_S * 2.0)


## Dark mission-control backdrop, as on the globe: a gradient and a faint grid.
func _build_backdrop() -> void:
	var bg := TextureRect.new()
	var grad := Gradient.new()
	grad.set_color(0, BG_TOP)
	grad.set_color(1, BG)
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill_from = Vector2(0.5, 0.0)
	tex.fill_to = Vector2(0.5, 1.0)
	bg.texture = tex
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var grid := Control.new()
	grid.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.draw.connect(func() -> void:
		var c := Color(HudStyle.CYAN, 0.035)
		var step := 48.0
		var x := fmod(grid.size.x * 0.5, step)
		while x < grid.size.x:
			grid.draw_line(Vector2(x, 0.0), Vector2(x, grid.size.y), c, 1.0)
			x += step
		var y := fmod(grid.size.y * 0.5, step)
		while y < grid.size.y:
			grid.draw_line(Vector2(0.0, y), Vector2(grid.size.x, y), c, 1.0)
			y += step)
	add_child(grid)


func _rule(alpha: float) -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(HudStyle.TEXT, alpha)
	r.custom_minimum_size = Vector2(WIDTH, 1.0)
	return r


func _process(delta: float) -> void:
	_t += delta
	for i in _lines.size():
		_lines[i].modulate.a = clampf((_t - 0.3 - i * Tuning.CARD_LINE_REVEAL_S) / 0.4, 0.0, 1.0)
	var ready_at := 0.3 + _lines.size() * Tuning.CARD_LINE_REVEAL_S
	if _t >= ready_at:
		_prompt.modulate.a = 0.55 + 0.45 * sin((_t - ready_at) * 4.0)
	if _auto > 0.0:
		_bar.size.x = WIDTH * clampf(_t / _auto, 0.0, 1.0)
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
	Audio.stop_voice()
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
	if result.has("banked"):
		parts.append("BANKED %d" % int(result["banked"]))
	if int(result.get("lost", 0)) > 0:
		parts.append("LOST %d" % int(result["lost"]))
	return " · ".join(parts)


static func time_text(seconds: float) -> String:
	return "%d:%04.1f" % [int(seconds / 60.0), fmod(seconds, 60.0)]
