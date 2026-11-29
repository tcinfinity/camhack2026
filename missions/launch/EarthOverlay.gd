class_name EarthOverlay
extends Control
## Crisp 2D over the Earth footage, below the HUD: the mission clock and flight
## readout, the hold-SPACE prompt with its vertical fill bar, the trans-Mars injection
## display (docs/design 06/07: thin lines, brackets and ticks on the picture, no
## panel), the skip hint, the fade to black and the transit card.
## EarthLaunch sets the fields and calls queue_redraw(). Owner: E.

const CLOCK_SIZE := 76
const PROMPT_SIZE := 26
const HOLD_SIZE := Vector2(34.0, 150.0)  # the pad's hold-to-launch solid bar
const COLUMN := 0.73      # centre of the clock column, share of the width
const WIDTH := 520.0
const BAR_SIZE := Vector2(34.0, 210.0)   # the burn's vertical solid bar
const BRACKET := 14.0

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
var gauge_text := ""     # Δv so far
var gauge_target := ""   # and the planned value, smaller
var prompt_alpha := 1.0
var transit := 0.0       # 0..1 the "in transit" card over the black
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
	if clock_text != "" and transit <= 0.0:
		HudStyle.draw_text(self, HudStyle.font("mono", CLOCK_SIZE), Vector2(left, size.y * 0.42),
			clock_text, CLOCK_SIZE, HudStyle.TEXT, HORIZONTAL_ALIGNMENT_CENTER, WIDTH)
		HudStyle.draw_text(self, caps, Vector2(left, size.y * 0.42 + 30.0), state_text, HudStyle.LABEL,
			state_color, HORIZONTAL_ALIGNMENT_CENTER, WIDTH)
	if readout != "" and transit <= 0.0:
		HudStyle.draw_text(self, HudStyle.font("mono", HudStyle.LABEL), Vector2(left, size.y * 0.42 + 58.0),
			readout, HudStyle.LABEL, HudStyle.TEXT, HORIZONTAL_ALIGNMENT_CENTER, WIDTH)
	if prompt != "":
		var y := size.y * 0.58
		if gauge >= 0.0:
			_draw_burn(cx, y)
		else:
			var pulse := 1.0 if prompt_held else 0.75 + 0.25 * sin(Time.get_ticks_msec() * 0.006)
			var colour := HudStyle.CYAN if prompt_held else HudStyle.TEXT
			HudStyle.draw_text(self, HudStyle.font("title", PROMPT_SIZE), Vector2(left, y), prompt,
				PROMPT_SIZE, Color(colour, pulse), HORIZONTAL_ALIGNMENT_CENTER, WIDTH)
			SolidBar.draw(self, Rect2(cx - HOLD_SIZE.x * 0.5, y + 22.0, HOLD_SIZE.x, HOLD_SIZE.y), prompt_fill,
				HudStyle.GREEN if prompt_fill >= 1.0 else HudStyle.AMBER)
	if hint != "":
		HudStyle.draw_text(self, caps, Vector2(size.x - 448.0, size.y - 96.0), hint, HudStyle.LABEL,
			HudStyle.TEXT_DIM, HORIZONTAL_ALIGNMENT_RIGHT, 400.0)
	if transit > 0.0:
		_draw_transit(caps)


