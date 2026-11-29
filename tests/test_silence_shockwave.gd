extends "res://tests/TestCase.gd"
## The Silence's shockwave is the ground itself: a crest and troughs rolling at
## the rover, there exactly when the rules strike.

const Wave := preload("res://bosses/silence/SilenceShockwave.gd")
const View := preload("res://bosses/silence/SilenceView.gd")
const D := 300.0


func test_the_crest_is_under_the_rover_in_every_lane_as_it_strikes() -> void:
	var crest := D + Wave.crest_ahead(0.0)
	for lane in Tuning.RUN_LANES:
		var x := RunRover.lane_x(lane)
		var top := 0.0
		for i in range(-10, 11):
			top = maxf(top, Wave.height(x, D + i * 0.1, crest, 1.0))
		check(top > 0.7, "lane %d has a crest to jump: %.2f" % [lane, top])
	check(Wave.crest_ahead(1.0) > 20.0, "a second out it is well up the road")


func test_a_trough_runs_before_and_behind_the_crest() -> void:
	var before_it := 0.0
	var behind_it := 0.0
	for i in 60:
		before_it = minf(before_it, Wave.profile(-i * 0.1))
		behind_it = minf(behind_it, Wave.profile(i * 0.1))
	check(before_it < -0.15, "dip on the rover's side: %.2f" % before_it)
	check(behind_it < -0.25, "dip behind: %.2f" % behind_it)
	check(Wave.profile(0.0) > 0.85, "the crest stands up")


func test_only_the_ground_near_the_wave_moves() -> void:
	check_near(Wave.height(0.0, D + 40.0, D, 1.0), 0.0, 0.01, "far up the road")
	check_near(Wave.height(0.0, D - 20.0, D, 1.0), 0.0, 0.01, "well past it")
	check_near(Wave.height(13.0, D, D, 1.0), 0.0, 0.001, "the lava rivers' banks")
	check_near(Wave.height(0.0, D, D, 0.0), 0.0, 0.001, "no wave")


func test_it_rises_out_of_the_jammer_and_dies_behind_the_rover() -> void:
	check_eq(Wave.amplitude((View.BOSS_AHEAD_M + 1.0) / View.WAVE_MPS), 0.0, "not out yet")
	check_eq(Wave.amplitude(1.4), 1.0, "full size well before the jump")
	check_eq(Wave.amplitude(0.0), 1.0, "as it strikes")
	check(Wave.amplitude(-0.3) > 0.9, "still rolling past")
	check_eq(Wave.amplitude(-1.2), 0.0, "gone")


func test_the_camera_shakes_hardest_as_it_passes() -> void:
	check_eq(Wave.rumble(2.5), 0.0, "far off")
	check(Wave.rumble(0.8) < Wave.rumble(0.2), "builds as it comes")
	check(Wave.rumble(0.2) < Wave.rumble(-0.1), "peaks going past the camera")
	check(Wave.rumble(-0.1) > 0.6, "is felt")
	check_eq(Wave.rumble(-1.2), 0.0, "and stops")


func test_refining_the_road_keeps_its_shape() -> void:
	var level := RunLevel.endless("silence")
	level.append_chunk({"slope": 0.0, "length": 1000.0})
	RunTerrain.warm_up()
	var arrays := RunRoad.arrays(0.0, 6.0, level)
	var coarse: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var out := Wave.refine(arrays, RunRoad.columns().size(), 4)
	var verts: PackedVector3Array = out[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = out[Mesh.ARRAY_INDEX]
	var cols := RunRoad.columns().size()
	var rows := coarse.size() / cols
	check_eq(verts.size(), ((rows - 1) * 4 + 1) * cols, "four slices for one")
	check_eq(verts[0], coarse[0], "starts where it did")
	check_eq(verts[verts.size() - 1], coarse[coarse.size() - 1], "ends where it did")
	check(verts[cols * 2 + 7].is_equal_approx(coarse[7].lerp(coarse[cols + 7], 0.5)), "on the surface")
	check_eq(indices.size(), (verts.size() / cols - 1) * (cols - 1) * 6, "all stitched")
	for key: int in [Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV]:
		check_eq(out[key].size(), verts.size(), "array %d" % key)


func test_a_wave_strike_moves_the_ground_and_draws_no_flames() -> void:
	var material := VolcanicLook.ground_material("hell")
	var wave := Wave.new()
	wave.ground = material
	tree.root.add_child(wave)
	wave.start(10.0)
	wave.update(D, 12.0, 9.0)   # a second before it strikes
	var at: Vector2 = material.get_shader_parameter("wave_d")
	var amp: Vector2 = material.get_shader_parameter("wave_amp")
	check_near(at.x, D + View.WAVE_MPS, 0.01, "a second up the road")
	check_eq(amp.x, 1.0, "full")
	check(wave.find_children("*", "Sprite3D", true, false).is_empty(), "no sprites")
	wave.update(D, 12.0, 10.0)
	check(wave.height_at(0.0, D) > 0.6, "lifts what stands on it")
	wave.update(D, 12.0, 12.0)
	check_eq(material.get_shader_parameter("wave_amp"), Vector2.ZERO, "the ground settles")
	wave.start(20.0)
	wave.cancel(13.0)
	wave.update(D, 12.0, 19.5)
	check_eq(material.get_shader_parameter("wave_amp"), Vector2.ZERO, "a cancelled wave never comes")
	wave.free()
