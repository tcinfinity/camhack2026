extends "res://tests/TestCase.gd"
## Rcs: the rotation shown is the one the firing nozzles make.

const DT := 1.0 / 60.0
const COM := Vector3(0.0, 29.0, 0.0)

var body: Node3D
var rcs: Rcs


func before() -> void:
	body = Node3D.new()
	tree.root.add_child(body)
	rcs = Rcs.new(body, COM, {"y": 24.1, "radius": 2.14, "angle": 1.085})


func after() -> void:
	body.free()


func test_every_pair_pushes_from_opposite_sides_and_only_turns() -> void:
	for c: Dictionary in rcs._couples:
		var i: int = c["nozzles"][0]
		var j: int = c["nozzles"][1]
		var a: Vector3 = rcs.nozzles[i]["pos"]
		var b: Vector3 = rcs.nozzles[j]["pos"]
		check(Vector2(a.x, a.z).dot(Vector2(b.x, b.z)) < 0.0, "opposite sides")
		var push: Vector3 = rcs.nozzles[i]["exhaust"] + rcs.nozzles[j]["exhaust"]
		check(push.length() < 0.001, "the pushes cancel (%s)" % push)
		check((rcs.torque(i) + rcs.torque(j)).length() > 1.0, "the torques do not")


func test_a_slew_is_pulse_coast_opposite_pulse_and_the_pulses_make_it() -> void:
	var axis := rcs.pair_axis(0)
	rcs.slew(axis, 1.0, 5.0, 0.6)
	var replay := _replay(5.2)
	check(replay["worst"] < 0.02, "pulses reproduce the rotation (off by %.4f rad)" % replay["worst"])
	var want := Basis(axis, 1.0)
	check(_angle(rcs.attitude, want) < 0.02, "arrives (%.4f rad short)" % _angle(rcs.attitude, want))
	check(rcs.rate.length() < 0.02, "and stops")
	var spans: Array = replay["spans"]
	check_eq(spans.size(), 2, "two pulses")
	if spans.size() == 2:
		check(spans[0]["impulse"].dot(axis) > 0.0 and spans[1]["impulse"].dot(axis) < 0.0, "start, then stop")
		check(spans[1]["from"] - spans[0]["to"] > 2.5, "a long coast between")
	body.force_update_transform()
	rcs.apply()
	check((body.transform * COM).is_equal_approx(COM), "turns about the centre of mass")


func test_holding_attitude_after_a_kick_uses_small_pulses() -> void:
	rcs.kick(Vector3(0.05, 0.15, -0.07))
	var replay := _replay(9.0)
	check(replay["worst"] < 0.05, "the jets alone account for it (%.4f rad)" % replay["worst"])
	check(_angle(rcs.attitude, Basis.IDENTITY) < 0.06, "back on target")
	check(rcs.rate.length() < 0.04, "nearly still")
	check(replay["spans"].size() >= 3, "in pulses: stop, turn, stop")
	for span: Dictionary in replay["spans"]:
		check(span["to"] - span["from"] <= Rcs.MAX_PULSE_S + DT * 1.5, "none long")


func test_only_lit_nozzles_show_a_jet() -> void:
	rcs.slew(rcs.pair_axis(1), 0.5, 3.0, 0.5)
	rcs.step(0.2)
	var lit := range(rcs.jets.size()).filter(func(i: int) -> bool: return rcs.jets[i].visible)
	check_eq(lit, rcs._couples[1]["nozzles"], "the one pair")
	rcs.step(1.0)
	check(not rcs.jets.any(func(j: Node3D) -> bool: return j.visible), "dark while coasting")


## Runs `rcs`, and beside it a second body moved only by the torques of the
## nozzles that were open. Returns the worst gap and the pulses seen.
func _replay(seconds: float) -> Dictionary:
	var q := rcs.attitude
	var w := rcs.rate
	var worst := 0.0
	var spans: Array = []
	var was := false
	var arm := (rcs.torque(rcs._couples[0]["nozzles"][0]) + rcs.torque(rcs._couples[0]["nozzles"][1])).length()
	var roll_arm := (rcs.torque(rcs._couples[4]["nozzles"][0]) + rcs.torque(rcs._couples[4]["nozzles"][1])).length()
	for frame in roundi(seconds / DT):
		rcs.step(DT)
		var torque := Vector3.ZERO
		for i in rcs.nozzles.size():
			var n: Dictionary = rcs.nozzles[i]
			torque += (Vector3(n["pos"]) - COM).cross(-Vector3(n["exhaust"])) * rcs.levels[i]
		var a := Vector3(torque.x * rcs.accel / arm, torque.y * rcs.roll_accel / roll_arm,
			torque.z * rcs.accel / arm)
		var gyro := w.cross(Vector3(w.x, w.y * rcs.roll_inertia, w.z))
		var next := w + (a - Vector3(gyro.x, gyro.y / rcs.roll_inertia, gyro.z)) * DT
		var mean := (w + next) * 0.5
		w = next
		if mean.length() > 0.000001:
			q = (q * Basis(mean.normalized(), mean.length() * DT)).orthonormalized()
		worst = maxf(worst, _angle(q, rcs.attitude))
		var now := rcs.firing()
		if now and not was:
			spans.append({"from": frame * DT, "to": 0.0, "impulse": Vector3.ZERO})
		if now:
			spans[-1]["to"] = (frame + 1) * DT
			spans[-1]["impulse"] += a * DT
		was = now
	return {"worst": worst, "spans": spans}


func _angle(a: Basis, b: Basis) -> float:
	return a.get_rotation_quaternion().angle_to(b.get_rotation_quaternion())
