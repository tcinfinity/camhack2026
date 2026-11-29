class_name LandingSim
extends RefCounted
## The TRUE lander of the dust-storm landing (CB-002 §1.4): no nodes, no input,
## no clock of its own. Commands change it through apply(); step(dt) flies it.
## Deterministic (the gusts are a function of its own time), so a copy() can be
## stepped ahead, which is how the autopilot allows for the delay. Owner: E.
##
## pos is metres over the ground seen from above (x right, y screen-up) from the
## pad's centre; alt is the height of the footpads. tilt (x, y radians) pushes
## the lander that way. level is the throttle: real thrust, LANDING_THRUST at 1,
## against Mars gravity, burning fuel (seconds of full throttle). The engines
## stop at cutoff or flame-out, and then it free-falls. Gusts each come from a
## new side and are announced by next_gust() before they hit.

## The side each gust pushes towards (degrees, 0 = right, 90 = screen-up) and
## its strength, in turn.
const GUSTS: Array[Vector2] = [Vector2(-25.0, 1.0), Vector2(170.0, 1.0), Vector2(260.0, 0.9),
	Vector2(60.0, 0.85), Vector2(215.0, 0.95), Vector2(0.0, 1.0)]

var pos := Vector2.ZERO
var alt := 0.0
var vel := Vector2.ZERO      # drift, m/s
var vy := -Tuning.LANDING_START_DESCENT   # up is positive
var tilt := Vector2.ZERO
var level := Tuning.LANDING_START_LEVEL
var fuel := Tuning.LANDING_FUEL_S
var flameout := false
var tilt_input := Vector2.ZERO
var throttle_input := 0      # -1 | 0 | 1
var engines := true
var outcome := ""            # "" | "soft" | "hard" | "crash"
var time := 0.0
var touchdown := Vector3.ZERO  # (descent, drift, tilt) at contact
var gusts := true
var gust_period := Tuning.LANDING_GUST_PERIOD_S


func _init(start_alt := Tuning.LANDING_START_ALT_M, fuel_s := Tuning.LANDING_FUEL_S,
		period := Tuning.LANDING_GUST_PERIOD_S) -> void:
	alt = start_alt
	fuel = fuel_s
	gust_period = period
	vel = Tuning.LANDING_START_DRIFT


func apply(cmd: Dictionary) -> void:
	match cmd.get("type", ""):
		"tilt":
			tilt_input = Vector2(clampf(cmd.get("x", 0.0), -1.0, 1.0), clampf(cmd.get("y", 0.0), -1.0, 1.0))
		"throttle":
			throttle_input = 1 if cmd.get("on", false) else (-1 if cmd.get("down", false) else 0)
		"cutoff":
			engines = false


## Sideways push of the wind (m/s^2) at time t: calm, then gust after gust.
func wind(t: float) -> Vector2:
	var since := t - first_gust_s()
	if not gusts or since < 0.0:
		return Vector2.ZERO
	var i := int(since / gust_period)
	var from := _gust(i - 1) if i > 0 else Vector2.ZERO
	return from.lerp(_gust(i), clampf(fmod(since, gust_period) / Tuning.LANDING_GUST_RAMP_S, 0.0, 1.0))


## How a gust rolls the lander as it hits (rad/s) at time t.
func gust_roll(t: float) -> Vector2:
	var since := t - first_gust_s()
	if not gusts or since < 0.0 or fmod(since, gust_period) > Tuning.LANDING_GUST_KICK_S:
		return Vector2.ZERO
	return _gust(int(since / gust_period)) / Tuning.LANDING_WIND * Tuning.LANDING_GUST_KICK


## The gust about to hit, once it is within the warning time:
## {"push": Vector2 (as wind()), "in": seconds}, else {}.
func next_gust(t: float) -> Dictionary:
	if not gusts:
		return {}
	var i := maxi(ceili((t - first_gust_s()) / gust_period), 0)
	var wait := first_gust_s() + i * gust_period - t
	return {"push": _gust(i), "in": wait} if wait <= warn_s() else {}


