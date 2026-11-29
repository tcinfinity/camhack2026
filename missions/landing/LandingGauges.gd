class_name LandingGauges
extends Control
## The landing instruments, drawn from telemetry: altitude, vertical speed,
## horizontal drift, tilt and distance from the pad against the soft limits, the
## descent tape with its safe band, the throttle and fuel bars, a centre reticle
## (drift arrow, tilt dot, the way to the pad), the gust warning, the blowing
## dust of the storm and the touchdown verdict. Style from hud/HudStyle.gd.
## Owner: E.

const COLUMN_W := 250.0
const RIGHT := 48.0
const THROTTLE_SIZE := Vector2(56.0, 200.0)   # the vertical solid thruster bar
const FUEL_SIZE := Vector2(30.0, 200.0)
const TAPE := Rect2(64.0, 0.0, 18.0, 300.0)   # the descent-speed tape (x, size)
const TAPE_MAX := 16.0                         # m/s at the bottom of the tape
const FUEL_LOW := 0.25
const DRIFT_PX := 46.0       # reticle: pixels per m/s of drift
const TILT_PX := 330.0       # reticle: pixels per radian of tilt
const STREAKS := 140

var flight: Dictionary = Tuning.LANDING_FLIGHT
var verdict := ""
var verdict_detail := ""
var verdict_color := HudStyle.TEXT
var verdict_choice := ""     # the keys on offer under the verdict

var _state := {}
var _time := 0.0
var _drift_streak := Vector2.ZERO
var _seeds: Array[Vector3] = []


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in STREAKS:
		_seeds.append(Vector3(rng.randf(), rng.randf(), rng.randf()))


func show_state(state: Dictionary, dt: float) -> void:
	_state = state
	_time += dt
	# Streaks blow mostly sideways, bent by the gust of the moment.
	var wind: Vector2 = state["wind"]
	_drift_streak += Vector2(620.0 + wind.x * 900.0, 150.0 - wind.y * 900.0) * dt
	queue_redraw()


## Green inside the soft limit, amber inside the hard one, else red.
static func grade(value: float, soft: float, hard: float) -> Color:
	if value <= soft:
		return HudStyle.GREEN
	return HudStyle.AMBER if value <= hard else HudStyle.RED


func _draw() -> void:
	if _state.is_empty():
		return
	_draw_storm()
	var at: Vector3 = _state["position"]
	var vel: Vector3 = _state["velocity"]
	var tilt: Vector2 = _state["tilt"]
	var drift := Vector2(vel.x, vel.z)
	var soft := Tuning.LANDING_SOFT
	var hard := Tuning.LANDING_HARD
	if verdict == "":
		_draw_reticle(drift, tilt, grade(drift.length(), soft.y, hard.y), grade(tilt.length(), soft.z, hard.z))
	var off := Vector2(at.x, at.z).length()
	var x := size.x - RIGHT - COLUMN_W
	var y := size.y * 0.335   # under the HUD's notifications
	y = _row(x, y, "ALTITUDE", "%.1f m" % maxf(at.y, 0.0), HudStyle.AMBER, 40)
	var descent := maxf(-vel.y, 0.0)
	y = _row(x, y, "DRIFT", "%.1f m/s" % drift.length(), grade(drift.length(), soft.y, hard.y), 30)
	y = _row(x, y, "TILT", "%.0f°" % rad_to_deg(tilt.length()), grade(tilt.length(), soft.z, hard.z), 30)
	_row(x, y, "FROM PAD", "%.0f m" % off, grade(off, Tuning.LANDING_PAD_M, Tuning.LANDING_PAD_CRASH_M), 30)
	_draw_tape(descent, maxf(at.y, 0.0))
	_draw_engine()
	if verdict == "":
		_draw_pad_arrow(Vector2(-at.x, at.z))
		_draw_gust()
	else:
		_draw_verdict()


