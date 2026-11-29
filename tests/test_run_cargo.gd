extends "res://tests/TestCase.gd"
## Prospecting cargo (CB-002 §2.2): scooping, rich patches, uplink pads, bank,
## return, battery and the short --demo run. Stepped by hand.

const DT := 1.0 / 60.0
const SITES: Array[String] = ["plains_of_dust", "ash_ridge", "deep_canyon", "polar_rim"]

var run: Node = null
var result := {}
var done := false
var _chassis := ""
var _modules: Array[String] = []


func before() -> void:
	Link.auto_step = false
	GameState.demo_mode = false
	_chassis = Loadout.chassis
	_modules = Loadout.modules.duplicate()


func after() -> void:
	_free()
	Loadout.chassis = _chassis
	Loadout.modules.assign(_modules)
	RunState.active = false
	GameState.demo_mode = false
	GameState.camera_tier = 1
	Link.reset(0.0)
	Link.auto_step = true
	HUD.set_mode("")


func test_scooping_is_richer_on_patches_and_stops_when_full() -> void:
	var level := _road([{"lane": 1, "at": 20.0, "length": 30.0}], [])
	var soil := Tuning.RUN_SCOOP_PER_M * 100.0
	var rich := soil + Tuning.RUN_SCOOP_RICH_PER_M * 30.0
	check_eq(_drive_cargo(level, 1, 100.0, 99), int(rich), "through the patch")
	check_eq(_drive_cargo(level, 0, 100.0, 99), int(soil), "beside the patch")
	check(int(rich) >= int(soil) + 2, "a patch is worth steering for")
	check_eq(_drive_cargo(level, 1, 100.0, 2), 2, "no more than the hold takes")


func test_nothing_is_scooped_in_the_air() -> void:
	var level := _road([], [])
	var cargo := _cargo(level, 99)
	var rover := _rover(level, 1)
	for i in 600:
		rover.apply({"type": "jump"})
		var from := rover.distance
		rover.step(DT)
		if rover.airborne():
			cargo.collide(rover, from)
	check_eq(RunState.unbanked, 0, "airborne")
	cargo.free()


func test_driving_over_a_pad_in_its_lane_banks() -> void:
	var level := _road([], [50.0])
	var lane := Tuning.RUN_PAD_LANE
	var cargo := _cargo(level, 20)
	RunState.scoop(6)
	_drive(cargo, _rover(level, lane), 60.0)
	check(RunState.banked >= 6 and RunState.unbanked <= 1, "banked %d" % RunState.banked)
	check_eq(cargo.pad_banks, 1, "one canister")
	cargo.free()
	cargo = _cargo(level, 20)
	RunState.scoop(6)
	_drive(cargo, _rover(level, (lane + 1) % Tuning.RUN_LANES), 60.0)
	check_eq(RunState.banked, 0, "the other lanes miss it")
	cargo.free()


func test_bank_command_launches_at_the_next_pad_from_any_lane() -> void:
	var level := _road([], [50.0, 150.0])
	var cargo := _cargo(level, 20)
	RunState.scoop(6)
	var rover := _rover(level, 0)
	rover.apply({"type": "bank"})
	_drive(cargo, rover, 60.0)
	check(RunState.banked >= 6, "banked at the first pad")
	check(not rover.bank_armed, "used up")
	_drive(cargo, rover, 160.0)
	check_eq(cargo.pad_banks, 1, "the second pad needs another BANK")
	cargo.free()


func test_hud_cargo_comes_from_telemetry_one_delay_late() -> void:
	Loadout.set_chassis("prospector")
	_start("plains_of_dust", 11)
	Link.downlink_scale = 1.0  # the mission sets 0 (live video); this covers delayed telemetry
	_tick(Link.delay + 0.5)   # telemetry is flowing
	RunState.scoop(5)
	_tick(0.2)
	check_eq(int(run.status_values(_shown())["unbanked"]), 0, "Earth has not heard yet")
	_tick(Link.delay + 0.5)
	var status: Dictionary = run.status_values(_shown())
	check(int(status["unbanked"]) >= 5, "unbanked %s" % status["unbanked"])
	check_eq(int(status["banked"]), 0, "nothing banked")
	check_eq(int(status["cargo_max"]), int(Loadout.stats()["cargo"]), "hold size from the loadout")
	check(float(status["battery"]) < 1.0 and float(status["battery"]) > 0.9, "battery %s" % status["battery"])
	check(RunState.distance > 0.0, "distance counted")


func test_the_story_run_has_no_cargo() -> void:
	run = load("res://missions/run/Run.tscn").instantiate()
	tree.root.add_child(run)
	_tick(0.5)
	var status: Dictionary = run.status_values(_shown())
	check(not status.has("unbanked") and not status.has("battery"), "no cargo keys")
	_press(KEY_R)
	_press(KEY_B)
	check_eq(Link.in_flight_commands().size(), 0, "no bank or return on the story run")


