class_name EarthOverlay
extends Control
## Crisp 2D over the Earth footage, below the HUD: the T-minus clock, the
## hold-SPACE prompt with its fill bar, the skip hint and the fade to black.
## EarthLaunch sets the fields and calls queue_redraw(). Owner: E.

const CLOCK_SIZE := 76
const PROMPT_SIZE := 26
const BAR := Vector2(340.0, 3.0)
const COLUMN := 0.73      # centre of the clock column, share of the width
const WIDTH := 520.0

var clock_text := ""
var state_text := ""
var state_color := HudStyle.TEXT
var prompt := ""          # "" hides the prompt
var prompt_fill := 0.0    # 0..1
var prompt_held := false
var hint := ""            # bottom-right corner
var fade := 0.0           # 0..1 to black


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	if fade > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, fade))
	# Clock and prompt share a column right of the rocket, clear of the fire.
	var cx := size.x * COLUMN
	var left := cx - WIDTH * 0.5
	var caps := HudStyle.font("caps_bold", HudStyle.LABEL)
	if clock_text != "":
		HudStyle.draw_text(self, HudStyle.font("mono", CLOCK_SIZE), Vector2(left, size.y * 0.42),
			clock_text, CLOCK_SIZE, HudStyle.TEXT, HORIZONTAL_ALIGNMENT_CENTER, WIDTH)
		HudStyle.draw_text(self, caps, Vector2(left, size.y * 0.42 + 30.0), state_text, HudStyle.LABEL,
			state_color, HORIZONTAL_ALIGNMENT_CENTER, WIDTH)
	if prompt != "":
		var y := size.y * 0.58
		var pulse := 1.0 if prompt_held else 0.75 + 0.25 * sin(Time.get_ticks_msec() * 0.006)
		var colour := HudStyle.CYAN if prompt_held else HudStyle.TEXT
		HudStyle.draw_text(self, HudStyle.font("title", PROMPT_SIZE), Vector2(left, y), prompt,
			PROMPT_SIZE, Color(colour, pulse), HORIZONTAL_ALIGNMENT_CENTER, WIDTH)
		var at := Vector2(cx - BAR.x * 0.5, y + 18.0)
		draw_rect(Rect2(at, BAR), HudStyle.SEGMENT_OFF)
		draw_rect(Rect2(at, Vector2(BAR.x * clampf(prompt_fill, 0.0, 1.0), BAR.y)), HudStyle.CYAN)
	if hint != "":
		HudStyle.draw_text(self, caps, Vector2(size.x - 448.0, size.y - 96.0), hint, HudStyle.LABEL,
			HudStyle.TEXT_DIM, HORIZONTAL_ALIGNMENT_RIGHT, 400.0)
