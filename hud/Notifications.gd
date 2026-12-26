extends Control
## Non-urgent notes: slide in from the right, hold, slide out. Max
## Tuning.NOTIFY_MAX; a new one pushes the oldest out. Owner: A (restyle: D).
##
## This control ends at the inset and clips, so chips slide in from behind the
## inset line and never draw past the corner brackets. In mining the right third
## belongs to the block editor, so the stack moves to the left (set_left).

const TOP := 216.0  # default top, under the link block (left) and the objective (right)
const GAP := 14.0
## Lines wrap at this width: the left column in mining ends before the board,
## and on the right a long line would reach into the road.
const MAX_W := {false: 440.0, true: 330.0}

var _left := false
## Where the stack starts; HUD moves it down in mining when the objective sits
## above it.
var top := TOP

var _notes: Array[Dictionary] = []  # {node, ttl, leaving}


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_left(false)


## Left: chips stack at the left inset and slide in from the left.
func set_left(left: bool) -> void:
	_left = left
	offset_left = HudStyle.INSET if left else 0.0
	offset_right = 0.0 if left else -HudStyle.INSET
	for n in _notes:  # jump to the new side
		var chip: Control = n["node"]
		chip.position.x = _away(chip)


## Design 06: a 2 px accent bar in the kind's colour, then the label (spaced
## caps), the line (`subtext`) and an optional subline (after a newline in
## `subtext`). No box.
func add(text: String, kind: String, seconds: float, subtext: String) -> void:
	var color := HudStyle.kind_color(kind)
	var chip := PanelContainer.new()
	var bar := StyleBoxFlat.new()
	bar.draw_center = false
	bar.border_color = color
	bar.border_width_left = 2
	bar.content_margin_left = 14.0
	bar.content_margin_right = 2.0
	bar.content_margin_top = 1.0
	bar.content_margin_bottom = 3.0
	chip.add_theme_stylebox_override("panel", bar)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	chip.add_child(box)
	box.add_child(_text(text, HudStyle.LABEL, color, "caps_bold"))
	var lines := subtext.split("\n", false, 1)
	if lines.size() > 0:
		box.add_child(_text(lines[0], 17, HudStyle.TEXT))
	if lines.size() > 1:
		box.add_child(_text(lines[1], HudStyle.SMALL, HudStyle.TEXT))
	HudStyle.ignore_mouse(chip)
	add_child(chip)
	chip.size = chip.get_combined_minimum_size()
	chip.position = Vector2(_away(chip), top + _live_count() * (chip.size.y + GAP))
	_notes.append({"node": chip, "ttl": maxf(seconds, 0.3), "leaving": false, "t": 0.0})
	while _live_count() > Tuning.NOTIFY_MAX:
		for n in _notes:
			if not n["leaving"]:
				n["leaving"] = true
				break


## Floating text with the strong shadow (notes sit over bright canyon walls and
## sky), wrapped when wider than the column.
func _text(content: String, font_size: int, color: Color, kind := "label") -> Label:
	var l := HudStyle.floating(HudStyle.label(HudStyle.plain(content), font_size, color, kind), HudStyle.TRACK_SHADOW)
	var max_w: float = MAX_W[_left]
	if l.get_combined_minimum_size().x > max_w:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = max_w
	return l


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
	var y := top
	var k := minf(delta / Tuning.NOTIFY_SLIDE_S, 1.0)
	for n in _notes.duplicate():
		var chip: Control = n["node"]
		n["t"] += delta
		if not n["leaving"] and n["t"] >= Tuning.NOTIFY_SLIDE_S + n["ttl"]:
			n["leaving"] = true
		chip.size = chip.get_combined_minimum_size()
		var home := _home(chip)
		if n["leaving"]:
			chip.position.x += (_away(chip) - home) * k
			chip.modulate.a = maxf(chip.modulate.a - k, 0.0)
			if chip.modulate.a <= 0.0:
				chip.queue_free()
				_notes.erase(n)
			continue
		# Eased slide in: cover a fraction of the remaining distance each frame.
		chip.position.x = lerpf(chip.position.x, home, minf(k * 2.5, 1.0))
		chip.position.y = lerpf(chip.position.y, y, minf(k * 2.5, 1.0))
		y += chip.size.y + GAP


## Resting x: flush with the inset on the active side.
func _home(chip: Control) -> float:
	return 0.0 if _left else size.x - chip.size.x


## Hidden x, just outside the clip on the active side.
func _away(chip: Control) -> float:
	return -chip.size.x - 8.0 if _left else size.x + 8.0


func _live_count() -> int:
	var c := 0
	for n in _notes:
		if not n["leaving"]:
			c += 1
	return c
