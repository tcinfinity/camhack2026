class_name Rcs
extends RefCounted
## Reaction control of one rigid body: its attitude and angular velocity, and
## the cold-gas nozzles that are the only thing that changes them. Looks only.
## Owner: E.
##
## Four pods round the body, each with nozzles up, down and both ways round.
## Rotating always takes a PAIR on opposite sides, so the pushes cancel and only
## the torque is left. The body moves by what the firing nozzles do, so what is
## seen and what turns cannot disagree.
##
## Modes: "free" (tumbling, no jets), "hold" (stop a disturbance, turn back to
## `target`, then drift inside a deadband between small pulses), "slew" (pulse, coast, opposite pulse, then
## hold) and "gimbal" (the main engine steers: no jets).

const MAX_STEP := 1.0 / 60.0
const MIN_PULSE_S := 0.1
const MAX_PULSE_S := 0.35
const GAP_S := 0.22            # between two attitude-hold pulses
const DEADBAND := 0.012        # rad
const DRIFT_RATE := 0.012      # rad/s back and forth inside the deadband
const TURN_S := 1.4            # shortest turn back after a disturbance
const TAIL_S := 0.07           # the gas thins out this fast after a valve shuts
const SHADER := preload("res://missions/launch/rcs_jet.gdshader")

var mode := "hold"
var attitude := Basis.IDENTITY   # body to rest frame
var rate := Vector3.ZERO         # rad/s, in body axes (y = along the body)
var target := Basis.IDENTITY
## Valve opening of each nozzle in the last step, 0..1 (a pair has one value).
var levels := PackedFloat32Array()
## {pos (body coords), exhaust (unit, body coords)}, matching `levels`.
var nozzles: Array[Dictionary] = []
var jets: Array[MeshInstance3D] = []
var pulses := 0                  # times the jets started up (for the sound)
var accel: float                 # rad/s^2 of one pitch or yaw pair, fully open
var roll_accel: float
var roll_inertia: float          # about the body axis, of that about the others

var _body: Node3D
var _com: Vector3
var _strength := PackedFloat32Array()
var _couples: Array[Dictionary] = []   # {nozzles: [i, j], axis: unit torque}
var _pulse := Vector3.ZERO       # commanded rad/s^2 of the attitude-hold pulse
var _pulse_left := 0.0
var _gap := 0.0
var _slew := {}                  # {axis, rate, pulse, seconds, t}
var _firing := false


## `body` turns about `com`. `pods`: {y, radius, angle of the first pod}.
## `size`: length of a jet and its radius at the far end.
func _init(body: Node3D, com: Vector3, pods: Dictionary, size := Vector2(4.6, 0.6),
		transverse := 0.4, roll := 0.9, inertia := 0.25) -> void:
	_body = body
	_com = com
	accel = transverse
	roll_accel = roll
	roll_inertia = inertia
	var ups: Array[int] = []
	var downs: Array[int] = []
	var with: Array[int] = []      # push the way of increasing angle
	var against: Array[int] = []
	for k in 4:
		var a: float = float(pods["angle"]) + TAU * k / 4.0
		var out := Vector3(cos(a), 0.0, sin(a))
		var round_way := Vector3(-sin(a), 0.0, cos(a))
		var at: Vector3 = out * float(pods["radius"]) + Vector3(0.0, float(pods["y"]), 0.0)
		var reach := size.x * 0.08
		# A nozzle pushes the body the opposite way to its exhaust.
		ups.append(_nozzle(at + Vector3.DOWN * reach, (Vector3.DOWN + out * 0.3).normalized(), size))
		downs.append(_nozzle(at + Vector3.UP * reach, (Vector3.UP + out * 0.3).normalized(), size))
		with.append(_nozzle(at - round_way * reach, (-round_way + out * 0.3).normalized(), size))
		against.append(_nozzle(at + round_way * reach, (round_way + out * 0.3).normalized(), size))
	for k in 4:
		_couple(ups[k], downs[(k + 2) % 4])
	_couple(with[0], with[2])
	_couple(against[0], against[2])
	levels.resize(nozzles.size())
	_strength.resize(nozzles.size())


## Body axis of the torque of pitch/yaw pair `k` (0..3; k and k + 2 oppose).
func pair_axis(k: int) -> Vector3:
	return _couples[k]["axis"]


