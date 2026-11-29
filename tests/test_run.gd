extends "res://tests/TestCase.gd"
## Run mission: rover simulation, level loader, and the scene end to end.
## The scene tests step Link and the mission by hand, so they are deterministic.

const DT := 1.0 / 60.0
const RUN_SCENE := "res://missions/run/Run.tscn"

var run: Node = null
var result := {}
var done := false
var bot := false               # play the level like a good player (see _bot_step)
var _bot_lane := 1
var _bot_handled := {}


func before() -> void:
	Link.auto_step = false
	GameState.demo_mode = false
	GameState.ore = 0


func after() -> void:
	Tuning.FEED_DELAY = 0.0
	GameState.camera_tier = 1
	if run != null:
		run.free()
		run = null
	Link.reset(0.0)
	Link.auto_step = true
	HUD.set_mode("")
	GameState.demo_mode = false


func test_rover_lanes_and_speed_steps_clamp() -> void:
	var rover := RunRover.new()
	for i in 5:
		rover.apply({"type": "lane_left"})
		rover.apply({"type": "slow_down"})
	check_eq(rover.lane, 0, "leftmost lane")
	check_eq(rover.speed_step, 0, "slowest step")
	for i in 5:
		rover.apply({"type": "lane_right"})
		rover.apply({"type": "speed_up"})
	check_eq(rover.lane, Tuning.RUN_LANES - 1, "rightmost lane")
	check_eq(rover.speed_step, Tuning.RUN_SPEEDS.size() - 1, "fastest step")
	for i in 300:
		rover.step(DT)
	check_near(rover.x, RunRover.lane_x(Tuning.RUN_LANES - 1), 0.001, "x settles on the lane")
	check_near(rover.speed, Tuning.RUN_SPEEDS[-1], 0.001, "speed settles on the step")


func test_rover_jump_goes_up_and_lands() -> void:
	var rover := RunRover.new()
	rover.apply({"type": "jump"})
	var top := 0.0
	for i in roundi(Tuning.RUN_JUMP_S / DT) + 2:
		rover.step(DT)
		top = maxf(top, rover.jump_height)
	check_near(top, Tuning.RUN_JUMP_HEIGHT, 0.05, "peak height")
	check(not rover.airborne(), "landed")
	check_eq(rover.jump_height, 0.0, "back on the road")


func test_level_loads() -> void:
	var level := RunLevel.load_file("res://levels/run_01.json")
	check(level != null, "run_01.json loads")
	if level == null:
		return
	check_near(level.length, Tuning.RUN_LENGTH_M, 0.01, "level length")
	var last: Dictionary = level.segments[-1]
	check_near(last["start"] + last["length"], level.length, 0.01, "segments are contiguous")


func test_height_profile_follows_the_slopes() -> void:
	var level := RunLevel.load_file("res://levels/run_01.json")
	var first: Dictionary = level.segments[1]   # 80 m uphill at +8 %
	check_near(level.height_at(first["start"]), 0.0, 0.001, "flat start")
	check_near(level.height_at(first["start"] + 40.0), 3.2, 0.001, "half way up")
	check_near(level.height_at(-10.0), 0.0, 0.001, "before the start line")
	check_eq(RunLevel.speed_mult(0.08), Tuning.RUN_SLOPE_UP_MULT, "uphill multiplier")
	check_eq(RunLevel.speed_mult(-0.08), Tuning.RUN_SLOPE_DOWN_MULT, "downhill multiplier")
	check_eq(RunLevel.speed_mult(0.0), 1.0, "flat multiplier")


func test_rover_slows_uphill_and_speeds_up_downhill() -> void:
	var level := RunLevel.load_file("res://levels/run_01.json")
	var rover := RunRover.new()
	rover.level = level
	rover.distance = 125.0  # uphill from 120 m
	for i in 60:
		rover.step(DT)
	var base := Tuning.RUN_SPEEDS[rover.speed_step]
	check_near(rover.speed, base * Tuning.RUN_SLOPE_UP_MULT, 0.01, "uphill speed")
	check_near(rover.get_true_state()["position"].y, level.height_at(rover.distance), 0.001,
		"rides on the road")
	rover.distance = 210.0  # downhill from 200 m
	for i in 60:
		rover.step(DT)
	check_near(rover.speed, base * Tuning.RUN_SLOPE_DOWN_MULT, 0.01, "downhill speed")


func test_slope_texts() -> void:
	var run_script: GDScript = load("res://missions/run/Run.gd")
	check_eq(run_script.slope_status(0.08)["slope_label"], "UPHILL +8%", "uphill label")
	check_eq(run_script.slope_status(-0.08)["slope_label"], "DOWNHILL −8%", "downhill label")
	check_eq(run_script.slope_notice(0.08, -0.08),
		["CREST AHEAD", "then downhill +25% speed"] as Array[String], "crest then downhill")
	check_eq(run_script.slope_notice(0.0, 0.08)[0], "UPHILL AHEAD · +8%", "uphill ahead")


