class_name EarthOverlay
extends Control
## Crisp 2D over the Earth footage, below the HUD: the mission clock and flight
## readout, the hold-SPACE prompt with its fill bar, the trans-Mars injection
## display (docs/design 06/07: thin lines, brackets and ticks on the picture, no
## panel), the skip hint, the fade to black and the transit card.
## EarthLaunch sets the fields and calls queue_redraw(). Owner: E.

const CLOCK_SIZE := 76
const PROMPT_SIZE := 26
const BAR := Vector2(340.0, 3.0)
const COLUMN := 0.73      # centre of the clock column, share of the width
const WIDTH := 520.0
const GAUGE_W := 420.0
const TICK := 0.1         # gauge ticks every this share of the planned burn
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
			var at := Vector2(cx - BAR.x * 0.5, y + 18.0)
			draw_rect(Rect2(at, BAR), HudStyle.SEGMENT_OFF)
			draw_rect(Rect2(at, Vector2(BAR.x * clampf(prompt_fill, 0.0, 1.0), BAR.y)), HudStyle.CYAN)
	if hint != "":
		HudStyle.draw_text(self, caps, Vector2(size.x - 448.0, size.y - 96.0), hint, HudStyle.LABEL,
			HudStyle.TEXT_DIM, HORIZONTAL_ALIGNMENT_RIGHT, 400.0)
	if transit > 0.0:
		_draw_transit(caps)


## The trans-Mars injection display, floating on the picture: corner brackets,
## the prompt, Δv in large figures, a ticked scale with the release window and
## the SPACE key.
func _draw_burn(cx: float, y: float) -> void:
	var a := prompt_alpha
	var left := cx - WIDTH * 0.5
	var caps := HudStyle.font("caps_bold", HudStyle.LABEL)
	var inside := gauge >= gauge_green.x and gauge <= gauge_green.y
	var tone := HudStyle.GREEN if inside else HudStyle.CYAN
	# The frame settles inwards as it fades in.
	var spread := (1.0 - a) * 24.0
	var frame := Rect2(cx - 250.0, y - 56.0, 500.0, 212.0).grow(spread)
	for corner: Array in [[frame.position, 1.0, 1.0], [Vector2(frame.end.x, frame.position.y), -1.0, 1.0],
			[Vector2(frame.position.x, frame.end.y), 1.0, -1.0], [frame.end, -1.0, -1.0]]:
		var at: Vector2 = corner[0]
		HudStyle.draw_rule(self, at, at + Vector2(BRACKET * float(corner[1]), 0.0), Color(HudStyle.CYAN, a), 1.5)
		HudStyle.draw_rule(self, at, at + Vector2(0.0, BRACKET * float(corner[2])), Color(HudStyle.CYAN, a), 1.5)
	HudStyle.draw_text(self, caps, Vector2(left, y - 30.0), prompt_detail.to_upper(), HudStyle.LABEL,
		Color(HudStyle.CYAN, a), HORIZONTAL_ALIGNMENT_CENTER, WIDTH)
	HudStyle.draw_text(self, HudStyle.font("title", PROMPT_SIZE), Vector2(left, y + 4.0), prompt,
		PROMPT_SIZE, Color(HudStyle.TEXT, a), HORIZONTAL_ALIGNMENT_CENTER, WIDTH)

	var big := HudStyle.font("mono", 40)
	var small := HudStyle.font("mono", HudStyle.LABEL)
	var big_w := big.get_string_size(gauge_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 40).x
	var small_w := small.get_string_size(gauge_target, HORIZONTAL_ALIGNMENT_LEFT, -1.0, HudStyle.LABEL).x
	var x := cx - (big_w + small_w + 10.0) * 0.5
	HudStyle.draw_text(self, caps, Vector2(x - 40.0, y + 50.0), "ΔV", HudStyle.LABEL,
		Color(HudStyle.TEXT_DIM, a))
	HudStyle.draw_text(self, big, Vector2(x, y + 50.0), gauge_text, 40,
		Color(HudStyle.GREEN if inside else HudStyle.AMBER, a))
	HudStyle.draw_text(self, small, Vector2(x + big_w + 10.0, y + 50.0), gauge_target, HudStyle.LABEL,
		Color(HudStyle.TEXT_DIM, a))

	var base := Vector2(cx - GAUGE_W * 0.5, y + 82.0)
	var px := GAUGE_W / gauge_max
	HudStyle.draw_rule(self, base, base + Vector2(GAUGE_W, 0.0), Color(HudStyle.TEXT, 0.75 * a), 1.5)
	for i in floori(gauge_max / TICK + 0.5) + 1:
		var tx := i * TICK * px
		var long := 9.0 if i % 5 == 0 else 5.0
		HudStyle.draw_rule(self, base + Vector2(tx, 0.0), base + Vector2(tx, long), Color(HudStyle.TEXT, 0.9 * a), 1.5)
	# The release window: a green bracket over the scale.
	var w0 := base + Vector2(gauge_green.x * px, -12.0)
	var w1 := base + Vector2(gauge_green.y * px, -12.0)
	HudStyle.draw_rule(self, w0, w1, Color(HudStyle.GREEN, a), 2.5)
	for end: Vector2 in [w0, w1]:
		HudStyle.draw_rule(self, end, end + Vector2(0.0, 10.0), Color(HudStyle.GREEN, a), 2.5)
	var now := base + Vector2(clampf(gauge, 0.0, gauge_max) * px, 0.0)
	HudStyle.draw_rule(self, base, now, Color(tone, a), 3.0)
	draw_colored_polygon(PackedVector2Array([now + Vector2(0.0, -3.0), now + Vector2(-6.0, -15.0),
		now + Vector2(6.0, -15.0)]), Color(tone, a))

	# The key to hold.
	var pulse := 1.0 if prompt_held else 0.65 + 0.35 * sin(Time.get_ticks_msec() * 0.004)
	var key := Rect2(cx - 82.0, y + 108.0, 76.0, 26.0)
	if prompt_held:
		draw_rect(key, Color(HudStyle.CYAN, 0.25 * a))
	draw_rect(key, Color(HudStyle.CYAN, pulse * a), false, 1.0)
	HudStyle.draw_text(self, caps, key.position + Vector2(0.0, 19.0), "SPACE", HudStyle.LABEL,
		Color(HudStyle.TEXT, a), HORIZONTAL_ALIGNMENT_CENTER, key.size.x)
	HudStyle.draw_text(self, caps, Vector2(cx + 6.0, key.position.y + 19.0), "HOLD TO BURN",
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
