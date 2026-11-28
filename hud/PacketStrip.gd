class_name PacketStrip
extends Control
## Earth on the left, Mars on the right, and one arrowhead per packet in flight:
## cyan moving right for uplink, amber moving left for downlink.
## Reads Link.packets_in_flight() by itself. Owner: A.

const UP := Color("5ce1e6")
const DOWN := Color("ffb547")
const LINE := Color(234 / 255.0, 242 / 255.0, 1.0, 0.25)
const EARTH := Color("6fa8ff")
const MARS := Color("ff8a5b")
const BODY_RADIUS := 8.0
const ARROW := 6.0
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
		_arrow(Vector2(x, y - 5.0 if up else y + 5.0), 1.0 if up else -1.0, UP if up else DOWN)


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


func _arrow(tip: Vector2, dir: float, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([
		tip,
		tip + Vector2(-dir * ARROW * 1.6, -ARROW * 0.8),
		tip + Vector2(-dir * ARROW * 1.6, ARROW * 0.8),
	]), color)