func test_input_reaches_the_rover_only_after_the_delay() -> void:
	_start()
	var press := InputEventAction.new()
	press.action = "move_left"
	press.pressed = true
	run._unhandled_input(press)
	check_eq(Link.in_flight_commands().size(), 1, "input goes through Link")
	_tick(Tuning.RUN_DELAY_START - 0.1)
	check_eq(run._rover.lane, 1, "no effect before the delay")
	_tick(0.2)
	check_eq(run._rover.lane, 0, "lane changed after the delay")


func test_visible_rover_is_drawn_from_delayed_telemetry() -> void:
	_start()
	var start: Vector3 = run._rover_view.position
	check(start.x == 0.0 and start.z == 0.0 and absf(start.y) <= Tuning.RUN_BUMP_M + 0.05,
		"start pose before any telemetry (on the road's bumps): %s" % start)
	_tick(10.0)
	var shown: float = Link.displayed_state()["distance"]
	var lag: float = run._rover.distance - shown
	var expected := Tuning.RUN_SPEEDS[Tuning.RUN_START_STEP] * Tuning.FEED_DELAY
	check_near(lag, expected, 2.5, "displayed rover is about v * downlink delay behind")
	check_near(run._rover_view.position.z, -shown, 0.001, "view follows displayed_state")


func test_fresh_marker_lands_at_landing_distance_with_a_live_feed() -> void:
	_fresh_marker(0.0)


func test_fresh_marker_lands_at_landing_distance_with_a_delayed_feed() -> void:
	_fresh_marker(1.0)


## `feed` is the feed delay as a fraction of d.
func _fresh_marker(feed: float) -> void:
	_start()
	Tuning.FEED_DELAY = feed * Link.delay
	_tick(4.0)  # flat road, constant speed
	_press("move_left")
	_tick(DT)
	var shown := Link.displayed_state()
	var v: float = shown["speed"]
	var got := _marker_distances()
	check_eq(got.size(), 1, "one marker per command")
	if got.size() == 1:
		# The picture is FEED_DELAY old; the command takes delay to land.
		check_near(got[0] - float(shown["distance"]), v * (Link.delay + Tuning.FEED_DELAY), 2.0,
			"marker ahead of the displayed rover")
	Tuning.FEED_DELAY = 0.0


func test_queued_slow_down_pulls_later_markers_closer() -> void:
	_start()
	_tick(4.0)
	var v: float = Link.displayed_state()["speed"]
	_press("move_down")
	_tick(1.0)
	_press("move_left")
	_tick(DT)
	var got := _marker_distances()
	check_eq(got.size(), 2, "two markers")
	if got.size() == 2:
		var ahead: float = got[1] - float(Link.displayed_state()["distance"])
		# The feed itself is still d old (follow-up: it will follow FEED_DELAY).
		var unslowed := v * (Link.delay + Tuning.FEED_DELAY)
		check(ahead < unslowed - 2.0, "lane marker %.1f m ahead, unslowed %.1f m" % [ahead, unslowed])


func test_markers_go_once_the_effect_is_on_screen() -> void:
	_start()
	_tick(4.0)
	_press("move_right")
	_tick(2.0 * Link.delay + 0.5)
	check_eq(_marker_distances().size(), 0, "marker removed")
	check_eq(run._rover.lane, 2, "command was applied")


func test_slope_changes_are_announced_before_the_displayed_rover_reaches_them() -> void:
	_start()
	var first: Dictionary = run._slope_changes[0]
	while run._next_slope_change == 0 and not done:
		_tick(DT)
	var d: float = Link.displayed_state()["distance"]
	var eta: float = (first["at"] - d) / float(Link.displayed_state()["speed"])
	check_near(eta, Tuning.RUN_SLOPE_WARN_S, 0.1, "announced about 2 s ahead")


func test_completes_in_about_75_s() -> void:
	bot = true
	_start()
	_tick(120.0)
	check(done, "mission finished")
	check(result.get("time", 0.0) > 70.0 and result.get("time", 0.0) < 82.0,
		"time %.1f s" % result.get("time", 0.0))
	check_eq(result.get("hits", -1), 0, "every hazard can be dodged under the delay")


func test_demo_completes_in_about_40_s() -> void:
	GameState.demo_mode = true
	bot = true
	_start()
	_tick(120.0)
	check(done, "mission finished")
	check(result.get("time", 0.0) > 37.0 and result.get("time", 0.0) < 46.0,
		"time %.1f s" % result.get("time", 0.0))
	check_eq(result.get("hits", -1), 0, "no hits")


