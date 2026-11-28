class_name EarthOverlay
extends Control
## Crisp 2D over the Earth footage, below the HUD: the T-minus clock and flight
## readout, the hold-SPACE prompt with its fill bar, the trans-Mars injection
## gauge, the skip hint and the fade to black.
## EarthLaunch sets the fields and calls queue_redraw(). Owner: E.

const CLOCK_SIZE := 76
const PROMPT_SIZE := 26
const BAR := Vector2(340.0, 3.0)
const COLUMN := 0.73      # centre of the clock column, share of the width
const WIDTH := 520.0
const GAUGE := Vector2(420.0, 14.0)

var clock_text := ""
var state_text := ""
var state_color := HudStyle.TEXT
var readout := ""         # altitude and speed under the state
var prompt := ""          # "" hides the prompt
var prompt_fill := 0.0    # 0..1
var prompt_held := false
var prompt_detail := ""   # a smaller line under the prompt
var gauge := -1.0         # burn so far as a share of gauge_max; < 0 hides
var gauge_max := 1.2
var gauge_green := Vector2(0.92, 1.08)
var gauge_text := ""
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
	if readout != "":
		HudStyle.draw_text(self, HudStyle.font("mono", HudStyle.LABEL), Vector2(left, size.y * 0.42 + 58.0),
			readout, HudStyle.LABEL, HudStyle.TEXT, HORIZONTAL_ALIGNMENT_CENTER, WIDTH)
	if prompt != "":
		var y := size.y * 0.58
		if gauge >= 0.0:
			# The burn sits over the bright Earth: give it something to read on.
			draw_rect(Rect2(left + 20.0, y - 36.0, WIDTH - 40.0, 140.0), HudStyle.PANEL_BG)
		var pulse := 1.0 if prompt_held else 0.75 + 0.25 * sin(Time.get_ticks_msec() * 0.006)
		var colour := HudStyle.CYAN if prompt_held else HudStyle.TEXT
		HudStyle.draw_text(self, HudStyle.font("title", PROMPT_SIZE), Vector2(left, y), prompt,
			PROMPT_SIZE, Color(colour, pulse), HORIZONTAL_ALIGNMENT_CENTER, WIDTH)
		if prompt_detail != "":
			HudStyle.draw_text(self, caps, Vector2(left, y + 30.0), prompt_detail, HudStyle.LABEL,
				HudStyle.TEXT_DIM, HORIZONTAL_ALIGNMENT_CENTER, WIDTH)
		if gauge >= 0.0:
			_draw_gauge(cx, y + 48.0)
		else:
			var at := Vector2(cx - BAR.x * 0.5, y + 18.0)
			draw_rect(Rect2(at, BAR), HudStyle.SEGMENT_OFF)
			draw_rect(Rect2(at, Vector2(BAR.x * clampf(prompt_fill, 0.0, 1.0), BAR.y)), HudStyle.CYAN)
	if hint != "":
		HudStyle.draw_text(self, caps, Vector2(size.x - 448.0, size.y - 96.0), hint, HudStyle.LABEL,
			HudStyle.TEXT_DIM, HORIZONTAL_ALIGNMENT_RIGHT, 400.0)


## The burn bar with its release zone: amber while short, green inside.
func _draw_gauge(cx: float, y: float) -> void:
	var at := Vector2(cx - GAUGE.x * 0.5, y)
	var px := GAUGE.x / gauge_max
	draw_rect(Rect2(at, GAUGE), HudStyle.PANEL_BG)
	draw_rect(Rect2(at + Vector2(gauge_green.x * px, 0.0),
		Vector2((gauge_green.y - gauge_green.x) * px, GAUGE.y)), Color(HudStyle.GREEN, 0.3))
	var inside := gauge >= gauge_green.x and gauge <= gauge_green.y
	draw_rect(Rect2(at + Vector2(0.0, 3.0), Vector2(clampf(gauge, 0.0, gauge_max) * px, GAUGE.y - 6.0)),
		HudStyle.GREEN if inside else HudStyle.AMBER)
	for edge: float in [gauge_green.x, gauge_green.y]:
		draw_line(at + Vector2(edge * px, -6.0), at + Vector2(edge * px, GAUGE.y + 6.0), HudStyle.GREEN, 1.0)
	draw_rect(Rect2(at, GAUGE), HudStyle.BORDER, false, 1.0)
	HudStyle.draw_text(self, HudStyle.font("mono", HudStyle.LABEL), Vector2(cx - WIDTH * 0.5, y + 44.0),
		gauge_text, HudStyle.LABEL, HudStyle.TEXT, HORIZONTAL_ALIGNMENT_CENTER, WIDTH)
