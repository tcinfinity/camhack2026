class_name LaunchRocket
extends RefCounted
## The TRUE rocket of the Launch mission: pure simulation, no nodes. Only
## commands delivered by Link change it (apply), step() runs every physics tick.
##
## Liftoff: holding the throttle fills it; letting go inside the green zone
## lifts off. Letting go outside it, or holding until it is full, resets the
## throttle and counts a miss. In flight the rocket moves in a box (x, y)
## towards the held direction.

var throttle := 0.0
var holding := false
var launched := false
var misses := 0
var pos := Vector2.ZERO
var vel := Vector2.ZERO
var axis := Vector2.ZERO
var hull := Tuning.HULL_MAX


func apply(cmd: Dictionary) -> void:
	match cmd.get("type", ""):
		"throttle":
			_throttle(bool(cmd.get("on", false)))
		"axis":
			axis = Vector2(float(cmd.get("x", 0.0)), float(cmd.get("y", 0.0))).limit_length(1.0)


func step(dt: float) -> void:
	if not launched:
		if holding:
			throttle += dt / Tuning.LAUNCH_THROTTLE_FILL_S
			if throttle >= 1.0:
				_miss()
		return
	vel = vel.move_toward(axis * Tuning.LAUNCH_STEER_SPEED, Tuning.LAUNCH_STEER_ACCEL * dt)
	pos += vel * dt
	var box := Tuning.LAUNCH_BOX
	if absf(pos.x) > box.x:
		pos.x = clampf(pos.x, -box.x, box.x)
		vel.x = 0.0
	if absf(pos.y) > box.y:
		pos.y = clampf(pos.y, -box.y, box.y)
		vel.y = 0.0


func get_true_state() -> Dictionary:
	return {
		"position": Vector3(pos.x, pos.y, 0.0), "throttle": throttle, "launched": launched,
		"misses": misses, "hull": hull,
	}


## One hit on the hull (never below 0).
func damage() -> void:
	hull = maxi(hull - 1, 0)


## Inside the green band drawn on the gauge.
static func in_green(level: float) -> bool:
	return level >= Tuning.LAUNCH_GREEN_MIN and level <= Tuning.LAUNCH_GREEN_MAX


## A release lifts off here: the drawn band plus a small grace on each side,
## because the release reaches the rocket a tick after the key is let go.
static func release_ok(level: float) -> bool:
	return level >= Tuning.LAUNCH_GREEN_MIN - Tuning.LAUNCH_GREEN_GRACE \
		and level <= Tuning.LAUNCH_GREEN_MAX + Tuning.LAUNCH_GREEN_GRACE


func _throttle(on: bool) -> void:
	if launched:
		return
	if on:
		holding = true
		return
	if not holding:
		return
	holding = false
	if release_ok(throttle):
		launched = true
	else:
		_miss()


func _miss() -> void:
	holding = false
	throttle = 0.0
	misses += 1
