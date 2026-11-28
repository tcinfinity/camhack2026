class_name PacketStrip
extends Control
## The packet line: Earth dot on the left, Mars dot on the right, a thin line,
## and one small dot per packet in flight: green above the line moving right for
## uplink, red below it moving left for downlink.
## Reads Link.packets_in_flight() by itself. Owner: A (restyle: D).

## Packets are small dots: green uplink moving right, red downlink moving left
## (cyan sat too close to the ore crystals in the feed).
const UP := HudStyle.GREEN
const DOWN := HudStyle.RED
const LINE := Color(244 / 255.0, 241 / 255.0, 236 / 255.0, 0.45)
const EARTH := Color("8fb8ff")
const MARS := Color("ff9a6b")
const BODY_RADIUS := 4.0
const DOT_RADIUS := 2.5
const DOT_OFFSET := 3.5  # uplink rides just above the line, downlink just below
## Telemetry leaves about 10 times a second; draw one dot in this many.
const TELEMETRY_EVERY := 4
const SUN := Color("ffcf4a")
const BLOCKED := HudStyle.RED

## Draws LINK BLOCKED BY THE SUN after the Mars dot in a blackout. The link
## block turns it off and shows the words in its own layout instead.
var blocked_label := true


func _init() -> void:
	custom_minimum_size = Vector2(240.0, 16.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var y := size.y * 0.5
	var x0 := BODY_RADIUS + 1.0
	var x1 := size.x - BODY_RADIUS - 1.0
	var left := x0 + BODY_RADIUS + 4.0
	var right := x1 - BODY_RADIUS - 4.0
	for body: Array in [[x0, EARTH], [x1, MARS]]:
		draw_circle(Vector2(body[0], y + 1.0), BODY_RADIUS + 1.5, Color(HudStyle.SHADOW, 0.35), true, -1.0, true)
		draw_circle(Vector2(body[0], y), BODY_RADIUS, body[1], true, -1.0, true)
	if Link.is_blackout():
		_draw_blocked(left, right, y)
		return
	HudStyle.draw_rule(self, Vector2(left, y), Vector2(right, y), LINE, 1.0)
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
	var gap := 16.0
	for seg: Array in [[left, mid - gap], [mid + gap, right]]:
		var x: float = seg[0]
		while x < seg[1]:
			draw_line(Vector2(x, y), Vector2(minf(x + 5.0, seg[1]), y), Color(HudStyle.TEXT, 0.6), 1.2, true)
			# 0.6: readable over a dark frozen frame. Antialiased, or a 1 px line can
			# fall between pixel rows at 1512x982 and vanish.
			x += 9.0
	var pulse := 0.5 + 0.5 * sin(Link.now * 3.0)
	draw_circle(Vector2(mid, y), 11.0 + 2.0 * pulse, Color(SUN, 0.14))
	draw_arc(Vector2(mid, y), 9.5, PI * 0.6, PI * 1.4, 16, Color(SUN, 0.55), 1.0, true)
	draw_arc(Vector2(mid, y), 9.5, -PI * 0.4, PI * 0.4, 16, Color(SUN, 0.55), 1.0, true)
	draw_circle(Vector2(mid, y), 6.0, SUN)
	if blocked_label:
		var font := HudStyle.font("caps", 11)
		HudStyle.draw_text(self, font, Vector2(size.x + 12.0, y + 4.0), "LINK BLOCKED BY THE SUN", 11, BLOCKED)
