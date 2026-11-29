class_name MarsArrivalOverlay
extends Control
## The arrival display over the picture: mission clock, a side view of the
## approach past Mars with the capture corridor, the periapsis as telemetry
## shows it, an altitude gauge with the green band and the time left to trim. Thin lines and brackets, no panel.
## MarsArrival sets the fields and calls queue_redraw(). Owner: E.

const COLUMN := 0.86     # clear of the teach text in the middle
const WIDTH := 360.0
const BRACKET := 14.0
const PLANET_PX := 52.0
const KM_PX := 0.08      # diagram pixels per km of periapsis altitude
const GAUGE_KM := Vector2(100.0, 700.0)   # bottom and top of the altitude gauge
const GAUGE_Y := Vector2(100.0, 290.0)    # its top and bottom, below the frame's top
const GAUGE_X := -148.0                   # from the frame's centre

var phase := "approach"
var periapsis := 0.0
var in_corridor := false
var countdown := 0.0
var clock_text := ""
var alpha := 1.0
var closed := 0.0        # how much of the orbit has been flown round, 0..1
var highlight := false   # lit while the teach pause is up


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var cx := size.x * COLUMN
	var y := size.y * 0.30
	var a := alpha
	var caps := HudStyle.font("caps_bold", HudStyle.LABEL)
	var frame := Rect2(cx - WIDTH * 0.5, y, WIDTH, 426.0)
	if highlight:
		var ring := StyleBoxFlat.new()
		ring.bg_color = Color(0.03, 0.02, 0.04, 0.6)
		ring.set_corner_radius_all(10)
		ring.set_border_width_all(2)
		ring.border_color = HudStyle.AMBER
		ring.shadow_color = Color(HudStyle.AMBER, 0.3)
		ring.shadow_size = 8
		draw_style_box(ring, frame.grow(10.0))
	for corner: Array in [[frame.position, 1.0, 1.0], [Vector2(frame.end.x, frame.position.y), -1.0, 1.0],
			[Vector2(frame.position.x, frame.end.y), 1.0, -1.0], [frame.end, -1.0, -1.0]]:
		var at: Vector2 = corner[0]
		HudStyle.draw_rule(self, at, at + Vector2(BRACKET * float(corner[1]), 0.0), Color(HudStyle.CYAN, a), 1.5)
		HudStyle.draw_rule(self, at, at + Vector2(0.0, BRACKET * float(corner[2])), Color(HudStyle.CYAN, a), 1.5)
	var title: String = {"approach": "MARS APPROACH", "flip": "FLIP FOR INSERTION",
		"burn": "ORBIT INSERTION"}.get(phase, "MARS ORBIT")
	_line(caps, y + 34.0, title, HudStyle.LABEL, Color(HudStyle.CYAN, a), cx)
	_line(HudStyle.font("mono", 30), y + 72.0, clock_text, 30, Color(HudStyle.TEXT, a), cx)
	_draw_diagram(Vector2(cx, y + 195.0), a)
	if phase == "approach":
		_draw_gauge(cx + GAUGE_X, y, a)
	var tone := HudStyle.GREEN if in_corridor else HudStyle.AMBER
	_line(HudStyle.font("mono", 40), y + 340.0, "%.0f km" % periapsis, 40, Color(tone, a), cx)
	_line(caps, y + 366.0, "PERIAPSIS · CORRIDOR %.0f–%.0f" % [Tuning.ARRIVAL_TARGET_KM - Tuning.ARRIVAL_CORRIDOR_KM,
		Tuning.ARRIVAL_TARGET_KM + Tuning.ARRIVAL_CORRIDOR_KM], HudStyle.LABEL, Color(HudStyle.TEXT_DIM, a), cx)
	var last: String = {"flip": "TURNING ENGINE FIRST", "burn": "BRAKING INTO ORBIT", "approach": order()}.get(phase,
		"CAPTURE COMPLETE" if closed >= 1.0 or phase == "done" else "TRIMMING THE ORBIT")
	_line(caps, y + 400.0, last, HudStyle.LABEL, Color(HudStyle.TEXT, a), cx)


## What to do now, while trimming.
func order() -> String:
	var what := "IN THE BAND"
	if not in_corridor:
		what = "HOLD S TO LOWER" if periapsis > Tuning.ARRIVAL_TARGET_KM else "HOLD W TO RAISE"
	return "%s · BURN IN %d s" % [what, ceili(countdown)]


## Screen y of an altitude on the gauge, below the frame's top.
func gauge_y(km: float) -> float:
	return remap(clampf(km, GAUGE_KM.x, GAUGE_KM.y), GAUGE_KM.x, GAUGE_KM.y, GAUGE_Y.y, GAUGE_Y.x)


## A vertical altitude bar: the green band, and the marker to bring into it.
func _draw_gauge(x: float, y: float, a: float) -> void:
	draw_rect(Rect2(x - 3.0, y + GAUGE_Y.x, 6.0, GAUGE_Y.y - GAUGE_Y.x), Color(HudStyle.TEXT_DIM, 0.45 * a))
	var top := gauge_y(Tuning.ARRIVAL_TARGET_KM + Tuning.ARRIVAL_CORRIDOR_KM)
	var bottom := gauge_y(Tuning.ARRIVAL_TARGET_KM - Tuning.ARRIVAL_CORRIDOR_KM)
	draw_rect(Rect2(x - 9.0, y + top, 18.0, bottom - top), Color(HudStyle.GREEN, 0.85 * a))
	var at := y + gauge_y(periapsis)
	var tone := Color(HudStyle.GREEN if in_corridor else HudStyle.AMBER, a)
	draw_line(Vector2(x - 12.0, at), Vector2(x + 12.0, at), Color(HudStyle.TEXT, a), 3.0)
	draw_colored_polygon(PackedVector2Array([Vector2(x + 14.0, at), Vector2(x + 28.0, at - 9.0),
		Vector2(x + 28.0, at + 9.0)]), tone)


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
	if phase in ["orbit", "done"]:
		# Closes from where the ship passed closest, underneath.
		draw_arc(mid, low, PI * 0.5, PI * 0.5 + TAU * (1.0 if phase == "done" else closed), 96, tone, 2.0, true)
		return
	# Comes in from the right and bends round the planet, closest underneath.
	var path := PackedVector2Array()
	for i in 25:
		var t := i / 24.0
		var angle := lerpf(-0.15, PI * 0.5, t)
		var r := low + pow(1.0 - t, 2.0) * 60.0
		path.append(mid + Vector2(cos(angle), sin(angle)) * r)
	for i in range(0, path.size() - 1, 1):
		draw_line(path[i], path[i + 1], tone, 2.0, true)
	draw_circle(path[path.size() - 1], 4.0, tone)
	draw_circle(path[0], 3.0, Color(HudStyle.TEXT, a))
