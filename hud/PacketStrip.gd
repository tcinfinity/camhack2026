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
	draw_line(Vector2(left, y), Vector2(right, y), LINE, 1.0)
	for i in range(1, 4):
		var tx := lerpf(left, right, i / 4.0)
		draw_line(Vector2(tx, y - 3.0), Vector2(tx, y + 3.0), LINE, 1.0)
	draw_arc(Vector2(x0, y), BODY_RADIUS, 0.0, TAU, 32, EARTH, 1.5, true)
	draw_arc(Vector2(x1, y), BODY_RADIUS, 0.0, TAU, 32, MARS, 1.5, true)
	for p in Link.packets_in_flight():
		var up: bool = p["kind"] == "up"
		if p["what"] == "telemetry" and int(p["id"]) % TELEMETRY_EVERY != 0:
			continue
		var t: float = p["progress"]
		var x := lerpf(left, right, t if up else 1.0 - t)
		_arrow(Vector2(x, y - 5.0 if up else y + 5.0), 1.0 if up else -1.0, UP if up else DOWN)


func _arrow(tip: Vector2, dir: float, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([
		tip,
		tip + Vector2(-dir * ARROW * 1.6, -ARROW * 0.8),
		tip + Vector2(-dir * ARROW * 1.6, ARROW * 0.8),
	]), color)
