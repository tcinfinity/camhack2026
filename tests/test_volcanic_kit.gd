extends "res://tests/TestCase.gd"
## CB-005 volcanic kit: presets, scenery that stays off the road, and the
## ash-sky dressing of a MarsEnvironment.


func after() -> void:
	GameState.camera_tier = 1


func _flat(_x: float, _d: float) -> float:
	return 0.0


func _scenery(preset := "cinder") -> VolcanicScenery:
	return VolcanicScenery.new(preset, _flat)


func test_both_presets_have_the_same_keys_and_hell_is_fiercer() -> void:
	var cinder := VolcanicLook.preset("cinder")
	var hell := VolcanicLook.preset("hell")
	check(not cinder.is_empty(), "cinder")
	var keys := cinder.keys()
	keys.sort()
	var hell_keys := hell.keys()
	hell_keys.sort()
	check_eq(hell_keys, keys, "same keys")
	check(float(hell["cone_every_m"]) < float(cinder["cone_every_m"]), "more cones")
	check(int(hell["ember_amount"]) > int(cinder["ember_amount"]), "more embers")


func test_cones_leave_the_road_clear() -> void:
	for preset: String in ["cinder", "hell"]:
		var cones := VolcanicScenery.cones(preset, 0.0, 2000.0)
		check(cones.size() >= 5, preset + " has cones")
		for c: Dictionary in cones:
			var inner := absf(float(c["x"])) - float(c["radius"])
			check(inner >= VolcanicScenery.ROAD_CLEAR_M, "%s cone at d %.0f reaches %.1f m"
				% [preset, c["d"], inner])


func test_rivers_leave_the_road_clear() -> void:
	for preset: String in ["cinder", "hell"]:
		var half := float(VolcanicLook.preset(preset)["river_width_m"]) * 0.5
		for i in 800:
			for side: int in [-1, 1]:
				var x := VolcanicScenery.river_x(preset, side, i * 2.5)
				check(signf(x) == side and absf(x) - half >= VolcanicScenery.ROAD_CLEAR_M,
					"%s river at %.1f: %.1f" % [preset, i * 2.5, x])


func test_cones_do_not_depend_on_how_the_road_is_split() -> void:
	var whole := VolcanicScenery.cones("cinder", 0.0, 900.0)
	var split := VolcanicScenery.cones("cinder", 0.0, 333.0)
	split.append_array(VolcanicScenery.cones("cinder", 333.0, 900.0))
	check_eq(split, whole, "same cones")


func test_ranges_build_and_prune() -> void:
	var s := _scenery()
	s.add_range(0.0, 240.0)
	s.add_range(240.0, 480.0)
	check_eq(s.get_child_count(), 2 + s.fixed_children(), "one node per range")
	s.prune(300.0)
	var left := s.get_children().filter(func(n: Node) -> bool: return not n.is_queued_for_deletion())
	check_eq(left.size(), 1 + s.fixed_children(), "the first range is gone")
	s.free()


func test_crater_ahead_is_up_and_beside_the_road() -> void:
	var s := _scenery("hell")
	s.add_range(0.0, 600.0)
	var at := s.crater_ahead(100.0)
	check(-at.z > 100.0, "ahead")
	check(at.y > 8.0, "high up")
	check(absf(at.x) >= VolcanicScenery.ROAD_CLEAR_M, "beside the road")
	var none := s.crater_ahead(5000.0)
	check(-none.z > 5000.0 and none.y > 8.0, "a point is given past the last cone")
	s.free()


func test_dress_reddens_the_sky_on_every_tier() -> void:
	for tier: int in [1, 4]:
		GameState.camera_tier = tier
		var env := MarsEnvironment.new()
		tree.root.add_child(env)
		VolcanicLook.dress(env, "cinder")
		var p := VolcanicLook.preset("cinder")
		var fog := VolcanicLook.colour(p["fog"]["colour"])
		check_eq(env.environment.fog_light_color, fog, "fog at tier %d" % tier)
		var other := 1 if tier == 4 else 4
		GameState.camera_tier = other
		check_eq(env.environment.fog_light_color, fog, "fog after changing to tier %d" % other)
		if other == 4:
			var sky := env.environment.sky.sky_material as ShaderMaterial
			check_eq(sky.shader, VolcanicLook.SKY, "ash sky on the lit tiers")
		env.free()