## Left: how fast it is falling, against the speed that touches down safely.
func _draw_tape(descent: float, alt: float) -> void:
	var soft := Tuning.LANDING_SOFT.x
	var hard := Tuning.LANDING_HARD.x
	var bar := Rect2(TAPE.position.x, size.y * 0.30, TAPE.size.x, TAPE.size.y)
	var at := func(v: float) -> float: return bar.position.y + bar.size.y * clampf(v / TAPE_MAX, 0.0, 1.0)
	for band: Array in [[0.0, soft, HudStyle.GREEN], [soft, hard, HudStyle.AMBER], [hard, TAPE_MAX, HudStyle.RED]]:
		draw_rect(Rect2(bar.position.x, at.call(band[0]), bar.size.x, at.call(band[1]) - at.call(band[0])),
			Color(band[2] as Color, 0.4))
	var y: float = at.call(descent)
	var colour := grade(descent, soft, hard)
	draw_colored_polygon(PackedVector2Array([Vector2(bar.end.x + 2.0, y), Vector2(bar.end.x + 16.0, y - 9.0),
		Vector2(bar.end.x + 16.0, y + 9.0)]), colour)
	draw_line(Vector2(bar.position.x, y), Vector2(bar.end.x, y), HudStyle.TEXT, 2.0)
	var caps := HudStyle.font("caps_bold", HudStyle.LABEL)
	_label(caps, Vector2(bar.position.x, bar.position.y - 16.0), "DESCENT m/s", HudStyle.TEXT_DIM)
	_label(HudStyle.font("mono", 30), Vector2(bar.end.x + 24.0, y + 11.0), "%.1f" % descent, colour, 30)
	_label(caps, Vector2(bar.end.x + 24.0, at.call(soft * 0.5) + 6.0), "SAFE TO TOUCH DOWN", HudStyle.GREEN)
	if verdict == "" and _state["engines"] and LandingSim.brake_now(alt, descent, Link.delay, flight):
		# In the middle, under the reticle, where the eyes are.
		var middle := Vector2(size.x * 0.5 - 220.0, size.y * 0.66)
		if fmod(_time, 0.5) < 0.35:
			HudStyle.draw_text(self, HudStyle.font("title", 40), middle, "BRAKE NOW", 40, HudStyle.RED,
				HORIZONTAL_ALIGNMENT_CENTER, 440.0)
		HudStyle.draw_text(self, caps, middle + Vector2(0.0, 30.0), "HOLD SPACE", HudStyle.LABEL, HudStyle.TEXT,
			HORIZONTAL_ALIGNMENT_CENTER, 440.0)


## Bottom right: the throttle (with the setting that holds the speed) and fuel.
func _draw_engine() -> void:
	var engines: bool = _state["engines"]
	var level: float = _state["level"]
	var fuel: float = _state["fuel"]
	var top := size.y - THROTTLE_SIZE.y - 140.0   # above the hull bar
	var bar := Rect2(Vector2(size.x - RIGHT - THROTTLE_SIZE.x - 16.0, top), THROTTLE_SIZE)
	SolidBar.draw(self, bar, level if engines else 0.0, HudStyle.AMBER)
	var hover := bar.end.y - bar.size.y * float(flight["gravity"]) / float(flight["thrust"])
	draw_line(Vector2(bar.position.x - 10.0, hover), Vector2(bar.end.x + 10.0, hover), HudStyle.CYAN, 2.0)
	var caps := HudStyle.font("caps_bold", HudStyle.LABEL)
	var mono := HudStyle.font("mono", HudStyle.LABEL)
	_centre(caps, bar, -34.0, "SPACE  ▲ MORE", HudStyle.TEXT)
	_centre(mono, bar, -12.0, "THRUST %d%%" % roundi(level * 100.0) if engines else "ENGINES OFF",
		HudStyle.AMBER)
	_centre(caps, bar, bar.size.y + 24.0, "SHIFT  ▼ LESS", HudStyle.TEXT)
	_centre(caps, bar, bar.size.y + 48.0, "E  CUT", HudStyle.TEXT_DIM)

	var tank := Rect2(Vector2(bar.position.x - FUEL_SIZE.x - 120.0, top), FUEL_SIZE)
	var colour := HudStyle.CYAN if fuel > FUEL_LOW else HudStyle.RED
	SolidBar.draw(self, tank, fuel, colour)
	_centre(caps, tank, -34.0, "FUEL", HudStyle.TEXT)
	_centre(mono, tank, -12.0, "%d%%" % roundi(fuel * 100.0), colour)
	if _state["flameout"]:
		_centre(caps, tank, tank.size.y + 24.0, "OUT OF FUEL", HudStyle.RED)
	elif fuel <= FUEL_LOW:
		_centre(caps, tank, tank.size.y + 24.0, "LOW FUEL", HudStyle.RED)
	_label(mono, Vector2(bar.position.x - 74.0, hover + 5.0), "HOVER", HudStyle.CYAN)


