class_name EarthStaging
extends RefCounted
## What makes cutoff and separation look real: the plume dying down, a puff of
## leftover gas, the separation pushers and the two stages' attitude (Rcs): the
## upper stage steadies itself on its jets, the spent one tumbles. Looks only; EarthOrbitWorld drives it from the thrust and the time since
## separation, so the cutscene's timings stay EarthLaunch's. Owner: E.

const TAIL_S := 0.8            # in this long a cut engine's plume falls to an eighth
const SEP_MOTOR_S := 0.35
## Body rad/s the separation leaves each stage with (y = about its axis).
const UPPER_KICK := Vector3(0.05, 0.14, -0.12)
const CLEAR_S := 0.35          # the upper stage holds its fire until it is clear
const SPENT_KICK := Vector3(0.03, 0.11, 0.13)
## What the engine shutting down leaves behind.
const CUTOFF_KICK := Vector3(-0.02, -0.07, 0.03)
## Centres of mass, height up the rocket.
const UPPER_COM := Vector3(0.0, EarthOrbitWorld.PIVOT_Y, 0.0)
const SPENT_COM := Vector3(0.0, EarthRocket.STAGE_AT * 0.5, 0.0)

## Plume strength shown (the thrust, then its tail-off).
var first := 0.0
var upper := 0.0
## Counters for the sound: engine cutoffs and separations (pulses: upper_rcs).
var cutoffs := 0
var separations := 0

var upper_rcs: Rcs
var spent_rcs: Rcs
var sep_motors: Array[Node3D] = []

var _first_thrust := 0.0
var _upper_thrust := 0.0
var _sep := -1.0
var _puff_first: GPUParticles3D
var _puff_upper: GPUParticles3D


func _init(rocket: EarthRocket) -> void:
	upper_rcs = Rcs.new(rocket.upper, UPPER_COM, _pods(EarthRocket.RCS_UPPER_Y))
	spent_rcs = Rcs.new(rocket.first_stage, SPENT_COM, _pods(EarthRocket.RCS_FIRST_Y))
	spent_rcs.mode = "free"
	# Cold-gas pushers on the interstage: they back the spent stage off.
	for i in 4:
		var a := TAU * i / 4.0
		var out := Vector3(cos(a), 0.0, sin(a))
		var motor := Rcs.jet(Vector2(3.0, 0.5))
		motor.position = out * (EarthRocket.RADIUS + 0.05) + Vector3(0, EarthRocket.INTERSTAGE.y - 0.5, 0)
		motor.quaternion = Quaternion(Vector3.DOWN, (out * 0.6 + Vector3.UP).normalized())
		motor.visible = false
		rocket.first_stage.add_child(motor)
		sep_motors.append(motor)
	# Unburnt propellant leaving the nozzles at cutoff.
	_puff_first = _puff(rocket.first_stage, Vector3(0, -0.8, 0), 60, 0.9, 3.0, Vector2(6.0, 16.0),
		Vector3.DOWN, 55.0, Color(0.92, 0.93, 0.96, 0.1))
	_puff_upper = _puff(rocket.upper, Vector3(0, EarthRocket.UPPER_NOZZLE_Y - 0.3, 0), 40, 0.7, 1.6,
		Vector2(5.0, 12.0), Vector3.DOWN, 60.0, Color(0.85, 0.9, 1.0, 0.08))


## first_thrust / upper_thrust: as commanded now (0..1). sep: seconds since
## separation, < 0 before.
func update(first_thrust: float, upper_thrust: float, sep: float, dt: float) -> void:
	if _first_thrust > 0.05 and first_thrust <= 0.05:
		cutoffs += 1
		_puff_first.restart()
	if sep >= 0.0 and _sep < 0.0:
		separations += 1
		upper_rcs.kick(UPPER_KICK)
		upper_rcs.wait(CLEAR_S)
		spent_rcs.kick(SPENT_KICK)
	elif sep < 0.0 and _sep >= 0.0:   # skipped back past it
		upper_rcs.reset()
		spent_rcs.reset("free")
	if _upper_thrust > 0.05 and upper_thrust <= 0.05:
		cutoffs += 1
		_puff_upper.restart()
		upper_rcs.mode = "hold"
		upper_rcs.kick(CUTOFF_KICK)
	elif upper_thrust > 0.05:
		upper_rcs.mode = "gimbal"   # the engine steers while it burns
	_first_thrust = first_thrust
	_upper_thrust = upper_thrust
	var left := pow(0.12, dt / TAIL_S)
	first = maxf(first_thrust, first * left)
	upper = maxf(upper_thrust, upper * left)
	_sep = sep
	for motor in sep_motors:
		motor.visible = sep >= 0.0 and sep < SEP_MOTOR_S
		motor.scale = Vector3.ONE * (1.0 - 0.6 * clampf(sep / SEP_MOTOR_S, 0.0, 1.0))

	# Before separation the two are one rocket: nothing turns on its own.
	if sep < 0.0 and upper_thrust <= 0.05 and separations == 0:
		return
	upper_rcs.step(dt)
	if sep >= 0.0:
		spent_rcs.step(dt)


func _pods(y: float) -> Dictionary:
	return {"y": y, "radius": EarthRocket.RADIUS + 0.14, "angle": EarthRocket.RCS_ANGLE}


func _puff(parent: Node3D, at: Vector3, amount: int, life: float, size: float, speed: Vector2,
		direction: Vector3, spread: float, color: Color) -> GPUParticles3D:
	var p := EarthFx.particles({"amount": amount, "life": life, "direction": direction,
		"spread": spread, "speed": speed, "damping": Vector2(1.0, 3.0), "size": size,
		"grow": Vector2(0.4, 2.4), "local": true,
		"colors": [color, Color(color.r, color.g, color.b, 0.0)]})
	p.one_shot = true
	p.explosiveness = 0.85
	p.position = at
	parent.add_child(p)
	return p