## The trans-Mars injection display, floating on the picture: corner brackets,
## the vertical solid thruster bar with its release zone, and beside it the
## prompt, Δv in large figures and the SPACE key.
func _draw_burn(cx: float, y: float) -> void:
	var a := prompt_alpha
	var caps := HudStyle.font("caps_bold", HudStyle.LABEL)
	var inside := gauge >= gauge_green.x and gauge <= gauge_green.y
	# The frame settles inwards as it fades in.
	var frame := Rect2(cx - 200.0, y - 62.0, 420.0, 250.0).grow((1.0 - a) * 24.0)
	for corner: Array in [[frame.position, 1.0, 1.0], [Vector2(frame.end.x, frame.position.y), -1.0, 1.0],
			[Vector2(frame.position.x, frame.end.y), 1.0, -1.0], [frame.end, -1.0, -1.0]]:
		var at: Vector2 = corner[0]
		HudStyle.draw_rule(self, at, at + Vector2(BRACKET * float(corner[1]), 0.0), Color(HudStyle.CYAN, a), 1.5)
		HudStyle.draw_rule(self, at, at + Vector2(0.0, BRACKET * float(corner[2])), Color(HudStyle.CYAN, a), 1.5)
	var bar := Rect2(cx - 170.0, y - 40.0, BAR_SIZE.x, BAR_SIZE.y)
	SolidBar.draw(self, bar, gauge / gauge_max, HudStyle.GREEN if inside else HudStyle.AMBER,
		gauge_green / gauge_max, a)

	var x := bar.end.x + 30.0
	HudStyle.draw_text(self, caps, Vector2(x, y - 22.0), prompt_detail.to_upper(), HudStyle.LABEL,
		Color(HudStyle.CYAN, a))
	HudStyle.draw_text(self, HudStyle.font("title", 22), Vector2(x, y + 10.0), prompt, 22,
		Color(HudStyle.TEXT, a))
	HudStyle.draw_text(self, caps, Vector2(x, y + 54.0), "ΔV", HudStyle.LABEL, Color(HudStyle.TEXT_DIM, a))
	HudStyle.draw_text(self, HudStyle.font("mono", 46), Vector2(x, y + 102.0), gauge_text, 46,
		Color(HudStyle.GREEN if inside else HudStyle.AMBER, a))
	HudStyle.draw_text(self, HudStyle.font("mono", HudStyle.LABEL), Vector2(x, y + 128.0), gauge_target,
		HudStyle.LABEL, Color(HudStyle.TEXT_DIM, a))

	# The key to hold.
	var pulse := 1.0 if prompt_held else 0.65 + 0.35 * sin(Time.get_ticks_msec() * 0.004)
	var key := Rect2(x, y + 144.0, 76.0, 26.0)
	if prompt_held:
		draw_rect(key, Color(HudStyle.CYAN, 0.25 * a))
	draw_rect(key, Color(HudStyle.CYAN, pulse * a), false, 1.0)
	HudStyle.draw_text(self, caps, key.position + Vector2(0.0, 19.0), "SPACE", HudStyle.LABEL,
		Color(HudStyle.TEXT, a), HORIZONTAL_ALIGNMENT_CENTER, key.size.x)
	HudStyle.draw_text(self, caps, Vector2(key.end.x + 12.0, key.position.y + 19.0), "HOLD TO BURN",
		HudStyle.LABEL, Color(HudStyle.TEXT_DIM, a))


## Months pass: the clock rolls on in the black before the asteroid field.
func _draw_transit(caps: Font) -> void:
	var mid := size * 0.5
	var a := transit
	HudStyle.draw_text(self, caps, Vector2(mid.x - WIDTH * 0.5, mid.y - 54.0), "IN TRANSIT · EARTH TO MARS",
		HudStyle.LABEL, Color(HudStyle.CYAN, a), HORIZONTAL_ALIGNMENT_CENTER, WIDTH)
	HudStyle.draw_text(self, HudStyle.font("mono", 56), Vector2(mid.x - WIDTH * 0.5, mid.y + 12.0),
		clock_text, 56, Color(HudStyle.TEXT, a), HORIZONTAL_ALIGNMENT_CENTER, WIDTH)
	for side: float in [-1.0, 1.0]:
		HudStyle.draw_rule(self, mid + Vector2(side * 230.0, -8.0), mid + Vector2(side * 380.0, -8.0),
			Color(HudStyle.TEXT, 0.4 * a))
	HudStyle.draw_text(self, caps, Vector2(mid.x - WIDTH * 0.5, mid.y + 52.0), "ASTEROID FIELD AHEAD",
		HudStyle.LABEL, Color(HudStyle.TEXT_DIM, a), HORIZONTAL_ALIGNMENT_CENTER, WIDTH)