## A dashed line from the reticle towards the pad, when it is not underneath.
func _draw_pad_arrow(to_pad: Vector2) -> void:
	if to_pad.length() <= Tuning.LANDING_PAD_M * 0.5:
		return
	var c := size * 0.5
	var dir := Vector2(to_pad.x, -to_pad.y).normalized()
	var tip := c + dir * 190.0
	draw_dashed_line(c + dir * 74.0, tip, HudStyle.CYAN, 3.0, 10.0)
	draw_colored_polygon(PackedVector2Array([tip + dir * 16.0, tip + dir.orthogonal() * 9.0,
		tip - dir.orthogonal() * 9.0]), HudStyle.CYAN)
	_label(HudStyle.font("caps_bold", HudStyle.LABEL), tip + dir * 44.0 - Vector2(20.0, -6.0), "PAD", HudStyle.CYAN)


## The announced gust: which way it will push and the key that leans against it.
func _draw_gust() -> void:
	var gust: Array = _state["gust"]
	if gust.is_empty():
		return
	var push := Vector2(gust[0], -gust[1]).normalized()   # screen coordinates
	var at := Vector2(size.x * 0.5, size.y * 0.235)
	var w := 620.0
	draw_rect(Rect2(at.x - w * 0.5, at.y - 34.0, w, 78.0), HudStyle.PANEL_BG)
	for i in 3:
		var p := at + Vector2(-w * 0.5 + 58.0, 5.0) + push * (i - 1) * 18.0
		draw_polyline(PackedVector2Array([p - push * 7.0 + push.orthogonal() * 11.0, p + push * 7.0,
			p - push * 7.0 - push.orthogonal() * 11.0]), Color(HudStyle.AMBER, 0.45 + 0.27 * i), 4.0, true)
	HudStyle.draw_text(self, HudStyle.font("title", 28), Vector2(at.x - w * 0.5, at.y), "GUST IN %.1f s" % gust[2],
		28, HudStyle.AMBER, HORIZONTAL_ALIGNMENT_CENTER, w)
	HudStyle.draw_text(self, HudStyle.font("caps_bold", HudStyle.LABEL), Vector2(at.x - w * 0.5, at.y + 30.0),
		"PUSHING %s · LEAN AGAINST IT WITH %s" % [side_name(Vector2(gust[0], gust[1])),
			key_against(Vector2(gust[0], gust[1]))], HudStyle.LABEL, HudStyle.TEXT, HORIZONTAL_ALIGNMENT_CENTER, w)


## The side a push (x right, y screen-up) goes to, in words.
static func side_name(push: Vector2) -> String:
	if absf(push.x) >= absf(push.y):
		return "RIGHT" if push.x > 0.0 else "LEFT"
	return "UP" if push.y > 0.0 else "DOWN"


## The tilt key that leans into that push.
static func key_against(push: Vector2) -> String:
	return {"RIGHT": "A", "LEFT": "D", "UP": "S", "DOWN": "W"}[side_name(push)]


func _label(font: Font, at: Vector2, text: String, colour: Color, font_size := HudStyle.LABEL) -> void:
	HudStyle.draw_text(self, font, at, text, font_size, colour)


## Centred over or under a bar, `dy` from its top.
func _centre(font: Font, bar: Rect2, dy: float, text: String, colour: Color) -> void:
	HudStyle.draw_text(self, font, Vector2(bar.get_center().x - 110.0, bar.position.y + dy), text,
		HudStyle.LABEL, colour, HORIZONTAL_ALIGNMENT_CENTER, 220.0)


