extends "res://tests/TestCase.gd"
## CB-003 playtest: what a run's end costs, and the battery reach Earth plans with.

const DT := 1.0 / 60.0
const SITES: Array[String] = ["plains_of_dust", "ash_ridge", "deep_canyon", "polar_rim"]


func after() -> void:
	RunState.active = false


func test_salvage_brings_home_a_share_of_the_hold_and_all_that_was_banked() -> void:
	RunState.begin("prospect", "deep_canyon", 20)
	RunState.scoop(4)
	RunState.bank()
	RunState.scoop(7)
	var result := RunState.finish("returned", 0.5)
	check_eq(result["salvaged"], 4, "half of 7, rounded")
	check_eq(result["banked"], 8, "4 from the pad + 4 salvaged")
	check_eq(result["lost"], 3, "the rest")


func test_salvage_applies_only_to_a_craft_that_returned() -> void:
	RunState.begin("prospect", "deep_canyon", 20)
	RunState.scoop(6)
	var result := RunState.finish("battery", 0.5)
	check_eq(result["salvaged"], 0, "nothing")
	check_eq(result["lost"], 6, "all of it")


func test_reach_is_the_seconds_of_battery_at_the_chosen_speed() -> void:
	# 30 units at 0.5 units/s = 60 s; 60 s at 12 m/s = 720 m; 90 % planned on.
	check_near(RunRover.reach_m({"battery": 0.5, "speed_step": 1}, 60.0), 648.0, 0.5, "middle speed")
	check_near(RunRover.reach_m({"battery": 0.5, "speed_step": 0}, 60.0), 432.0, 0.5, "slow")
	check_eq(RunRover.reach_m({}, 0.0), 0.0, "no battery, no reach")


func test_the_rover_really_gets_as_far_as_the_reach_says() -> void:
	for site in SITES:
		for step in Tuning.RUN_SPEEDS.size():
			var endless := RunEndless.new()
			var level := endless.setup(site, 5, 0.0)
			var rover := RunRover.new()
			rover.level = level
			rover.speed_step = step
			rover.speed = Tuning.RUN_SPEEDS[step]
			rover.battery_max = 60.0
			rover.battery = 60.0
			var reach := RunRover.reach_m(rover.get_true_state(), 60.0)
			while not rover.flat():
				endless._generate_to(rover.distance + 100.0)
				rover.step(DT)
			check(rover.distance >= reach, "%s step %d: %.0f m driven, %.0f m promised"
				% [site, step, rover.distance, reach])
			endless.free()


func test_the_next_pad_is_known_beyond_the_road_built_so_far() -> void:
	var gen := RunGenerator.new("ash_ridge", 9)
	var pads: Array[float] = []
	while gen.distance < 4000.0:
		pads.append_array(gen.next_chunk()["pads"])
	var endless := RunEndless.new()
	endless.setup("ash_ridge", 9, 0.0)
	var from := 0.0
	for pad in pads.slice(0, 6):
		check_near(endless.next_pad(from), pad, 0.01, "next pad from %.0f m" % from)
		from = pad + 1.0
	endless.free()


func test_the_objective_says_when_the_next_pad_is_out_of_reach() -> void:
	var run: Script = load("res://missions/run/Run.gd")
	check_eq(run.pad_text(243.0, 655.0), "Next pad 250 m · reach 650 m", "in reach")
	check_eq(run.pad_text(420.0, 300.0), "Pad 420 m · reach 300 m · TOO FAR", "out of reach")


func test_return_is_only_advised_while_the_battery_still_covers_it() -> void:
	var run: Script = load("res://missions/run/Run.gd")
	check(run.advise_return(350.0, 200.0, 160.0), "pad too far, extraction reachable")
	check(not run.advise_return(350.0, 400.0, 160.0), "pad in reach")
	check(not run.advise_return(350.0, 100.0, 160.0), "too late: RETURN would not make it")