func test_falling_rock_hits_when_nothing_changes() -> void:
	_start()
	_tick(1.0)
	Debug.spawn_falling_rock.emit()
	var item: Dictionary = run._sky.items[-1]
	check_eq(item["state"], RunSky.FALLING, "falling")
	check_eq(item["lanes"], [1] as Array[int], "aimed at the rover's lane")
	_tick(Tuning.RUN_FALL_S + 0.2)
	check_eq(run._rover.hull, Tuning.HULL_MAX - 1, "hit")


func test_falling_rock_is_dodged_by_slowing_down() -> void:
	_start()
	_tick(1.0)
	Debug.spawn_falling_rock.emit()
	_press("move_down")   # lands after the delay; the rover arrives late
	_tick(Tuning.RUN_FALL_S + 0.2)
	check_eq(run._rover.hull, Tuning.HULL_MAX, "the rock landed in front of the rover")


func test_eruption_raises_a_banner_and_bombs_glow_before_landing() -> void:
	var level := RunLevel.load_file("res://levels/run_01.json")
	var sky := RunSky.new()
	tree.root.add_child(sky)
	level.events = [{"type": "eruption", "lanes": [0, 1], "at": 50.0}]
	sky.build(level, 900.0)
	var seen: Array = []
	sky.eruption_started.connect(func(lanes: Array[int], _s: float) -> void: seen.append(lanes))
	var rover := RunRover.new()
	rover.level = level
	rover.distance = 50.0 - rover.speed * (Tuning.RUN_FALL_S - 0.1)
	sky.tick(rover)
	check_eq(seen, [[0, 1]], "one banner for the eruption with both lanes")
	sky.update_view()
	check(not sky.items[0]["glow"].visible, "lane not glowing yet")
	Link.advance(Tuning.RUN_FALL_S - Tuning.RUN_BOMB_GLOW_S + 0.1)
	sky.update_view()
	check(sky.items[0]["glow"].visible, "lane glows before the bomb lands")
	check_eq(load("res://missions/run/Run.gd").lanes_text([0, 1] as Array[int]), "LANES 1–2", "text")
	sky.free()


func test_dust_storm_thickens_the_fog_on_screen() -> void:
	_start()
	var storm: Dictionary = run._storms[0]
	run._update_storm(storm["at"] + 1.0, 5.0)
	check_near(run._env.fog_end, Tuning.RUN_STORM_FOG.y, 0.01, "thick fog in the storm")
	run._update_storm(storm["at"] + storm["length"] + 1.0, 5.0)
	check_near(run._env.fog_end, Tuning.MARS_FOG_END, 0.01, "clears after it")


func test_pilot_accessors() -> void:
	_start()
	check(run.true_rover() == run._rover, "true rover")
	var hazards: Array[Dictionary] = run.hazards()
	check(hazards.size() > 0, "hazards listed")
	for item in hazards:
		check_eq(item["kind"], "hazard", "only hazards")
		check(item.has("type") and item.has("lanes") and item.has("at"), "keys")


func test_road_has_no_painted_lines() -> void:
	var level := RunLevel.load_file("res://levels/run_01.json")
	var road := RunRoad.build(0.0, 30.0, level)
	var arrays: Array = road.mesh.surface_get_arrays(0)
	var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	road.free()
	var near := Tuning.RUN_LANES * Tuning.RUN_LANE_WIDTH * 0.5 + 2.0   # the track and its edge
	# No paint: every colour is a blend of dirt, ruts, dust and ground, so none
	# is lighter than the dust or darker than a rut.
	var odd := []
	for i in colours.size():
		if absf(verts[i].x) > near:
			continue
		var c := colours[i]
		var ok := c.get_luminance() <= RunTerrain.GROUND_LIGHT.get_luminance() + 0.01 \
			and c.get_luminance() >= RunTerrain.RUT.get_luminance() - 0.01
		if not ok and odd.size() < 3:
			odd.append(c.to_html(false))
	check(odd.is_empty(), "only dirt and ground colours, found %s" % [odd])


func test_bumps_are_visual_only() -> void:
	var level := RunLevel.load_file("res://levels/run_01.json")
	var worst := 0.0
	for i in 200:
		var x := -4.5 + 9.0 * (i % 20) / 19.0
		var d := 3.7 * i
		worst = maxf(worst, absf(RunTerrain.bump(x, d)))
	check(worst > 0.02, "the road is bumpy (%.3f m)" % worst)
	check(worst <= Tuning.RUN_BUMP_M + RunTerrain.RUT_DEPTH_M + 0.001, "bumps stay small")
	var rover := RunRover.new()
	rover.level = level
	rover.distance = 123.4
	check_near(rover.get_true_state()["position"].y, level.height_at(123.4), 0.0001,
		"the TRUE rover never sees bumps")
	_start()
	_tick(3.0)
	var pos: Vector3 = Link.displayed_state()["position"]
	check_near(run._rover_view.position.y, pos.y + RunTerrain.bump(pos.x, -pos.z), 0.0001,
		"the drawn rover rides on them")


