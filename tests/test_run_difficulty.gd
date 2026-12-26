extends "res://tests/TestCase.gd"
## CB-005: runs get slowly harder from the second surface run on, by runs done
## and by site, and every level stays fair under the command delay.

const SITES: Array[String] = ["plains_of_dust", "ash_ridge", "deep_canyon", "polar_rim"]
const WARN_S := 1.5   # on top of d + f (HazardDirector's rule, CB-003 margin)

var _story: Dictionary


func before() -> void:
	GameState.demo_mode = false
	_story = GameState.story
	GameState.story = {}


func after() -> void:
	GameState.story = _story
	GameState.demo_mode = false
	Tuning.FEED_DELAY = 0.0


func test_the_first_run_is_untouched_and_the_level_rises_slowly() -> void:
	check_eq(RunDifficulty.level("deep_canyon"), 0, "first run")
	check_eq(RunDifficulty.level("polar_rim"), 0, "first run, even on a hard site")
	for site in SITES:
		var last := 0
		for runs in range(1, 20):
			GameState.story["surface_runs"] = runs
			var now := RunDifficulty.level(site)
			check(now >= maxi(last, 1), "%s run %d: %d then %d" % [site, runs + 1, last, now])
			check(last == 0 or now - last <= 1, "%s run %d: %d then %d" % [site, runs + 1, last, now])
			check(now <= Tuning.RUN_DIFF_MAX_LEVEL, "capped")
			last = now


func test_the_number_on_the_globe_is_how_hard_the_site_is() -> void:
	var by_danger := SITES.duplicate()
	by_danger.sort_custom(func(a: String, b: String) -> bool:
		return SiteCatalog.site(a)["danger"] < SiteCatalog.site(b)["danger"])
	check_eq(by_danger, ["deep_canyon", "plains_of_dust", "polar_rim", "ash_ridge"], "easiest first")
	check_eq(int(SiteCatalog.site("deep_canyon")["danger"]), 1, "the first site is the easiest")
	for runs: int in [1, 6, 20]:
		GameState.story["surface_runs"] = runs
		var levels := by_danger.map(func(s: String) -> int: return RunDifficulty.level(s))
		for i in range(1, levels.size()):
			check(levels[i] >= levels[i - 1], "after %d runs: %s" % [runs, levels])
		check(levels[-1] > levels[0], "after %d runs: %s" % [runs, levels])


func test_an_old_save_with_a_deposit_has_done_a_run() -> void:
	GameState.story = {"deposits": ["deep_canyon"]}
	check_eq(RunDifficulty.runs_done(), 1, "one run")


func test_only_a_run_that_returned_counts_and_never_the_demo() -> void:
	RunDifficulty.record("destroyed")
	RunDifficulty.record("battery")
	check_eq(RunDifficulty.runs_done(), 0, "lost runs")
	RunDifficulty.record("returned")
	RunDifficulty.record("returned")
	check_eq(RunDifficulty.runs_done(), 2, "two returned")
	GameState.demo_mode = true
	RunDifficulty.record("returned")
	check_eq(int(GameState.story["surface_runs"]), 2, "demo")
	check_eq(RunDifficulty.level("deep_canyon"), 0, "--demo keeps its difficulty")


func test_level_0_is_the_road_as_before() -> void:
	for site in SITES:
		var a := _road(site, 11, 0, 3000.0)
		var gen := RunGenerator.new(site, 11)
		var b := []
		while gen.distance < 3000.0:
			b.append(gen.next_chunk())
		check_eq(str(a), str(b), site)


