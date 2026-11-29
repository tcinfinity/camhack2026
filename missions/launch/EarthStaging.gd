class_name EarthStaging
extends RefCounted
## What makes cutoff and separation look real: the plume dying down, a puff of
## leftover gas, the separation motors and the cold-gas attitude jets. Looks
## only; EarthOrbitWorld drives it from the thrust and the time since
## separation, so the cutscene's timings stay EarthLaunch's. Owner: E.

const TAIL_S := 0.8            # in this long a cut engine's plume falls to an eighth
const BURST_S := 0.12          # one cold-gas pulse
const SEP_MOTOR_S := 0.45
const UPPER_PERIOD_S := 0.9    # pulses just after separation
const SETTLE_S := 2.6          # ... for this long
const IDLE_PERIOD_S := 2.4     # station keeping, engine off
const SPENT_PERIOD_S := 0.55   # the tumbling stage fighting its roll

## Plume strength shown (the thrust, then its tail-off).
var first := 0.0
var upper := 0.0
## Counters for the sound: engine cutoffs, separations, upper-stage pulses.
var cutoffs := 0
var separations := 0
var bursts := 0

var upper_jets: Array[Node3D] = []
var first_jets: Array[Node3D] = []
var sep_motors: Array[Node3D] = []

var _first_thrust := 0.0
var _upper_thrust := 0.0
var _idle := -1.0              # seconds since the second stage cut off
var _sep := -1.0
var _upper_on := false
var _puff_first: GPUParticles3D
var _puff_upper: GPUParticles3D
var _puff_sep: GPUParticles3D


func _init(rocket: EarthRocket) -> void:
	upper_jets = _jets(rocket.upper, EarthRocket.RCS_UPPER_Y)
	first_jets = _jets(rocket.first_stage, EarthRocket.RCS_FIRST_Y)
	# Retro motors on the interstage: they push the spent stage back.
	for i in 4:
		var a := TAU * i / 4.0
		var out := Vector3(cos(a), 0.0, sin(a))
		sep_motors.append(_jet(rocket.first_stage, out * (EarthRocket.RADIUS + 0.05)
			+ Vector3(0, EarthRocket.INTERSTAGE.y - 0.5, 0), (out * 0.6 + Vector3.UP).normalized(),
			0.28, 4.5, Color(1.0, 0.92, 0.75), Color(1.0, 0.55, 0.25), 0.8))
	# Unburnt propellant leaving the nozzles at cutoff.
	_puff_first = _puff(rocket.first_stage, Vector3(0, -0.8, 0), 90, 1.8, 4.0, Vector2(3.0, 11.0),
		Vector3.DOWN, 55.0, Color(0.92, 0.86, 0.8, 0.4))
	_puff_upper = _puff(rocket.upper, Vector3(0, EarthRocket.UPPER_NOZZLE_Y - 0.3, 0), 50, 1.5, 2.4,
		Vector2(2.0, 7.0), Vector3.DOWN, 60.0, Color(0.8, 0.88, 1.0, 0.25))
	# The ring of gas as the stages part.
	_puff_sep = _puff(rocket.upper, Vector3(0, EarthRocket.STAGE_AT - 0.3, 0), 80, 1.4, 1.8,
		Vector2(5.0, 11.0), Vector3.RIGHT, 180.0, Color(0.9, 0.93, 1.0, 0.45))
	(_puff_sep.process_material as ParticleProcessMaterial).flatness = 0.85


## first_thrust / upper_thrust: as commanded now (0..1). sep: seconds since
## separation, < 0 before.
func update(first_thrust: float, upper_thrust: float, sep: float, dt: float) -> void:
	if _first_thrust > 0.05 and first_thrust <= 0.05:
		cutoffs += 1
		_puff_first.restart()
	if _upper_thrust > 0.05 and upper_thrust <= 0.05:
		cutoffs += 1
		_idle = 0.0
		_puff_upper.restart()
	if upper_thrust > 0.05:
		_idle = -1.0
	elif _idle >= 0.0:
		_idle += dt
	_first_thrust = first_thrust
	_upper_thrust = upper_thrust
	var left := pow(0.12, dt / TAIL_S)
	first = maxf(first_thrust, first * left)
	upper = maxf(upper_thrust, upper * left)

	if sep >= 0.0 and _sep < 0.0:
		separations += 1
		_puff_sep.restart()
	_sep = sep
	for motor in sep_motors:
		motor.visible = sep >= 0.0 and sep < SEP_MOTOR_S
		motor.scale = Vector3.ONE * (1.0 - 0.6 * clampf(sep / SEP_MOTOR_S, 0.0, 1.0))

	var firing := false
	for i in upper_jets.size():
		var on := false
		if upper_thrust <= 0.05:
			if sep >= 0.1 and sep < SETTLE_S:
				on = _pulse(sep - 0.1 + (i % 2) * UPPER_PERIOD_S * 0.5, UPPER_PERIOD_S)
			elif _idle >= 0.6:
				on = _pulse(_idle - 0.6 + (i % 2) * IDLE_PERIOD_S * 0.5, IDLE_PERIOD_S)
		upper_jets[i].visible = on
		firing = firing or on
	if firing and not _upper_on:
		bursts += 1
	_upper_on = firing
	for i in first_jets.size():
		first_jets[i].visible = sep >= 0.35 and _pulse(sep - 0.35 + (i % 4) * 0.14, SPENT_PERIOD_S)


func _pulse(t: float, period: float) -> bool:
	return fmod(t, period) < BURST_S


## Two nozzles on each of the four pods (EarthRocket), firing outwards.
func _jets(stage: Node3D, y: float) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for i in 4:
		var a := TAU * i / 4.0 + EarthRocket.RCS_ANGLE
		var radial := Vector3(cos(a), 0.0, sin(a))
		var along := Vector3(-sin(a), 0.0, cos(a))
		var pair := Node3D.new()
		pair.position = radial * (EarthRocket.RADIUS + 0.1) + Vector3(0, y, 0)
		pair.visible = false
		stage.add_child(pair)
		var side := 1.0 if i % 2 == 0 else -1.0
		_jet(pair, along * side * 0.3, (along * side + radial * 0.7).normalized(), 0.2, 3.6,
			Color(0.9, 0.95, 1.0), Color(0.6, 0.7, 0.9), 0.45).visible = true
		_jet(pair, Vector3.ZERO, radial, 0.13, 2.2,
			Color(0.9, 0.95, 1.0), Color(0.6, 0.7, 0.9), 0.35).visible = true
		out.append(pair)
	return out


func _jet(parent: Node3D, at: Vector3, towards: Vector3, radius: float, length: float, core: Color,
		edge: Color, power: float) -> MeshInstance3D:
	var jet := EarthFx.plume(radius, length)
	var mat := jet.material_override as ShaderMaterial
	mat.set_shader_parameter("core", core)
	mat.set_shader_parameter("edge", edge)
	mat.set_shader_parameter("power", power)
	jet.position = at
	jet.quaternion = Quaternion(Vector3.DOWN, towards)
	jet.visible = false
	parent.add_child(jet)
	return jet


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