## Seconds ahead a gust is announced: after the feed's delay and the command's,
## LANDING_GUST_REACT_S is left to choose (CB-003).
static func warn_s() -> float:
	return maxf(Tuning.LANDING_GUST_WARN_S,
		Tuning.LANDING_DELAY + Tuning.FEED_DELAY + Tuning.LANDING_GUST_REACT_S)


## The first gust waits for its whole warning.
static func first_gust_s() -> float:
	return maxf(Tuning.LANDING_GUST_FIRST_S, warn_s())


func _gust(i: int) -> Vector2:
	var g := GUSTS[i % GUSTS.size()]
	return Vector2.from_angle(deg_to_rad(g.x)) * g.y * Tuning.LANDING_WIND


## True once falling this fast at this height means braking has to start now.
## `lag` is how long a throttle command takes to act.
static func brake_now(height: float, descent: float, lag: float) -> bool:
	var safe := Tuning.LANDING_SOFT.x * 0.5
	if descent <= safe:
		return false
	var decel := (Tuning.LANDING_THRUST - Tuning.LANDING_GRAVITY) * 0.75   # some margin
	var ramp := 0.8 / Tuning.LANDING_LEVEL_RATE                            # throttling up
	return descent * (lag + ramp) + (descent * descent - safe * safe) / (2.0 * decel) >= height


func step(dt: float) -> void:
	if outcome != "":
		return
	time += dt
	# The air settles a little right above the ground.
	var exposure := clampf(alt / 12.0, 0.35, 1.0)
	if engines:
		level = clampf(level + throttle_input * Tuning.LANDING_LEVEL_RATE * dt, 0.0, 1.0)
		fuel = maxf(fuel - level * dt, 0.0)
		if fuel <= 0.0:
			engines = false
			flameout = true
		tilt += (tilt_input * Tuning.LANDING_TILT_RATE + gust_roll(time) * exposure) * dt
		tilt -= tilt * Tuning.LANDING_SELF_LEVEL * dt
		tilt = tilt.limit_length(Tuning.LANDING_TILT_MAX)
		vel += Vector2(sin(tilt.x), sin(tilt.y)) * Tuning.LANDING_TILT_ACCEL * dt
	vy += ((level * Tuning.LANDING_THRUST if engines else 0.0) - Tuning.LANDING_GRAVITY) * dt
	vel += wind(time) * exposure * dt
	vel -= vel * Tuning.LANDING_DRAG * dt
	pos += vel * dt
	alt += vy * dt
	if alt <= 0.0:
		_touch_down()


## How a touchdown with these numbers ends. Landing with the engines still
## running blasts the ground under the legs: never better than "hard".
static func judge(descent: float, drift: float, lean: float, engines_on: bool, off_pad := 0.0) -> String:
	var soft := Tuning.LANDING_SOFT
	var hard := Tuning.LANDING_HARD
	if descent > hard.x or drift > hard.y or lean > hard.z or off_pad > Tuning.LANDING_PAD_CRASH_M:
		return "crash"
	if descent > soft.x or drift > soft.y or lean > soft.z or engines_on or off_pad > Tuning.LANDING_PAD_M:
		return "hard"
	return "soft"


func _touch_down() -> void:
	alt = 0.0
	touchdown = Vector3(maxf(-vy, 0.0), vel.length(), tilt.length())
	outcome = judge(touchdown.x, touchdown.y, touchdown.z, engines, pos.length())
	engines = false
	vy = 0.0
	vel = Vector2.ZERO


func copy() -> LandingSim:
	var c := LandingSim.new()
	for p: String in ["pos", "alt", "vel", "vy", "tilt", "level", "fuel", "flameout", "tilt_input",
			"throttle_input", "engines", "outcome", "time", "touchdown", "gusts", "gust_period"]:
		c.set(p, get(p))
	return c
