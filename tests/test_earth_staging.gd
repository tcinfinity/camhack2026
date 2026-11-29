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


func test_cold_gas_jets_fire_in_short_bursts_after_separation() -> void:
	_run(0.5, {"first": 1.0})
	_run(0.5, {})
	check(not _any(world.staging.upper_jets), "quiet before separation")
	var on := 0
	var bursts := 0
	var spent := 0
	var was := false
	var frames := 150
	for i in frames:
		_run(DT, {"sep": i * DT})
		var firing := _any(world.staging.upper_jets)
		on += int(firing)
		bursts += int(firing and not was)
		spent += int(_any(world.staging.first_jets))
		was = firing
	check(bursts >= 3, "%d bursts" % bursts)
	check(on > 0 and on < frames * 0.45, "short ones (%d of %d frames)" % [on, frames])
	check(spent > 0, "the spent stage steadies itself too")


func test_jets_stay_shut_while_the_second_stage_burns() -> void:
	for i in 120:
		_run(DT, {"sep": 3.0 + i * DT, "upper": 1.0})
		check(not _any(world.staging.upper_jets), "burning: no cold gas")


func _run(seconds: float, change: Dictionary) -> void:
	var look := {"pitch": 1.0, "height": 80.0, "first": 0.0, "upper": 0.0, "sep": -1.0, "sky": 1.0}
	look.merge(change, true)
	for i in maxi(roundi(seconds / DT), 1):
		world.update("staging", 0.0, look, DT)


func _power(plume: MeshInstance3D) -> float:
	return (plume.material_override as ShaderMaterial).get_shader_parameter("power") * plume.scale.y


func _any(jets: Array) -> bool:
	return jets.any(func(j: Node3D) -> bool: return j.visible)
