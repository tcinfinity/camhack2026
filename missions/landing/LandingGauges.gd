class_name LandingGauges
extends Control
## The landing instruments, drawn from telemetry: altitude, vertical speed,
## horizontal drift and tilt against the soft limits, the throttle, a centre
## reticle (drift arrow, tilt bubble), the blowing dust of the storm and the
## touchdown verdict. Style from hud/HudStyle.gd. Owner: E.

const COLUMN_W := 250.0
const RIGHT := 48.0
const THROTTLE_SIZE := Vector2(34.0, 160.0)   # the vertical solid thruster bar
const DRIFT_PX := 46.0       # reticle: pixels per m/s of drift
const TILT_PX := 330.0       # reticle: pixels per radian of tilt
const STREAKS := 140

var verdict := ""
var verdict_detail := ""
var verdict_color := HudStyle.TEXT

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
	var x := size.x - RIGHT - COLUMN_W
	var y := size.y * 0.36
	y = _row(x, y, "ALTITUDE", "%.1f m" % maxf(at.y, 0.0), HudStyle.AMBER, 52)
	var descent := maxf(-vel.y, 0.0)
	y = _row(x, y, "VERTICAL SPEED", "%+.1f m/s" % vel.y, grade(descent, soft.x, hard.x), 30)
	y = _row(x, y, "DRIFT", "%.1f m/s" % drift.length(), grade(drift.length(), soft.y, hard.y), 30)
	y = _row(x, y, "TILT", "%.0f°" % rad_to_deg(tilt.length()), grade(tilt.length(), soft.z, hard.z), 30)
	var engines: bool = _state["engines"]
	var level: float = _state["level"]
	var bar := Rect2(size.x - RIGHT - THROTTLE_SIZE.x, y - 14.0, THROTTLE_SIZE.x, THROTTLE_SIZE.y)
	SolidBar.draw(self, bar, level if engines else 0.0, HudStyle.AMBER)
	_row(x - THROTTLE_SIZE.x - 18.0, y + 70.0, "THROTTLE", "%d%%" % roundi(level * 100.0) if engines
		else "ENGINES OFF", HudStyle.TEXT if engines else HudStyle.AMBER, 30)
	if verdict != "":
		_draw_verdict()


func _row(x: float, y: float, label: String, value: String, colour: Color, value_size: int) -> float:
	HudStyle.draw_text(self, HudStyle.font("caps_bold", HudStyle.LABEL), Vector2(x, y), label,
		HudStyle.LABEL, HudStyle.TEXT_DIM, HORIZONTAL_ALIGNMENT_RIGHT, COLUMN_W)
	HudStyle.draw_text(self, HudStyle.font("mono", value_size), Vector2(x, y + value_size + 2.0), value,
		value_size, colour, HORIZONTAL_ALIGNMENT_RIGHT, COLUMN_W)
	return y + value_size + 34.0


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
	HudStyle.draw_text(self, HudStyle.font("caps", HudStyle.LABEL), Vector2(c.x - 150.0, c.y + ring + 34.0),
		"arrow: drift · dot: tilt", HudStyle.LABEL, HudStyle.TEXT_DIM, HORIZONTAL_ALIGNMENT_CENTER, 300.0)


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
