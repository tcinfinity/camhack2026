extends Control
## Non-urgent info chips: slide in from the right under the link panel, hold,
## slide out. Max Tuning.NOTIFY_MAX; a new one pushes the oldest out. Owner: A.
##
## This control ends at the right inset and clips, so chips slide in from behind
## the inset line and never draw past the corner brackets.

const TOP := 116.0
const GAP := 8.0

var _notes: Array[Dictionary] = []  # {node, ttl, leaving}


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	offset_right = -HudStyle.INSET
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func add(text: String, kind: String, seconds: float, subtext: String) -> void:
	var color := HudStyle.kind_color(kind)
	var chip := PanelContainer.new()
	chip.add_theme_stylebox_override("panel",
			HudStyle.panel(Color(color, 0.7), HudStyle.PANEL_BG, 0.0))
	var margin := MarginContainer.new()
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	for side: String in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 6)
	chip.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	margin.add_child(row)
	row.add_child(HudStyle.label(text, 15, color, "bold"))
	if subtext != "":
		row.add_child(HudStyle.label("·  " + subtext, 14, HudStyle.TEXT))
	HudStyle.ignore_mouse(chip)
	add_child(chip)
	chip.size = chip.get_combined_minimum_size()
	chip.position = Vector2(size.x + 8.0, TOP + _live_count() * (chip.size.y + GAP))
	_notes.append({"node": chip, "ttl": maxf(seconds, 0.3), "leaving": false, "t": 0.0})
	while _live_count() > Tuning.NOTIFY_MAX:
		for n in _notes:
			if not n["leaving"]:
				n["leaving"] = true
				break


func clear() -> void:
	for n in _notes:
		n["node"].queue_free()
	_notes.clear()


## Live (not leaving) notifications, for tests and layout.
func count() -> int:
	return _live_count()


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	var y := TOP
	var k := minf(delta / Tuning.NOTIFY_SLIDE_S, 1.0)
	for n in _notes.duplicate():
		var chip: Control = n["node"]
		n["t"] += delta
		if not n["leaving"] and n["t"] >= Tuning.NOTIFY_SLIDE_S + n["ttl"]:
			n["leaving"] = true
		chip.size = chip.get_combined_minimum_size()
		var home := size.x - chip.size.x
		if n["leaving"]:
			chip.position.x += (size.x + 8.0 - home) * k
			chip.modulate.a = maxf(chip.modulate.a - k, 0.0)
			if chip.position.x >= size.x or chip.modulate.a <= 0.0:
				chip.queue_free()
				_notes.erase(n)
			continue
		# Eased slide in: cover a fraction of the remaining distance each frame.
		chip.position.x = lerpf(chip.position.x, home, minf(k * 2.5, 1.0))
		chip.position.y = lerpf(chip.position.y, y, minf(k * 2.5, 1.0))
		y += chip.size.y + GAP


func _live_count() -> int:
	var c := 0
	for n in _notes:
		if not n["leaving"]:
			c += 1
	return c