func test_terrain_dunes_and_canyon_walls_stay_off_the_road() -> void:
	var level := RunLevel.load_file("res://levels/run_01.json")
	for i in 50:
		var d := 17.0 * i
		check_eq(RunTerrain.dune(Tuning.RUN_CRATE_X, d), 0.0, "flat where crates stand")
		check_eq(RunTerrain.wall(Tuning.RUN_DUNE_FROM_X, d), 0.0, "no wall near the road")
	var tallest := 0.0
	var steps := {}
	for i in 200:
		var w := RunTerrain.wall(60.0 + i * 0.25, 300.0)
		tallest = maxf(tallest, w)
		steps[snappedf(w, 0.5)] = true
	check(tallest > 20.0 and tallest <= Tuning.RUN_WALL_MAX_M + 0.01, "canyon wall %.1f m" % tallest)
	check(steps.size() >= 5, "terraced: %d levels" % steps.size())
	check_near(RunTerrain.height(level, 0.0, 300.0) - RunTerrain.bump(0.0, 300.0),
		level.height_at(300.0), 0.0001, "the road itself keeps the authored profile")


func test_road_mesh_is_cached() -> void:
	var level := RunLevel.load_file("res://levels/run_01.json")
	var a := RunRoad.build(0.0, 50.0, level)
	var b := RunRoad.build(0.0, 50.0, level)
	check(a.mesh == b.mesh, "same mesh reused")
	a.free()
	b.free()


func test_lane_guides_light_the_road_ahead_of_the_displayed_rover() -> void:
	_start()
	_tick(3.0)
	var shown: float = Link.displayed_state()["distance"]
	var arrays: Array = run._guides.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	check(verts.size() > 0, "guides drawn")
	var xs := {}
	for v in verts:
		var ahead := -v.z - shown
		check(ahead >= Tuning.RUN_GUIDE_START_M - 0.01 and ahead <= Tuning.RUN_GUIDE_RANGE_M + 0.01,
			"guide %.1f m ahead is outside the lit stretch" % ahead)
		xs[snappedf(v.x, 0.5)] = true
	check(xs.size() >= Tuning.RUN_LANES + 1, "a guide on every lane boundary")
	check(RunLaneGuides.alpha_at(Tuning.RUN_GUIDE_RANGE_M) < 0.01, "fades out at the end")
	check(RunLaneGuides.alpha_at(10.0) > RunLaneGuides.alpha_at(30.0), "fades with distance")
	check(RunLaneGuides.alpha_at(10.0) < 1.0, "never as solid as a marker")
	var was := GameState.camera_tier
	GameState.camera_tier = 4
	var mk4 := RunLaneGuides.alpha_at(10.0)
	GameState.camera_tier = 1
	check(mk4 < RunLaneGuides.alpha_at(10.0), "fainter on sharper camera tiers")
	GameState.camera_tier = was


func test_camera_goes_to_mk2_part_way_and_stays_through_a_restart() -> void:
	_start()
	check_eq(GameState.camera_tier, 1, "Run starts at Mk I")
	while float(Link.displayed_state().get("distance", 0.0)) < Tuning.RUN_CAMERA_UPGRADE_AT - 2.0:
		_tick(DT)
	check_eq(GameState.camera_tier, 1, "still Mk I before the upgrade point")
	_tick(0.5)
	check_eq(GameState.camera_tier, Tuning.RUN_CAMERA_UPGRADE_TIER, "Mk II once the displayed rover passes it")
	run._start_at(0.0, Link.base_delay)   # checkpoint restart
	_tick(1.0)
	check_eq(GameState.camera_tier, Tuning.RUN_CAMERA_UPGRADE_TIER, "kept after a restart")


func test_camera_upgrade_never_lowers_a_higher_tier() -> void:
	_start()
	GameState.camera_tier = 4   # F8 / --camera-tier
	run._maybe_upgrade_camera(Tuning.RUN_CAMERA_UPGRADE_AT + 1.0)
	check_eq(GameState.camera_tier, 4, "left at Mk IV")


# Worker C, issue #66 finding 2 (adapted: samples under the real shadow pose,
# tilt included, rather than a fixed +0.03 m).
func test_falling_rock_shadow_sits_above_the_bumpy_road() -> void:
	var level := RunLevel.load_file("res://levels/run_01.json")
	var sky := RunSky.new()
	sky._level = level
	var grown := 1.2 * 1.6   # art/shadow.gd RADIUS at its largest (scorch mark)
	for e: Dictionary in level.events:
		if str(e.get("type")) != "falling_rock":
			continue
		for lane in Tuning.RUN_LANES:
			var item := {"lanes": [lane] as Array[int], "at": float(e["at"])}
			var pose := sky.shadow_pose(item)
			var buried := 0
			var samples := 0
			for ring in 4:
				for k in 16:
					var r := grown * (ring + 1) / 4.0
					var a := TAU * k / 16.0
					var p := pose * Vector3(r * cos(a), 0.0, r * sin(a))
					samples += 1
					if RunTerrain.height(level, p.x, -p.z) >= p.y:
						buried += 1
			check(buried == 0, "shadow at %.0f m, lane %d: %d of %d samples buried"
				% [e["at"], lane + 1, buried, samples])
	sky.free()


