extends "res://tests/TestCase.gd"
## CB-005: the falling asteroid's warning and impact.

const DT := 1.0 / 60.0

var _glitches: bool


func before() -> void:
	Link.auto_step = false
	Link.reset(0.0)


func after() -> void:
	Link.reset(0.0)
	Link.auto_step = true


func test_the_warning_flashes_faster_and_higher_as_impact_nears() -> void:
	check(RunImpactWarning.rate_at(0.9) > 2.0 * RunImpactWarning.rate_at(0.1), "faster")
	check(RunImpactWarning.pitch_at(0.9) > RunImpactWarning.pitch_at(0.1), "rising tone")
	var w := RunImpactWarning.new()
	tree.root.add_child(w)
	var early := 0
	var late := 0
	for i in 361:
		var flashed: bool = w.update(i / 360.0, i * DT)
		if flashed and i < 180:
			early += 1
		elif flashed:
			late += 1
	check(late > early and early >= 2, "%d flashes, then %d" % [early, late])
	w.free()


func test_the_shock_falls_off_with_distance() -> void:
	check_near(RunShock.strength(0.0), 1.0, 0.001, "on top of it")
	check(RunShock.strength(25.0) > RunShock.strength(45.0), "weaker further off")
	check_near(RunShock.strength(Tuning.RUN_IMPACT_FAR_M), 0.0, 0.001, "nothing far away")


func test_a_near_impact_shakes_and_blinds_briefly() -> void:
	var camera := Camera3D.new()
	tree.root.add_child(camera)
	var shock := RunShock.new()
	shock.hit(15.0)
	var shaken := 0.0
	var dust := 0.0
	for i in 30:
		shock.step(DT, camera, true)
		shaken = maxf(shaken, absf(camera.h_offset))
		dust = maxf(dust, shock.dust)
	check(shaken > 0.03, "shake %.3f" % shaken)
	check(dust > 0.5, "dust %.2f" % dust)
	for i in roundi(Tuning.RUN_IMPACT_DUST_S / DT):
		shock.step(DT, camera, true)
	check_near(shock.dust, 0.0, 0.001, "it clears")
	check_near(camera.h_offset, 0.0, 0.001, "and settles")
	camera.free()


func test_no_shake_or_dust_when_unfair() -> void:
	var camera := Camera3D.new()
	tree.root.add_child(camera)
	var shock := RunShock.new()
	shock.hit(5.0)
	for i in 10:
		shock.step(DT, camera, false)
		check_near(camera.h_offset, 0.0, 0.001, "still")
		check_near(shock.dust, 0.0, 0.001, "clear")
	camera.free()


func test_a_falling_rock_warns_on_the_ground_then_leaves_a_crater() -> void:
	var level := RunLevel.endless("deep_canyon")
	level.append_chunk({"length": 200.0, "slope": 0.0})
	var sky := RunSky.new()
	tree.root.add_child(sky)
	sky.build(level, INF)
	var hits: Array[Vector3] = []
	sky.impacted.connect(func(at: Vector3) -> void: hits.append(at))
	var rover := RunRover.new()
	rover.level = level
	sky.spawn_rock(rover)
	var item: Dictionary = sky.items[-1]
	check(item["warn"] is RunImpactWarning, "warning on the ground")
	check_near(item["warn"].position.z, -item["at"], 0.01, "at the impact point")
	Link.advance(Tuning.RUN_FALL_S + 0.1)
	sky.tick(rover)
	check_eq(hits.size(), 1, "one impact")
	check_near(hits[0].z, -item["at"], 0.01, "reported where it landed")
	check(item["warn"] == null, "warning gone")
	check(item["crater"] is RunImpact, "crater")
	sky.prune(item["at"] + 1.0)
	check(sky.items.is_empty(), "freed with the road")
	sky.free()