## What the open nozzles do to the body: rad/s^2 from where they are and which
## way they push.
func angular_accel() -> Vector3:
	var sum := Vector3.ZERO
	for i in nozzles.size():
		if levels[i] > 0.0:
			sum += torque(i) * levels[i]
	# The couple's two nozzles together make one unit of torque.
	var arm := _arm()
	return Vector3(sum.x * accel / arm.x, sum.y * roll_accel / arm.y, sum.z * accel / arm.x)


## Torque of nozzle `i` fully open, about the centre of mass (unit thrust).
func torque(i: int) -> Vector3:
	var n := nozzles[i]
	return (Vector3(n["pos"]) - _com).cross(-Vector3(n["exhaust"]))


func firing() -> bool:
	return _firing


## A push that is not the jets' (separation springs, an engine shutting down).
func kick(change: Vector3) -> void:
	rate += change


## Turn `angle` rad about body `axis` in `seconds`: one pulse of `pulse`
## seconds to start, a coast, and the opposite pulse to stop. The pulses are
## made longer if the jets cannot do it in `pulse`.
func slew(axis: Vector3, angle: float, seconds: float, pulse := 0.4) -> void:
	axis = axis.normalized()
	var full := roll_accel if absf(axis.y) > 0.5 else accel
	var spare := seconds * seconds - 4.0 * absf(angle) / full
	if spare < 0.0:
		push_error("Rcs: %.1f rad in %.1f s is more than the jets can do" % [angle, seconds])
	pulse = clampf(pulse, (seconds - sqrt(maxf(spare, 0.0))) * 0.5, seconds * 0.5)
	var coast_rate := angle / (seconds - pulse)
	_slew = {"axis": axis, "rate": coast_rate, "pulse": pulse, "seconds": seconds, "t": 0.0}
	target = (attitude * Basis(axis, angle)).orthonormalized()
	mode = "slew"


## No attitude-hold pulse for this long (clearing the other stage).
func wait(seconds: float) -> void:
	_gap = seconds


func reset(next := "hold") -> void:
	mode = next
	attitude = Basis.IDENTITY
	target = Basis.IDENTITY
	rate = Vector3.ZERO
	_pulse_left = 0.0
	_gap = 0.0
	_slew = {}
	_firing = false
	levels.fill(0.0)
	_strength.fill(0.0)
	_show()
	apply()


func step(dt: float) -> void:
	while dt > 0.00001:
		var h := minf(dt, MAX_STEP)
		_step(h)
		dt -= h
	_show()


## Puts the body where the attitude says, turned about its centre of mass and
## moved by `drift`.
func apply(drift := Vector3.ZERO) -> void:
	_body.basis = attitude
	_body.position = _com - attitude * _com + drift


func _step(dt: float) -> void:
	var command := Vector3.ZERO
	match mode:
		"slew":
			command = _slew_command(dt)
		"hold":
			command = _hold_command(dt)
		"gimbal":
			rate += (_error() * 6.0 - rate * 4.5) * dt
	_open_valves(command)
	var before := rate
	var gyro := rate.cross(Vector3(rate.x, rate.y * roll_inertia, rate.z))
	rate += (angular_accel() - Vector3(gyro.x, gyro.y / roll_inertia, gyro.z)) * dt
	var mean := (before + rate) * 0.5
	if mean.length() > 0.000001:
		attitude = (attitude * Basis(mean.normalized(), mean.length() * dt)).orthonormalized()
	for i in _strength.size():
		_strength[i] = maxf(levels[i], _strength[i] * exp(-dt / TAIL_S))


## The share of this step each pulse of the manoeuvre is open, so the impulse is
## exactly what was planned.
func _slew_command(dt: float) -> Vector3:
	var t: float = _slew["t"]
	var pulse: float = _slew["pulse"]
	var seconds: float = _slew["seconds"]
	var start := maxf(minf(t + dt, pulse) - t, 0.0)
	var stop := maxf(minf(t + dt, seconds) - maxf(t, seconds - pulse), 0.0)
	var command: Vector3 = _slew["axis"] * (float(_slew["rate"]) / pulse * (start - stop) / dt)
	_slew["t"] = t + dt
	if t + dt >= seconds:
		mode = "hold"
		_gap = GAP_S
	return command


