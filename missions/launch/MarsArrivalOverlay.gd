class_name MarsArrivalOverlay
extends Control
## The arrival display over the picture: mission clock, a side view of the
## approach past Mars with the capture corridor, the periapsis as telemetry
## shows it and the time left to trim. Thin lines and brackets, no panel.
## MarsArrival sets the fields and calls queue_redraw(). Owner: E.

const COLUMN := 0.76
const WIDTH := 440.0
const BRACKET := 14.0
const PLANET_PX := 52.0
const KM_PX := 0.08      # diagram pixels per km of periapsis altitude

var phase := "approach"
var periapsis := 0.0
var in_corridor := false
var countdown := 0.0
var clock_text := ""
var alpha := 1.0


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var cx := size.x * COLUMN
	var y := size.y * 0.30
	var a := alpha
	var caps := HudStyle.font("caps_bold", HudStyle.LABEL)
	var frame := Rect2(cx - WIDTH * 0.5, y, WIDTH, 426.0)
	for corner: Array in [[frame.position, 1.0, 1.0], [Vector2(frame.end.x, frame.position.y), -1.0, 1.0],
			[Vector2(frame.position.x, frame.end.y), 1.0, -1.0], [frame.end, -1.0, -1.0]]:
		var at: Vector2 = corner[0]
		HudStyle.draw_rule(self, at, at + Vector2(BRACKET * float(corner[1]), 0.0), Color(HudStyle.CYAN, a), 1.5)
		HudStyle.draw_rule(self, at, at + Vector2(0.0, BRACKET * float(corner[2])), Color(HudStyle.CYAN, a), 1.5)
	var title: String = {"approach": "MARS APPROACH", "burn": "ORBIT INSERTION"}.get(phase, "MARS ORBIT")
	_line(caps, y + 34.0, title, HudStyle.LABEL, Color(HudStyle.CYAN, a), cx)
	_line(HudStyle.font("mono", 30), y + 72.0, clock_text, 30, Color(HudStyle.TEXT, a), cx)
	if phase != "orbit" and phase != "done":
		_draw_diagram(Vector2(cx, y + 195.0), a)
	var tone := HudStyle.GREEN if in_corridor else HudStyle.AMBER
	_line(HudStyle.font("mono", 40), y + 340.0, "%.0f km" % periapsis, 40, Color(tone, a), cx)
	_line(caps, y + 366.0, "PERIAPSIS · CORRIDOR %.0f–%.0f" % [Tuning.ARRIVAL_TARGET_KM - Tuning.ARRIVAL_CORRIDOR_KM,
		Tuning.ARRIVAL_TARGET_KM + Tuning.ARRIVAL_CORRIDOR_KM], HudStyle.LABEL, Color(HudStyle.TEXT_DIM, a), cx)
	var last: String = {"burn": "BRAKING INTO ORBIT", "approach": "W RAISE · S LOWER · BURN IN %d s" % ceili(countdown)
		}.get(phase, "CAPTURE COMPLETE")
	_line(caps, y + 400.0, last, HudStyle.LABEL, Color(HudStyle.TEXT, a), cx)


func _line(font: Font, y: float, text: String, font_size: int, colour: Color, cx: float) -> void:
	HudStyle.draw_text(self, font, Vector2(cx - WIDTH * 0.5, y), text, font_size, colour,
		HORIZONTAL_ALIGNMENT_CENTER, WIDTH)


## Mars from above, the corridor as a band round it and the predicted path,
## which passes `periapsis` above the surface (and closes into an orbit).
func _draw_diagram(mid: Vector2, a: float) -> void:
	draw_circle(mid, PLANET_PX, Color(0.62, 0.3, 0.16, 0.9 * a))
	for km: float in [Tuning.ARRIVAL_TARGET_KM - Tuning.ARRIVAL_CORRIDOR_KM,
			Tuning.ARRIVAL_TARGET_KM + Tuning.ARRIVAL_CORRIDOR_KM]:
		draw_arc(mid, PLANET_PX + km * KM_PX, 0.0, TAU, 96, Color(HudStyle.GREEN, 0.75 * a), 1.0, true)
	var low := PLANET_PX + maxf(periapsis, 0.0) * KM_PX
	var tone := Color(HudStyle.GREEN if in_corridor else HudStyle.AMBER, a)
	if phase != "approach":
		draw_arc(mid, low, 0.0, TAU, 96, tone, 2.0, true)
		return
	# Comes in from the right and bends round the planet, closest underneath.
	var path := PackedVector2Array()
	for i in 25:
		var t := i / 24.0
		var angle := lerpf(-0.15, PI * 0.5, t)
		var r := low + pow(1.0 - t, 2.0) * 130.0
		path.append(mid + Vector2(cos(angle), sin(angle)) * r)
	for i in range(0, path.size() - 1, 1):
		draw_line(path[i], path[i + 1], tone, 2.0, true)
	draw_circle(path[path.size() - 1], 4.0, tone)
	draw_circle(path[0], 3.0, Color(HudStyle.TEXT, a))
