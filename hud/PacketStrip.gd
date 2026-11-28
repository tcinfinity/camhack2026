class_name PacketStrip
extends Control
## Earth on the left, Mars on the right, and one small dot per packet in flight:
## green above the line moving right for uplink, red below it moving left for
## downlink.
## Reads Link.packets_in_flight() by itself. Owner: A.

## Packets are small dots: green uplink moving right, red downlink moving left
## (cyan sat too close to the ore crystals in the feed).
const UP := Color("7cffb0")
const DOWN := Color("ff5b5b")
const LINE := Color(234 / 255.0, 242 / 255.0, 1.0, 0.25)
const EARTH := Color("6fa8ff")
const MARS := Color("ff8a5b")
const BODY_RADIUS := 8.0
const DOT_RADIUS := 3.0
const DOT_OFFSET := 4.0  # uplink rides just above the line, downlink just below
## Telemetry leaves about 10 times a second; draw one arrowhead in this many.
const TELEMETRY_EVERY := 4
const SUN := Color("ffcf4a")
const BLOCKED := Color("ff6b5b")


func _init() -> void:
	custom_minimum_size = Vector2(240.0, 28.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var y := size.y * 0.5
	var x0 := BODY_RADIUS + 1.0
	var x1 := size.x - BODY_RADIUS - 1.0
	var left := x0 + BODY_RADIUS + 4.0
	var right := x1 - BODY_RADIUS - 4.0
	draw_arc(Vector2(x0, y), BODY_RADIUS, 0.0, TAU, 32, EARTH, 1.5, true)
	draw_arc(Vector2(x1, y), BODY_RADIUS, 0.0, TAU, 32, MARS, 1.5, true)
	if Link.is_blackout():
		_draw_blocked(left, right, y)
		return
	draw_line(Vector2(left, y), Vector2(right, y), LINE, 1.0)
	for i in range(1, 4):
		var tx := lerpf(left, right, i / 4.0)
		draw_line(Vector2(tx, y - 3.0), Vector2(tx, y + 3.0), LINE, 1.0)
	for p in Link.packets_in_flight():
		var up: bool = p["kind"] == "up"
		if p["what"] == "telemetry" and int(p["id"]) % TELEMETRY_EVERY != 0:
			continue
		var t: float = p["progress"]
		var x := lerpf(left, right, t if up else 1.0 - t)
		draw_circle(Vector2(x, y - DOT_OFFSET if up else y + DOT_OFFSET), DOT_RADIUS, UP if up else DOWN, true, -1.0, true)


## Loss of signal: a dashed line cut in the middle by the Sun, with its glow.
func _draw_blocked(left: float, right: float, y: float) -> void:
	var mid := (left + right) * 0.5
	var gap := 22.0
	for seg: Array in [[left, mid - gap], [mid + gap, right]]:
		var x: float = seg[0]
		while x < seg[1]:
			draw_line(Vector2(x, y), Vector2(minf(x + 6.0, seg[1]), y), Color(LINE, 0.6), 1.0)
			x += 11.0
	var pulse := 0.5 + 0.5 * sin(Link.now * 3.0)
	draw_circle(Vector2(mid, y), 15.0 + 2.0 * pulse, Color(SUN, 0.12))
	draw_arc(Vector2(mid, y), 13.0, PI * 0.6, PI * 1.4, 16, Color(SUN, 0.5), 1.5, true)
	draw_arc(Vector2(mid, y), 13.0, -PI * 0.4, PI * 0.4, 16, Color(SUN, 0.5), 1.5, true)
	draw_circle(Vector2(mid, y), 9.0, SUN)
	var font := HudStyle.font("caps")
	var label := "LINK BLOCKED BY THE SUN"
	var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	draw_string(font, Vector2(mid - w * 0.5, y - 17.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, BLOCKED)
