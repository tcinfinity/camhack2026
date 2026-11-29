extends "res://tests/TestCase.gd"
## Engine cutoff and stage separation, as the high cameras see them.

const DT := 1.0 / 60.0

var world: EarthOrbitWorld


func before() -> void:
	world = EarthOrbitWorld.new()
	tree.root.add_child(world)


func after() -> void:
	world.free()


func test_the_plume_dies_down_after_cutoff() -> void:
	_run(0.5, {"first": 1.0})
	var full: float = _power(world._plume_first[0])
	_run(0.25, {})
	var dying: float = _power(world._plume_first[0])
	check(world._plume_first[0].visible and dying < full * 0.8, "still there, weaker (%.2f)" % dying)
	_run(1.5, {})
	check(not world._plume_first[0].visible, "gone in the end")


func test_cold_gas_jets_steady_the_upper_stage_in_short_pulses() -> void:
	_run(0.5, {"first": 1.0})
	_run(0.5, {})
	var rcs := world.staging.upper_rcs
	check(not _lit(rcs), "quiet before separation")
	var on := 0
	var frames := 240
	_run(DT, {"sep": 0.0})
	var kicked := rcs.rate.length()
	for i in frames:
		_run(DT, {"sep": (i + 1) * DT})
		on += int(rcs.firing())
	check(rcs.pulses >= 3, "%d pulses" % rcs.pulses)
	check(on > 0 and on < frames * 0.6, "short ones (%d of %d frames)" % [on, frames])
	check(rcs.rate.length() < kicked * 0.35, "the kick is stopped (%.3f of %.3f rad/s)" % [rcs.rate.length(), kicked])


func test_the_spent_stage_tumbles_freely() -> void:
	_run(DT, {"sep": 0.0})
	var spent := world.staging.spent_rcs
	var before := spent.attitude
	_run(3.0, {"sep": 3.0})
	check_eq(spent.pulses, 0, "no jets")
	check(not _lit(spent), "nothing lit")
	check(before.get_rotation_quaternion().angle_to(spent.attitude.get_rotation_quaternion()) > 0.3, "turned")
	check(world.rocket.first_stage.basis.is_equal_approx(spent.attitude), "and drawn that way")


func test_jets_stay_shut_while_the_second_stage_burns() -> void:
	for i in 120:
		_run(DT, {"sep": 3.0 + i * DT, "upper": 1.0})
		check(not world.staging.upper_rcs.firing(), "burning: no cold gas")


func _run(seconds: float, change: Dictionary) -> void:
	var look := {"pitch": 1.0, "height": 80.0, "first": 0.0, "upper": 0.0, "sep": -1.0, "sky": 1.0}
	look.merge(change, true)
	for i in maxi(roundi(seconds / DT), 1):
		world.update("staging", 0.0, look, DT)


func _power(plume: MeshInstance3D) -> float:
	return (plume.material_override as ShaderMaterial).get_shader_parameter("power") * plume.scale.y


func _lit(rcs: Rcs) -> bool:
	return rcs.jets.any(func(j: Node3D) -> bool: return j.visible)