func test_harder_levels_have_more_obstacles_new_kinds_and_more_speed() -> void:
	var last := 0
	for level_n: int in [0, 3, Tuning.RUN_DIFF_MAX_LEVEL]:
		var count := 0
		for site in SITES:
			for run_seed in 6:
				for chunk in _road(site, run_seed, level_n, 2000.0):
					count += chunk["hazards"].size() + chunk["events"].size()
		check(count > last * 1.1, "level %d: %d obstacles after %d" % [level_n, count, last])
		last = count
	check(not _kinds("deep_canyon", 1, 400.0).has("eruption"), "no volcano early on run 2")
	check(_kinds("plains_of_dust", 4, 400.0).has("falling_rock"), "asteroids unlock")
	check(_kinds("plains_of_dust", Tuning.RUN_DIFF_MAX_LEVEL, 400.0).has("eruption"), "eruptions unlock")
	check(RunDifficulty.speed_mult(0.0, 4) > RunDifficulty.speed_mult(0.0, 0), "faster")
	check(RunDifficulty.delay_at(0.0, 4) > RunDifficulty.delay_at(0.0, 0), "longer delay")
	check_near(RunDifficulty.speed_mult(500.0, 0), RunGenerator.speed_mult(500.0), 0.0001, "level 0 speed")
	check_near(RunDifficulty.delay_at(500.0, 0), RunGenerator.delay_at(500.0), 0.0001, "level 0 delay")


func test_every_level_is_fair_under_the_delay() -> void:
	Tuning.FEED_DELAY = 0.25
	var top := Tuning.RUN_SPEEDS[-1] * Tuning.RUN_SLOPE_DOWN_MULT
	for level_n in Tuning.RUN_DIFF_MAX_LEVEL + 1:
		var v := top * RunDifficulty.speed_mult(1e6, level_n)
		var d := RunDifficulty.delay_at(1e6, level_n)
		var lead := d + Tuning.FEED_DELAY + WARN_S
		var seen := RunDifficulty.warn_range(v, d)
		check(seen / v >= lead, "level %d: road hazards seen %.1f s ahead, need %.1f" % [level_n, seen / v, lead])
		check(seen <= Tuning.MARS_FOG_END, "level %d: ... and within sight (%.0f m)" % [level_n, seen])
		check(Tuning.RUN_FALL_S >= lead, "level %d: falling things" % level_n)
		for site in SITES:
			for run_seed in 8:
				_check_spacing(site, run_seed, level_n, v)


## Rows never block every lane, and are far enough apart at top speed to jump or
## cross two lanes between them.
func _check_spacing(site: String, run_seed: int, level_n: int, v: float) -> void:
	var rows: Array = []   # [at, lanes blocked]
	for chunk in _road(site, run_seed, level_n, 3000.0):
		for h: Dictionary in chunk["hazards"]:
			rows.append([h["at"], h["lanes"] if h["type"] == "rock" else []])
		for e: Dictionary in chunk["events"]:
			if e["type"] in ["falling_rock", "eruption", "lava_bomb", "lava_flow"]:
				rows.append([e["at"], LavaRules.lanes(e) if e["type"] in LavaRules.TYPES else e.get("lanes", [e.get("lane", -1)])])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var need := maxf(Tuning.RUN_JUMP_S, 2.0 * Tuning.RUN_LANE_CHANGE_S)
	for i in rows.size():
		check(rows[i][1].size() < Tuning.RUN_LANES, "%s L%d: a lane is left" % [site, level_n])
		if i > 0:
			var gap: float = rows[i][0] - rows[i - 1][0]
			check(gap / v >= need, "%s L%d seed %d: rows %.0f m apart at %.0f m" % [site, level_n, run_seed,
				gap, rows[i][0]])


func _road(site: String, run_seed: int, level_n: int, metres: float) -> Array:
	var gen := RunGenerator.new(site, run_seed, level_n)
	var out := []
	while gen.distance < metres:
		out.append(gen.next_chunk())
	return out


## Every hazard and event type in the first `metres` of eight roads.
func _kinds(site: String, level_n: int, metres: float) -> Dictionary:
	var out := {}
	for run_seed in 8:
		for chunk in _road(site, run_seed, level_n, metres):
			for e: Dictionary in chunk["hazards"] + chunk["events"]:
				out[e["type"]] = true
	return out
