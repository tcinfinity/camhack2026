extends "res://tests/TestCase.gd"
## Five-lane roads on the harder sites, and what clean driving earns.

const SITES: Array[String] = ["plains_of_dust", "ash_ridge", "deep_canyon", "polar_rim"]

var _story: Dictionary


func before() -> void:
	_story = GameState.story
	GameState.story = {}
	Tuning.RUN_LANES = Tuning.RUN_LANES_WIDE


func after() -> void:
	GameState.story = _story
	Tuning.RUN_LANES = Tuning.RUN_LANES_BASE


func test_hard_levels_have_five_lanes_and_easy_ones_three() -> void:
	check_eq(RunDifficulty.lanes(0), 3, "the first run")
	check_eq(RunDifficulty.lanes(1), 3)
	check_eq(RunDifficulty.lanes(Tuning.RUN_DIFF_MAX_LEVEL), 5)
	GameState.story = {"surface_runs": 1}
	check_eq(RunDifficulty.lanes(RunDifficulty.level("deep_canyon")), 3, "Deep Canyon")
	check_eq(RunDifficulty.lanes(RunDifficulty.level("ash_ridge")), 5, "Ash Ridge")


func test_any_other_mission_goes_back_to_three_lanes() -> void:
	var mission := Mission.new()
	tree.root.add_child(mission)
	check_eq(Tuning.RUN_LANES, 3)
	mission.free()


func test_the_rover_starts_in_the_middle_and_reaches_both_edges() -> void:
	var rover := RunRover.new()
	check_eq(rover.lane, 2)
	check_near(RunRover.lane_x(rover.lane), 0.0, 0.001, "the middle of the road")
	for i in 6:
		rover.apply({"type": "lane_left"})
	check_eq(rover.lane, 0)
	for i in 6:
		rover.apply({"type": "lane_right"})
	check_eq(rover.lane, 4)
	check_eq(Tuning.RUN_PAD_LANE, 2, "pads stay in the middle")


## Whichever lane the rover is in, a free one is at most two away.
func test_every_row_leaves_a_lane_in_reach() -> void:
	var cracks := 0
	for site in SITES:
		for level_n in range(Tuning.RUN_WIDE_FROM_LEVEL, Tuning.RUN_DIFF_MAX_LEVEL + 1):
			for run_seed in 6:
				for chunk in _road(site, run_seed, level_n, 2500.0):
					for h: Dictionary in chunk["hazards"]:
						if h["type"] == "rock":
							check(RunGenerator.row_is_fair(h["lanes"]), "%s L%d rocks %s" % [site, level_n, h["lanes"]])
						else:
							cracks += 1
							check_eq(h["lanes"].size(), 5, "a crack is jumped, never driven round")
					for e: Dictionary in chunk["events"]:
						if e.has("lanes"):
							check(RunGenerator.row_is_fair(e["lanes"]), "%s L%d %s %s" % [site, level_n, e["type"], e["lanes"]])
	check(cracks > 0, "cracks were seen")


func test_rows_are_far_enough_apart_to_cross_two_lanes_at_top_speed() -> void:
	var v: float = Tuning.RUN_SPEEDS[-1] * Tuning.RUN_SLOPE_DOWN_MULT \
		* RunDifficulty.speed_mult(1e6, Tuning.RUN_DIFF_MAX_LEVEL)
	var need := maxf(Tuning.RUN_JUMP_S, Tuning.RUN_WIDE_REACH * Tuning.RUN_LANE_CHANGE_S)
	for site in SITES:
		for run_seed in 6:
			var rows: Array[float] = []
			for chunk in _road(site, run_seed, Tuning.RUN_DIFF_MAX_LEVEL, 3000.0):
				for h: Dictionary in chunk["hazards"]:
					rows.append(h["at"])
			rows.sort()
			for i in range(1, rows.size()):
				check((rows[i] - rows[i - 1]) / v >= need, "%s seed %d: %.0f m apart" % [site, run_seed, rows[i] - rows[i - 1]])


func test_five_lanes_hold_more_in_the_way_than_three() -> void:
	check_eq(_blocked_share(5) > _blocked_share(3), true, "%.2f of the road, %.2f before" % [_blocked_share(5), _blocked_share(3)])


func test_the_road_is_as_wide_as_its_lanes() -> void:
	RunTerrain.warm_up()
	var xs := RunRoad.columns()
	for lane in Tuning.RUN_LANES:
		check(RunTerrain.road_share(RunRover.lane_x(lane), 30.0) > 0.9, "lane %d is on the track" % lane)
	for i in range(1, xs.size()):
		check(xs[i] > xs[i - 1], "columns in order at %.2f" % xs[i])


func test_clean_driving_raises_what_a_scoop_is_worth_until_a_hit() -> void:
	var rover := RunRover.new()
	var course := RunCourse.new()
	for i in Tuning.RUN_STREAK_EVERY + 1:
		course.items.append({"type": "rock", "kind": "hazard", "lanes": [0] as Array[int], "at": 10.0 * (i + 1), "hit": false})
	rover.distance = 10.0 * Tuning.RUN_STREAK_EVERY + 5.0
	course.collide(rover, 0.0)
	check_eq(rover.streak, Tuning.RUN_STREAK_EVERY, "passed without a hit")
	check_eq(RunDifficulty.streak_bonus(rover.streak), 1)
	check_eq(RunDifficulty.streak_bonus(1000), Tuning.RUN_STREAK_MAX, "capped")
	var from := rover.distance
	rover.x = RunRover.lane_x(0)
	rover.distance += 10.0
	course.collide(rover, from)
	check_eq(rover.streak, 0, "a hit ends it")
	course.free()


func _blocked_share(lanes: int) -> float:
	Tuning.RUN_LANES = lanes
	var blocked := 0
	var rows := 0
	for run_seed in 10:
		for chunk in _road("deep_canyon", run_seed, Tuning.RUN_DIFF_MAX_LEVEL, 2500.0):
			for h: Dictionary in chunk["hazards"]:
				if h["type"] == "rock":
					rows += 1
					blocked += h["lanes"].size()
	Tuning.RUN_LANES = Tuning.RUN_LANES_WIDE
	return float(blocked) / (rows * lanes)


func _road(site: String, run_seed: int, level_n: int, metres: float) -> Array:
	var gen := RunGenerator.new(site, run_seed, level_n)
	var out := []
	while gen.distance < metres:
		out.append(gen.next_chunk())
	return out