func _row(x: float, y: float, label: String, value: String, colour: Color, value_size: int) -> float:
	HudStyle.draw_text(self, HudStyle.font("caps_bold", HudStyle.LABEL), Vector2(x, y), label,
		HudStyle.LABEL, HudStyle.TEXT_DIM, HORIZONTAL_ALIGNMENT_RIGHT, COLUMN_W)
	HudStyle.draw_text(self, HudStyle.font("mono", value_size), Vector2(x, y + value_size + 2.0), value,
		value_size, colour, HORIZONTAL_ALIGNMENT_RIGHT, COLUMN_W)
	return y + value_size + 22.0


## Centre: a ring, an arrow showing where the lander is sliding (steer against
## it) and a bubble showing which way it leans.
func _draw_reticle(drift: Vector2, tilt: Vector2, drift_colour: Color, tilt_colour: Color) -> void:
	var c := size * 0.5
	var ring := Tuning.LANDING_SOFT.z * TILT_PX
	draw_arc(c, ring, 0.0, TAU, 64, Color(HudStyle.TEXT, 0.35), 1.0, true)
	draw_line(c - Vector2(ring + 14.0, 0.0), c - Vector2(ring - 8.0, 0.0), Color(HudStyle.TEXT, 0.5), 1.0)
	draw_line(c + Vector2(ring - 8.0, 0.0), c + Vector2(ring + 14.0, 0.0), Color(HudStyle.TEXT, 0.5), 1.0)
	# Screen y is down, the lander's y is screen-up.
	draw_circle(c + Vector2(tilt.x, -tilt.y) * TILT_PX, 7.0, Color(tilt_colour, 0.85))
	var tip := c + Vector2(drift.x, -drift.y) * DRIFT_PX
	if drift.length() > 0.15:
		draw_line(c, tip, drift_colour, 2.5, true)
		var dir := (tip - c).normalized()
		draw_colored_polygon(PackedVector2Array([tip + dir * 10.0, tip + dir.orthogonal() * 6.0,
			tip - dir.orthogonal() * 6.0]), drift_colour)
	HudStyle.draw_text(self, HudStyle.font("caps", HudStyle.LABEL), Vector2(c.x - 220.0, c.y - ring - 18.0),
		"arrow: drift · keep the dot in the ring", HudStyle.LABEL, HudStyle.TEXT_DIM, HORIZONTAL_ALIGNMENT_CENTER, 440.0)


func _draw_storm() -> void:
	var wind: Vector2 = _state["wind"]
	var heading := Vector2(620.0 + wind.x * 900.0, 150.0 - wind.y * 900.0).normalized()
	var thick := 0.65 + 0.35 * sin(_time * 0.7) * sin(_time * 0.23 + 1.0)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.62, 0.36, 0.22, 0.07 + 0.07 * thick))
	for s in _seeds:
		var speed := 0.6 + s.z * 0.8
		var p := Vector2(s.x, s.y) * size + _drift_streak * speed
		p = p.posmodv(size)
		var length := 30.0 + 110.0 * s.z
		draw_line(p, p - heading * length, Color(0.93, 0.68, 0.48, (0.05 + 0.13 * s.z) * thick),
			1.0 + s.z * 2.0)


func _draw_verdict() -> void:
	var w := 760.0
	var at := Vector2(size.x * 0.5 - w * 0.5, size.y * 0.42)
	draw_rect(Rect2(at - Vector2(0.0, 56.0), Vector2(w, 112.0)), HudStyle.PANEL_BG)
	HudStyle.draw_text(self, HudStyle.font("title", 46), at, verdict, 46, verdict_color,
		HORIZONTAL_ALIGNMENT_CENTER, w)
	HudStyle.draw_text(self, HudStyle.font("mono", HudStyle.LABEL), at + Vector2(0.0, 34.0), verdict_detail,
		HudStyle.LABEL, HudStyle.TEXT, HORIZONTAL_ALIGNMENT_CENTER, w)
	if verdict_choice != "":
		draw_rect(Rect2(at + Vector2(0.0, 64.0), Vector2(w, 60.0)), HudStyle.PANEL_BG)
		HudStyle.draw_text(self, HudStyle.font("title", 28), at + Vector2(0.0, 104.0), verdict_choice,
			28, HudStyle.CYAN, HORIZONTAL_ALIGNMENT_CENTER, w)
