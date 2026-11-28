class_name LandingSim
extends RefCounted
## The TRUE lander of the dust-storm landing (CB-002 §1.4): no nodes, no input,
## no clock of its own. Commands change it through apply(); step(dt) flies it.
## Deterministic (the gusts are a function of its own time), so a copy() can be
## stepped ahead, which is how the autopilot allows for the delay. Owner: E.
##
## pos is metres over the ground seen from above (x right, y screen-up); alt is
## the height of the footpads. tilt (x, y radians) pushes the lander that way.
## level is the throttle: it sets the descent rate the engines hold, from
## LANDING_VY_MIN (0) to LANDING_VY_MAX (1). After cutoff it free-falls.

var pos := Vector2.ZERO
var alt := 0.0
var vel := Vector2.ZERO      # drift, m/s
var vy := 0.0                # up is positive
var tilt := Vector2.ZERO
var level := Tuning.LANDING_START_LEVEL
var tilt_input := Vector2.ZERO
var throttle_input := 0      # -1 | 0 | 1
var engines := true
var outcome := ""            # "" | "soft" | "hard" | "crash"
var time := 0.0
var touchdown := Vector3.ZERO  # (descent, drift, tilt) at contact
var gusts := true


func _init(start_alt := Tuning.LANDING_START_ALT_M) -> void:
	alt = start_alt
	vel = Tuning.LANDING_START_DRIFT
	vy = lerpf(Tuning.LANDING_VY_MIN, Tuning.LANDING_VY_MAX, level)


func apply(cmd: Dictionary) -> void:
	match cmd.get("type", ""):
		"tilt":
			tilt_input = Vector2(clampf(cmd.get("x", 0.0), -1.0, 1.0), clampf(cmd.get("y", 0.0), -1.0, 1.0))
		"throttle":
			throttle_input = 1 if cmd.get("on", false) else (-1 if cmd.get("down", false) else 0)
		"cutoff":
			engines = false


## Sideways gust (m/s^2) and how it rolls the lander (rad/s) at time t.
func wind(t: float) -> Vector2:
	if not gusts:
		return Vector2.ZERO
	return Vector2(sin(t * 0.53 + 0.4) * 0.6 + sin(t * 1.31 + 2.0) * 0.4,
		sin(t * 0.47 + 2.6) * 0.6 + sin(t * 1.13 + 0.7) * 0.4) * Tuning.LANDING_WIND


func gust_roll(t: float) -> Vector2:
	if not gusts:
		return Vector2.ZERO
	return Vector2(sin(t * 0.91 + 1.1), sin(t * 0.77 + 3.9)) * Tuning.LANDING_GUST_TILT


func step(dt: float) -> void:
	if outcome != "":
		return
	time += dt
	# The air settles a little right above the ground.
	var exposure := clampf(alt / 12.0, 0.35, 1.0)
	if engines:
		level = clampf(level + throttle_input * Tuning.LANDING_LEVEL_RATE * dt, 0.0, 1.0)
		var want := lerpf(Tuning.LANDING_VY_MIN, Tuning.LANDING_VY_MAX, level)
		vy = move_toward(vy, want, Tuning.LANDING_VY_ACCEL * dt)
		tilt += (tilt_input * Tuning.LANDING_TILT_RATE + gust_roll(time) * exposure) * dt
		tilt -= tilt * Tuning.LANDING_SELF_LEVEL * dt
		tilt = tilt.limit_length(Tuning.LANDING_TILT_MAX)
		vel += Vector2(sin(tilt.x), sin(tilt.y)) * Tuning.LANDING_TILT_ACCEL * dt
	else:
		vy -= Tuning.LANDING_GRAVITY * dt
	vel += wind(time) * exposure * dt
	vel -= vel * Tuning.LANDING_DRAG * dt
	pos += vel * dt
	alt += vy * dt
	if alt <= 0.0:
		_touch_down()


## How a touchdown with these numbers ends. Landing with the engines still
## running blasts the ground under the legs: never better than "hard".
static func judge(descent: float, drift: float, lean: float, engines_on: bool) -> String:
	var soft := Tuning.LANDING_SOFT
	var hard := Tuning.LANDING_HARD
	if descent > hard.x or drift > hard.y or lean > hard.z:
		return "crash"
	if descent > soft.x or drift > soft.y or lean > soft.z or engines_on:
		return "hard"
	return "soft"


func _touch_down() -> void:
	alt = 0.0
	touchdown = Vector3(maxf(-vy, 0.0), vel.length(), tilt.length())
	outcome = judge(touchdown.x, touchdown.y, touchdown.z, engines)
	engines = false
	vy = 0.0
	vel = Vector2.ZERO


func copy() -> LandingSim:
	var c := LandingSim.new()
	for p: String in ["pos", "alt", "vel", "vy", "tilt", "level", "tilt_input", "throttle_input",
			"engines", "outcome", "time", "touchdown", "gusts"]:
		c.set(p, get(p))
	return c