func test_volcano_stays_off_the_road_axis() -> void:
	var o := Tuning.RUN_VOLCANO_OFFSET
	var half_width := 110.0 * Tuning.RUN_VOLCANO_SCALE.x   # art/volcano.gd base radius
	check(o.x - half_width > 0.0, "the whole base is to the right of the road")
	check(Vector2(o.x, o.z).length() + 0.0 < 600.0, "centre inside the camera's far plane")


func test_passed_road_items_hide_before_the_camera_reaches_them() -> void:
	_start()
	var item: Dictionary = run._course.items[0]
	run._course.update_view(item["at"] - 10.0)
	check(item["view"].visible, "visible ahead")
	run._course.update_view(item["at"] + 0.5)
	run._course.update_view(item["at"] + Tuning.RUN_ITEM_HIDE_BEHIND_M + 0.1)
	check(not item["view"].visible, "hidden once the displayed rover is past it")


func test_markers_are_gone_before_the_rover_reaches_them() -> void:
	_start()
	_tick(4.0)
	_press("move_left")
	var shown := 0.0
	var worst := 0.0
	for i in roundi((2.0 * Link.delay + 1.0) / DT):
		_tick(DT)
		shown = float(Link.displayed_state()["distance"])
		for view: MeshInstance3D in run._markers.get_children():
			var ahead := -view.position.z - shown
			var alpha: float = (view.material_override as StandardMaterial3D).albedo_color.a
			if ahead < Tuning.RUN_MARKER_GONE_M:
				worst = maxf(worst, alpha)
	check(worst < 0.01, "no marker shows within %.0f m of the rover (alpha %.2f)"
		% [Tuning.RUN_MARKER_GONE_M, worst])


func test_objective_follows_the_displayed_rover() -> void:
	_start()
	var obj: Node = HUD._objective
	check_eq(obj._text.text, "Reach the mine entrance", "objective text")
	check_near(obj._progress, 0.0, 0.001, "nothing done at the start")
	_tick(10.0)
	var shown: float = Link.displayed_state()["distance"]
	check_near(obj._progress, shown / run._end, 0.003, "progress = displayed distance / course")
	check_eq(obj._detail.text, run.remaining_text(run._end - shown), "remaining")
	check_eq(load("res://missions/run/Run.gd").remaining_text(1840.0), "1.8 km remaining", "km")
	check_eq(load("res://missions/run/Run.gd").remaining_text(463.0), "460 m remaining", "metres")
func test_every_checkpoint_leaves_room_to_react_at_the_highest_delay() -> void:
	# After a restart the rover runs at the start step; a command sent at once lands
	# 2 * v * delay ahead (downhill at worst). The next road hazard must lie beyond
	# that with time to spare.
	var level := RunLevel.load_file("res://levels/run_01.json")
	var v := Tuning.RUN_SPEEDS[Tuning.RUN_START_STEP] * Tuning.RUN_SLOPE_DOWN_MULT
	var landing := 2.0 * v * Tuning.RUN_DELAY_END
	for cp in level.checkpoints:
		var next := INF
		for entry: Dictionary in level.hazards:
			for item in RunCourse.expand(entry):
				if item["at"] > cp:
					next = minf(next, item["at"])
		if next == INF:
			continue
		check(next - cp >= landing + 20.0, "checkpoint %.0f m: next hazard %.0f m ahead, landing %.0f m"
			% [cp, next - cp, landing])


func test_course_items_expand_from_the_level() -> void:
	var items := RunCourse.expand({"type": "ore", "lane": 2, "at": 10, "count": 3, "spacing": 5})
	check_eq(items.size(), 3, "a row of three")
	check_eq(items[2]["at"], 20.0, "spacing")
	check_eq(items[0]["lanes"], [2] as Array[int], "lane")
	check_eq(RunCourse.label(RunCourse.expand({"type": "lava", "lanes": [0, 1, 2]})[0]),
		"LAVA CRACK · JUMP", "full-width lava label")


func test_rock_hits_the_true_rover_and_earth_sees_it_late() -> void:
	_start()
	var rock_at := 95.0  # run_01: rock in the middle lane
	while run._rover.distance < rock_at + 1.0:
		_tick(DT)
	check_eq(run._rover.hull, Tuning.HULL_MAX - 1, "true hull took the hit")
	check_eq(run._hits, 0, "Earth has not seen it yet")
	_tick(Link.delay + 0.3)
	check_eq(run._hits, 1, "Earth sees the hit after the delay")