func _hold_command(dt: float) -> Vector3:
	if _pulse_left > 0.0:
		var share := minf(_pulse_left / dt, 1.0)
		_pulse_left -= dt
		if _pulse_left <= 0.0:
			_gap = GAP_S
		return _pulse * share
	if _gap > 0.0:
		_gap -= dt
		return Vector3.ZERO
	var error := _error()
	var want := rate
	if rate.length() > DRIFT_RATE * 2.5:
		want = Vector3.ZERO          # stop it first
	elif error.length() > DEADBAND * 3.0:
		# Then turn back: pulse, coast, opposite pulse.
		var seconds := maxf(TURN_S, 2.5 * sqrt(error.length() / accel))
		slew(error, error.length(), seconds, MIN_PULSE_S * 2.0)
		return _slew_command(dt)
	elif error.length() > DEADBAND and rate.dot(error) <= 0.0:
		want = error.normalized() * DRIFT_RATE
	var change := want - rate
	if change.length() < DRIFT_RATE * 0.75:
		return Vector3.ZERO
	var open_s := maxf(Vector2(change.x, change.z).length() / accel, absf(change.y) / roll_accel)
	_pulse_left = clampf(open_s, MIN_PULSE_S, MAX_PULSE_S)
	_pulse = change / _pulse_left
	return _hold_command(dt)


## Rotation still to make to reach `target`, as a vector in body axes.
func _error() -> Vector3:
	var q := (attitude.inverse() * target).get_rotation_quaternion()
	if q.w < 0.0:
		q = -q
	var v := Vector3(q.x, q.y, q.z)
	return Vector3.ZERO if v.length() < 0.000001 else v.normalized() * 2.0 * atan2(v.length(), q.w)


## Splits the commanded rad/s^2 over the pairs that can make it.
func _open_valves(command: Vector3) -> void:
	levels.fill(0.0)
	for c in _couples:
		var axis: Vector3 = c["axis"]
		var full := roll_accel if absf(axis.y) > 0.5 else accel
		var level := clampf(command.dot(axis) / full, 0.0, 1.0)
		if level > 0.001:
			for i: int in c["nozzles"]:
				levels[i] = level
	var now := Array(levels).any(func(l: float) -> bool: return l > 0.0)
	if now and not _firing:
		pulses += 1
	_firing = now


## Torque size of a pitch/yaw pair (x) and of a roll pair (y), unit thrust.
func _arm() -> Vector2:
	var t: Array = _couples[0]["nozzles"]
	var r: Array = _couples[4]["nozzles"]
	return Vector2((torque(t[0]) + torque(t[1])).length(), (torque(r[0]) + torque(r[1])).length())


func _couple(i: int, j: int) -> void:
	_couples.append({"nozzles": [i, j], "axis": (torque(i) + torque(j)).normalized()})


func _nozzle(at: Vector3, exhaust: Vector3, size: Vector2) -> int:
	nozzles.append({"pos": at, "exhaust": exhaust})
	var mi := jet(size)
	mi.position = at
	mi.quaternion = Quaternion(Vector3.DOWN, exhaust)
	mi.visible = false
	_body.add_child(mi)
	jets.append(mi)
	return nozzles.size() - 1


func _show() -> void:
	for i in jets.size():
		var s := _strength[i]
		jets[i].visible = s > 0.04
		if not jets[i].visible:
			continue
		var long := 0.65 + 0.35 * s
		jets[i].scale = Vector3(1.0, long, 1.0)
		(jets[i].material_override as ShaderMaterial).set_shader_parameter("power", 0.35 + 0.65 * s)


## A cold-gas plume hanging below y = 0: size = (length, radius at the far end).
static func jet(size: Vector2) -> MeshInstance3D:
	var profile := PackedVector2Array()
	for i in 9:
		var s := i / 8.0
		profile.append(Vector2(lerpf(size.y * 0.12, size.y, pow(s, 0.8)), -size.x * s))
	var mi := MeshInstance3D.new()
	mi.mesh = EarthFx.lathe(profile, 16)
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("noise", EarthFx.noise_texture(5, 0.05))
	mat.set_shader_parameter("power", 1.0)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