func test_return_drives_to_extraction_and_salvages_half_the_hold() -> void:
	Loadout.set_chassis("prospector")
	_start("plains_of_dust", 11)
	_tick(1.0)
	RunState.scoop(4)
	_press(KEY_R)
	_tick(Link.delay + 0.1)
	var sent_from: float = run.true_rover().distance
	var at: float = run.true_rover().end_distance
	check_near(at - sent_from, Tuning.RUN_RETURN_M, 3.0, "extraction ahead")
	_tick(30.0, true)
	check(done, "run over")
	check_eq(result.get("reason", ""), "returned", "reason")
	var salvaged: int = result.get("salvaged", -1)
	var hold: int = salvaged + int(result.get("lost", 0))
	check(hold >= 4, "the hold came back: %s" % result)
	check_eq(salvaged, roundi(hold * 0.5), "half of it is saved")
	check_eq(result.get("banked", 0), salvaged, "and banked")
	check(not result.get("craft_lost", true), "craft kept")
	check_eq(Loadout.chassis, "prospector", "the rover comes home")


func test_recall_booster_brings_extraction_closer() -> void:
	Loadout.set_chassis("prospector")
	Loadout.modules.assign(["recall_booster"])
	_start("plains_of_dust", 11)
	_press(KEY_R)
	_tick(Link.delay + 0.1)
	var rover: RunRover = run.true_rover()
	check_near(rover.end_distance - rover.distance, Tuning.RUN_RETURN_RECALL_M, 3.0, "closer")


func test_an_empty_battery_loses_unbanked_cargo_but_the_rover_is_recovered() -> void:
	Loadout.set_chassis("prospector")
	Loadout.modules.assign(["cargo_bay"])
	_start("plains_of_dust", 11)
	RunState.scoop(5)
	run.true_rover().battery = 0.5
	_tick(1.0 + Link.delay + Tuning.RUN_RESTART_S + 1.0)
	check(done, "run over")
	check_eq(result.get("reason", ""), "battery", "reason")
	check(result.get("lost", 0) >= 5, "unbanked lost: %s" % result)
	check_eq(Loadout.chassis, "prospector", "chassis recovered")
	check_eq(Loadout.modules, ["cargo_bay"] as Array[String], "modules recovered")
	check(not result.get("craft_lost", true), "not a lost craft")


func test_demo_run_lasts_about_forty_seconds_with_one_bank() -> void:
	GameState.demo_mode = true
	Loadout.set_chassis("scrap_bot")
	for site: String in SITES:
		_start(site, Tuning.RUN_DEMO_SEED)
		run.true_rover().hull = 99   # only the timing is under test
		_tick(60.0)
		check(done, "%s: ended by itself" % site)
		check_eq(result.get("reason", ""), "returned", "%s: reason" % site)
		check_near(float(result.get("time", 0.0)), 40.0, 5.0, "%s: seconds" % site)
		check_eq(int(result.get("pad_banks", 0)), 1, "%s: one bank at a pad" % site)
		check(int(result.get("banked", 0)) > 0, "%s: something banked" % site)
		_free()


# --- helpers ---------------------------------------------------------------------

## A flat road with the given patches and pads.
func _road(patches: Array, pads: Array) -> RunLevel:
	var level := RunLevel.endless("test")
	level.is_endless = false   # no speed growth: these are cargo tests
	level.append_chunk({"slope": 0.0, "length": 400.0, "patches": patches, "pads": pads})
	return level


func _cargo(level: RunLevel, capacity: int) -> RunCargo:
	RunState.begin("prospect", "plains_of_dust", capacity)
	var cargo := RunCargo.new()
	tree.root.add_child(cargo)
	cargo.build(level)
	return cargo


func _rover(level: RunLevel, lane: int) -> RunRover:
	var rover := RunRover.new()
	rover.level = level
	rover.lane = lane
	rover.x = RunRover.lane_x(lane)
	return rover


func _drive(cargo: RunCargo, rover: RunRover, to: float) -> void:
	while rover.distance < to:
		var from := rover.distance
		rover.step(DT)
		cargo.collide(rover, from)


func _drive_cargo(level: RunLevel, lane: int, to: float, capacity: int) -> int:
	var cargo := _cargo(level, capacity)
	_drive(cargo, _rover(level, lane), to)
	var got := RunState.unbanked
	cargo.free()
	return got


func _start(site: String, run_seed: int) -> void:
	done = false
	result = {}
	RunState.begin("prospect", site, int(Loadout.stats()["cargo"]))
	run = load("res://missions/run/Run.tscn").instantiate()
	run.set_meta("seed", run_seed)
	run.finished.connect(func(r: Dictionary) -> void:
		result = r
		done = true)
	tree.root.add_child(run)


func _free() -> void:
	if run != null:
		run.free()
		run = null
	RunState.active = false


func _shown() -> Dictionary:
	var shown := Link.displayed_state()
	return shown if not shown.is_empty() else run._start_state


func _press(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	run._unhandled_input(event)


## `safe` keeps the rover unhurt, so hazards do not end the run early.
func _tick(seconds: float, safe := false) -> void:
	for i in maxi(roundi(seconds / DT), 1):
		if done:
			return
		if safe or GameState.demo_mode:
			run.true_rover().hull = 99
		Link.advance(DT)
		run._physics_process(DT)
		run._process(DT)
