extends "res://tests/TestCase.gd"
## CB-005: the further a prospecting run goes, the more each scoop is worth (the
## hold takes the same space), and the road keeps getting harder.

var _story: Dictionary


func before() -> void:
	_story = GameState.story
	GameState.story = {}
	GameState.demo_mode = false


func after() -> void:
	GameState.story = _story
	GameState.demo_mode = false
	RunState.active = false


func test_richness_steps_up_with_distance_and_never_in_the_demo() -> void:
	check_eq(RunCargo.richness_at(0.0), 1, "at the relay")
	check_eq(RunCargo.richness_at(499.0), 1, "just short")
	check_eq(RunCargo.richness_at(500.0), 2, "x2")
	check_eq(RunCargo.richness_at(1300.0), 3, "x3")
	GameState.demo_mode = true
	check_eq(RunCargo.richness_at(1300.0), 1, "--demo unchanged")


func test_rich_scoops_are_worth_more_and_take_the_same_space() -> void:
	RunState.begin("prospect", "deep_canyon", 8)
	RunState.scoop(3)
	check_eq(RunState.scoop(3, 2), 3, "three units fit")
	check_eq(RunState.load, 6, "hold space")
	check_eq(RunState.unbanked, 9, "worth")
	check_eq(RunState.scoop(5, 3), 2, "only the room left")
	check(RunState.cargo_full(), "full")
	check_eq(RunState.unbanked, 15, "worth of a full hold")
	check_eq(RunState.bank(), 15, "the pad banks the worth")
	check_eq(RunState.load, 0, "emptied")
	RunState.scoop(4, 3)
	var result := RunState.finish("destroyed")
	check_eq(result["lost"], 12, "deep cargo is still at risk")
	check_eq(result["banked"], 15, "what was banked stays")


func test_a_cargo_pass_far_out_scoops_rich() -> void:
	var level := RunLevel.endless("deep_canyon")
	level.append_chunk({"slope": 0.0, "length": 900.0})
	var cargo := RunCargo.new()
	tree.root.add_child(cargo)
	cargo.build(level)
	RunState.begin("prospect", "deep_canyon", 50)
	var rover := RunRover.new()
	rover.level = level
	rover.distance = 800.0
	cargo.collide(rover, 600.0)
	check(RunState.load > 0 and RunState.unbanked == 2 * RunState.load,
		"%d units worth %d" % [RunState.load, RunState.unbanked])
	cargo.free()


func test_the_road_keeps_getting_harder_within_a_run() -> void:
	var near := 0
	var far := 0
	var asteroids_near := false
	var asteroids_far := false
	for run_seed in 12:
		var gen := RunGenerator.new("plains_of_dust", run_seed)
		while gen.distance < 3000.0:
			var chunk := gen.next_chunk()
			var n: int = chunk["hazards"].size() + chunk["events"].size()
			var rock: bool = chunk["events"].any(func(e: Dictionary) -> bool: return e["type"] == "falling_rock")
			if chunk["start"] >= 900.0 and chunk["start"] < 1500.0:
				near += n
				asteroids_near = asteroids_near or rock
			elif chunk["start"] >= 2400.0:
				far += n
				asteroids_far = asteroids_far or rock
			elif chunk["start"] < 600.0:
				check(not rock, "no unlocks near the relay on a first run")
	check(far > near * 1.08, "%d obstacles far out, %d nearer" % [far, near])
	check(asteroids_far and asteroids_near, "harder kinds arrive")