func test_jump_clears_lava() -> void:
	var level := RunLevel.load_file("res://levels/run_01.json")
	var course := RunCourse.new()
	course.items = RunCourse.expand({"type": "lava", "lanes": [0, 1, 2], "at": 10.0})
	var rover := RunRover.new()
	rover.level = level
	rover.distance = 5.0
	rover.apply({"type": "jump"})
	for i in 30:
		var from := rover.distance
		rover.step(DT)
		course.collide(rover, from)
	check_eq(rover.hull, Tuning.HULL_MAX, "airborne over the crack")
	course.free()


func test_collected_ore_is_credited_when_earth_sees_it() -> void:
	_start()
	_press("move_left")   # run_01: three crystals in the left lane at 60, 66, 72 m
	while run._rover.distance < 73.0:   # the TRUE rover has collected all three
		_tick(DT)
	var shown: float = Link.displayed_state()["distance"]
	var seen := 0
	for at: float in [60.0, 66.0, 72.0]:
		if at < shown:
			seen += 1
	check(seen < 3, "the displayed rover is still behind the last crystal")
	check_eq(GameState.ore, seen, "only crystals Earth has seen collected are credited")
	_tick(Link.delay + 0.5)
	check_eq(GameState.ore, 3, "three crystals credited")


func test_supply_crate_opens_when_passed_close() -> void:
	_start()
	_press("move_right")   # run_01: crate on the right at 130 m
	var before := GameState.ore
	while run._rover.distance < 135.0:
		_tick(DT)
	_tick(Tuning.FEED_DELAY + 0.5)
	check_eq(GameState.ore - before, Tuning.RUN_CRATE_ORE, "crate ore credited when Earth sees it")


func test_hull_breach_restarts_at_the_checkpoint() -> void:
	_start()
	run._rover.distance = 300.0          # past the 250 m checkpoint
	run._rover.hull = 1
	run._rover.damage()
	_tick(Tuning.FEED_DELAY + 0.3)
	check(run._restart_in >= 0.0, "restart scheduled once Earth sees the breach")
	_tick(Tuning.RUN_RESTART_S + 0.1)
	check_near(run._rover.distance, 250.0, 6.0, "back at the checkpoint")
	check_eq(run._rover.hull, Tuning.HULL_MAX, "hull restored")
	check_eq(Link.in_flight_commands().size(), 0, "link reset")


func _start() -> void:
	_bot_lane = 1
	_bot_handled = {}
	done = false
	result = {}
	run = load(RUN_SCENE).instantiate()
	run.finished.connect(_on_finished)
	tree.root.add_child(run)


func _press(action: String) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	run._unhandled_input(ev)


## Marker distances along the road, nearest first.
func _marker_distances() -> Array[float]:
	var out: Array[float] = []
	for view: Node3D in run._markers.get_children():
		if not view.is_queued_for_deletion():
			out.append(-view.position.z)
	out.sort()
	return out


func _tick(seconds: float) -> void:
	for i in maxi(roundi(seconds / DT), 1):
		if done:
			return
		if bot:
			_bot_step()
		Link.advance(DT)
		run._physics_process(DT)
		run._process(DT)


## A good player: knows where the rover will be when a command sent now lands
## (it predicts from the TRUE rover; tests only) and dodges each hazard once,
## nearest first. Sky hazards count once they are falling (their lane is known).
func _bot_step() -> void:
	var rover: RunRover = run._rover
	var ghost := RunRover.from_state(rover.get_true_state(), rover.level, rover.end_distance)
	for i in roundi(Link.delay / 0.05):
		ghost.step(0.05)
	var hazards: Array[Dictionary] = []
	for item: Dictionary in run._course.items + run._sky.items:
		if item["kind"] != "hazard" or _bot_handled.has(item):
			continue
		if item.has("state") and item["state"] != RunSky.FALLING:
			continue
		hazards.append(item)
	hazards.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["at"] < b["at"])
	for item in hazards:
		if item["at"] < rover.distance:
			_bot_handled[item] = true
			continue
		if item["type"] == "lava":
			if ghost.distance + ghost.speed * Tuning.RUN_JUMP_S * 0.5 >= item["at"]:
				Link.send({"type": "jump"})
				_bot_handled[item] = true
		else:
			var margin := 12.0 if item.has("hit") else Tuning.RUN_BOMB_HIT_M + 12.0
			if ghost.distance + margin >= item["at"]:
				_bot_handled[item] = true
				if _bot_lane in item["lanes"]:
					var target := _free_lane(item)
					while _bot_lane != target:
						var left := target < _bot_lane
						Link.send({"type": "lane_left" if left else "lane_right"})
						_bot_lane += -1 if left else 1
		return


func _free_lane(item: Dictionary) -> int:
	var blocked: Array[int] = []
	for other: Dictionary in run._course.items + run._sky.items:
		if other["kind"] == "hazard" and absf(other["at"] - item["at"]) < 8.0:
			blocked.append_array(other["lanes"])
	var best := _bot_lane
	for lane in Tuning.RUN_LANES:
		if lane in blocked:
			continue
		if best in blocked or absi(lane - _bot_lane) < absi(best - _bot_lane):
			best = lane
	return best



func _on_finished(r: Dictionary) -> void:
	result = r
	done = true


# --- Power-ups -------------------------------------------------------------

func _rover() -> RunRover:
	return RunRover.new()


func _send_and_arrive(cmd: Dictionary) -> void:
	Link.send(cmd)
	_tick(Link.delay + 0.1)


func test_powerup_fills_only_an_empty_slot() -> void:
	var r := _rover()
	check(r.pick_powerup("shield"), "empty slot takes it")
	check(not r.pick_powerup("booster"), "full slot refuses")
	check_eq(r.powerup, "shield", "slot keeps the first")
	check_eq(r.use_powerup("shield"), "shield", "use returns the kind")
	check_eq(r.powerup, "", "slot empty after use")
	check_eq(r.use_powerup(""), "", "using an empty slot does nothing")


func test_shield_absorbs_one_hit() -> void:
	var r := _rover()
	r.pick_powerup("shield")
	r.use_powerup("shield")
	r.damage()
	check_eq(r.hull, Tuning.HULL_MAX, "first hit absorbed")
	check(not r.shield, "shield spent")
	r.damage()
	check_eq(r.hull, Tuning.HULL_MAX - 1, "second hit lands")


func test_booster_is_a_short_speed_burst() -> void:
	var r := _rover()
	var base := r.target_speed()
	r.pick_powerup("booster")
	r.use_powerup("booster")
	check_near(r.target_speed(), base * Tuning.RUN_BOOST_MULT, 0.01, "boosted")
	for i in roundi((Tuning.RUN_BOOST_S + 0.1) / DT):
		r.step(DT)
	check_near(r.target_speed() / Tuning.RUN_SPEEDS[r.speed_step],
		r.level.speed_mult_at(r.distance) if r.level != null else 1.0, 0.01, "back to normal")


func test_power_up_is_used_through_the_link() -> void:
	_start()
	run._rover.pick_powerup("booster")
	_tick(Link.delay + 0.2)   # Earth sees the booster in the slot
	_press("use_powerup")
	var cmd: Dictionary = Link.in_flight_commands()[0]["cmd"]
	check_eq(cmd["type"], "use_powerup", "sent as a command")
	check_eq(cmd.get("kind", ""), "booster", "carries the kind Earth saw")
	_tick(Link.delay - 0.2)
	check_eq(run._rover.powerup, "booster", "not used before it arrives")
	_tick(0.4)
	check_eq(run._rover.powerup, "", "used on arrival")
	check(run._rover.boost_left > 0.0, "booster running")


func test_signal_boost_halves_the_delay_for_5_s() -> void:
	_start()
	var base := Link.delay
	run._rover.pick_powerup("signal_boost")
	_send_and_arrive({"type": "use_powerup", "kind": "signal_boost"})
	_tick(_boost_ramp_s(base))
	check_near(Link.delay_scale, Tuning.RUN_SIGNAL_BOOST_SCALE, 0.001, "scale while boosted")
	check_near(Link.delay, Link.base_delay * Tuning.RUN_SIGNAL_BOOST_SCALE, 0.01, "delay halved")
	_tick(Tuning.RUN_SIGNAL_BOOST_S + _boost_ramp_s(base))
	check_near(Link.delay_scale, 1.0, 0.001, "scale restored")


func test_predictor_shows_where_a_command_sent_now_lands_for_5_s() -> void:
	for f: float in [0.0, 1.0]:
		Tuning.FEED_DELAY = f
		_start()
		_tick(4.0)   # at a steady speed
		run._rover.pick_powerup("predictor")
		_send_and_arrive({"type": "use_powerup", "kind": "predictor"})
		_tick(f + 0.3)
		check(run._ghost.visible, "ghost shown")
		var ghost_at: float = -run._ghost.position.z
		check(ghost_at - run._rover.distance > 5.0, "ahead of the rover, not on it")
		_tick(Link.delay)
		check_near(run._rover.distance, ghost_at, 1.0,
			"f=%.0f: a command sent then lands where the ghost stood" % f)
		_tick(Tuning.RUN_PREDICTOR_S)
		check(not run._ghost.visible, "ghost hidden again")
		run.free()
		run = null


func test_predictor_ghost_follows_commands_already_in_flight() -> void:
	_start()
	_tick(4.0)
	run._rover.pick_powerup("predictor")
	_send_and_arrive({"type": "use_powerup", "kind": "predictor"})
	_tick(0.3)
	Link.send({"type": "lane_left"})
	_tick(Link.delay - 0.1)
	check_near(run._ghost.position.x, RunRover.lane_x(0), 0.05, "ghost already in the new lane")


## Time the signal-boost ramp takes at `delay` (plus a little).
func _boost_ramp_s(delay: float) -> float:
	return delay * (1.0 - Tuning.RUN_SIGNAL_BOOST_SCALE) / Tuning.RUN_SIGNAL_BOOST_RATE + 0.2


# --- Worker C's review, issue #35 ---------------------------------------------

func test_markers_know_about_an_active_booster() -> void:
	var r := RunRover.new()
	r.pick_powerup("booster")
	r.use_powerup("booster")
	var seen := RunRover.from_state(r.get_true_state(), null, INF)
	check_near(seen.target_speed(), r.target_speed(), 0.01,
		"the marker ghost drives at the boosted speed")


func test_signal_boost_does_not_teleport_the_displayed_rover() -> void:
	_start()
	run._rover.distance = 20.0
	_tick(3.0)
	run._rover.pick_powerup("signal_boost")
	Link.send({"type": "use_powerup", "kind": "signal_boost"})
	var prev := float(Link.displayed_state()["distance"])
	var worst := 0.0
	var stalled := 0.0
	var longest_stall := 0.0
	var span := 2.0 * Link.delay + Tuning.RUN_SIGNAL_BOOST_S + 3.0
	for i in roundi(span / DT):
		_tick(DT)
		var d := float(Link.displayed_state()["distance"])
		worst = maxf(worst, d - prev)
		stalled = stalled + DT if d - prev < 0.01 else 0.0
		longest_stall = maxf(longest_stall, stalled)
		prev = d
	check(Link.delay_scale == 1.0, "boost over")
	check(worst < 1.0, "displayed rover moved %.1f m in one frame" % worst)
	check(longest_stall < 0.3, "displayed rover froze for %.2f s" % longest_stall)


func test_e_on_an_empty_slot_does_not_spend_a_later_pickup() -> void:
	_start()
	run._rover.distance = 20.0
	_tick(2.0)
	Link.send({"type": "use_powerup"})  # HUD shows NO POWER-UP
	run._rover.pick_powerup("shield")   # crystal driven through while E is in flight
	_tick(Link.delay + 0.1)
	check_eq(run._rover.powerup, "shield", "the new pickup stays in the slot")


func test_e_sends_nothing_while_earth_sees_an_empty_slot() -> void:
	_start()
	_tick(2.0)
	_press("use_powerup")
	check_eq(Link.in_flight_commands().size(), 0, "no command for an empty slot")


func test_use_for_a_slot_that_changed_is_ignored() -> void:
	var r := RunRover.new()
	r.pick_powerup("booster")
	check_eq(r.use_powerup("shield"), "", "Earth saw a different power-up")
	check_eq(r.powerup, "booster", "slot untouched")


func test_armed_shield_is_in_the_status_beside_another_slot() -> void:
	_start()
	run._rover.pick_powerup("shield")
	run._rover.use_powerup("shield")
	run._rover.pick_powerup("booster")
	_tick(Link.delay + 0.3)
	check_eq(HUD._status.get("powerup", ""), "booster", "slot shows the booster")
	check(HUD._status.get("shield_armed", false), "shield_armed still reported")


func test_level_has_each_power_up_in_a_lane_tracked_as_powerup() -> void:
	_start()
	var kinds: Array[String] = []
	for item: Dictionary in run._course.items:
		if item["type"] == "powerup":
			kinds.append(item["power"])
			check_eq(item["kind"], "powerup", "track kind")
			check_eq(item["lanes"].size(), 1, "in one lane")
	kinds.sort()
	check_eq(kinds, ["booster", "predictor", "shield", "signal_boost"] as Array[String], "all four")


func test_driving_through_a_crystal_fills_the_slot_and_earth_sees_it() -> void:
	_start()
	var crystal: Dictionary = {}
	for item: Dictionary in run._course.items:
		if item["type"] == "powerup" and (crystal.is_empty() or item["at"] < crystal["at"]):
			crystal = item
	run._rover.lane = crystal["lanes"][0]
	run._rover.distance = crystal["at"] - 1.0
	_tick(0.2)
	check_eq(run._rover.powerup, crystal["power"], "slot filled on Mars")
	_tick(Tuning.FEED_DELAY + 0.3)   # live video: at once
	check_eq(str(Link.displayed_state().get("powerup", "")), crystal["power"], "Earth sees it")


func test_power_ups_are_absent_when_the_flag_is_off() -> void:
	GameState.flags["powerups"] = false
	_start()
	var any := false
	for item: Dictionary in run._course.items:
		any = any or item["type"] == "powerup"
	GameState.flags["powerups"] = true
	check(not any, "no crystals on the road")


func test_shield_survives_a_checkpoint_restore() -> void:
	var r := _rover()
	r.pick_powerup("shield")
	r.use_powerup("shield")
	var copy := RunRover.from_state(r.get_true_state(), r.level, r.end_distance)
	check(copy.shield, "shield carried over")
