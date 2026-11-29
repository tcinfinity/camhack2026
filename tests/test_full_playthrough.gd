extends "res://tests/TestCase.gd"
## The full-game soak driver (tools/FullPlaythrough.gd): what it accepts as a
## step of CB-005's arc, how it reports one that is missing, and that a real
## child run gets from New Game to the first such report with no errors.

const Driver := preload("res://tools/FullPlaythrough.gd")

var _snapshot := {}
var _results := {}


func before() -> void:
	_snapshot = SaveGame.snapshot()
	_results = GameState.results.duplicate(true)
	SaveGame.new_game()
	GameState.results = {}


func after() -> void:
	SaveGame.restore(_snapshot)
	GameState.results = _results


func _driver(keep_going := false) -> Node:
	var d: Node = Driver.new()
	d.keep_going = keep_going
	d.quiet = true
	return d


## New Game to the hub, as Main reports it.
func _to_hub(d: Node) -> void:
	d.on_step("splash", "launch")
	GameState.results["launch"] = {}
	d.on_step("launch", "card:after_launch")
	d.on_step("card:after_launch", "landing")
	GameState.results["landing"] = {}
	d.on_step("landing", "arrival")
	d.on_step("arrival", "globe")


func _first_run(d: Node, lessons: int) -> void:
	d.on_step("loadout", "run")
	for i in lessons:
		d.on_lesson("lesson_%d" % i)
	GameState.results["run"] = {"reason": "returned", "site_id": "deep_canyon"}
	d.on_step("run", "results:run")


func test_the_opening_is_reached_in_order() -> void:
	var d := _driver()
	_to_hub(d)
	check_eq(d.current(), "first_run_teaching")
	check_eq(d.reached, ["new_game", "launch", "landing", "base_arrival"])
	check_eq(d.exit_code, -1, "still going")
	d.free()


func test_a_first_run_that_teaches_nothing_stops_the_soak() -> void:
	var d := _driver()
	_to_hub(d)
	_first_run(d, 0)
	check_eq(d.missing.keys(), ["first_run_teaching"])
	check_eq(d.exit_code, 2)
	check(d.lines.any(func(l: String) -> bool: return l.begins_with("FULL MISSING first_run_teaching: ")),
			"the line names the step")
	d.free()


func test_the_launch_lessons_do_not_count_as_the_runs() -> void:
	var d := _driver()
	d.on_lesson("throttle")
	_to_hub(d)
	_first_run(d, 0)
	check_eq(d.missing.keys(), ["first_run_teaching"])
	d.free()


func test_a_first_run_that_ends_at_the_hub_has_no_cave_entrance() -> void:
	var d := _driver()
	_to_hub(d)
	_first_run(d, 3)
	Economy.earn({"iron": 5})
	d.on_step("results:run", "globe")
	check_eq(d.missing.keys(), ["cave_entrance"])
	check("first_run_iron_only" in d.reached, "iron only was fine")
	d.free()


func test_keep_going_reports_each_missing_step_and_carries_on() -> void:
	var d := _driver(true)
	_to_hub(d)
	_first_run(d, 0)
	Economy.earn({"iron": 5, "lumenite": 1})
	d.on_step("results:run", "globe")
	check_eq(d.missing.keys(), ["first_run_teaching", "first_run_iron_only", "cave_entrance"])
	check_eq(d.current(), "first_dig")
	check_eq(d.exit_code, -1)
	d.free()


func test_a_step_not_reached_within_its_runs_is_reported_with_why() -> void:
	var d := _driver()
	d.skip_to("first_upgrade")
	for i in d.budget("first_upgrade") + 1:
		d.on_step("run", "results:run")
	check_eq(d.missing.keys(), ["first_upgrade"])
	check(str(d.missing.get("first_upgrade")).contains("Optics Lab"), "says what blocks the build")
	d.free()


func test_the_hub_builds_what_the_step_needs_once_it_can() -> void:
	var d := _driver()
	d.skip_to("first_upgrade")
	check_eq(d.plan_hub()["do"], "launch", "nothing to build with yet")
	Economy.earn({"iron": 30, "lumenite": 6})
	check_eq(d.plan_hub(), {"do": "build", "id": "optics_lab"})
	d.free()


## Pacing is read off milestones: noted when the game first does them, even if
## an earlier step of the arc is still open.
func test_a_milestone_is_noted_when_it_happens_not_when_its_step_is_due() -> void:
	var d := _driver()
	d.skip_to("second_site")
	StoryDirector.set_flag("chase_won")
	GameState.results["run"] = {"reason": "returned", "site_id": "deep_canyon", "distance": 900.0}
	d.on_step("run", "results:run")
	d.on_step("results:run", "globe")
	var noted: Array = d.lines.filter(func(l: String) -> bool: return l.begins_with("FULL milestone echo_chase "))
	check_eq(noted.size(), 1, "once")
	check(str(noted).contains("runs 1"), "after the run that did it")
	check(d.lines.any(func(l: String) -> bool: return l.begins_with("FULL run 1 ")), "each run is listed")
	d.free()


## A competent player builds what the arc will need as soon as it can be paid
## for, not only once that step comes round.
func test_the_hub_builds_ahead_of_the_step() -> void:
	var d := _driver()
	d.skip_to("second_site")
	StoryDirector.set_flag("lumenite_found")
	GameState.buildings["optics_lab"] = 1
	Economy.from_dict({"iron": 500, "ice": 200, "lumenite": 50})
	check_eq(d.plan_hub(), {"do": "build", "id": "water_plant"})
	d.free()


## Lumenite is under the first site, not on it: short of lumenite, dig again.
func test_the_hub_digs_for_what_only_a_dig_gives() -> void:
	var d := _driver()
	d.skip_to("first_upgrade")
	GameState.story["deposits"] = ["deep_canyon"]
	StoryDirector.set_flag("lumenite_found")
	Economy.from_dict({"iron": 100, "lumenite": 2})
	check_eq(d.plan_hub(), {"do": "launch", "site": "deep_canyon", "kind": "dig"})
	Economy.from_dict({"lumenite": 2, "ice": 50})
	GameState.buildings["optics_lab"] = 1
	check_eq(d.plan_hub()["kind"], "run", "iron is on the surface")
	d.free()


## A dig that brought nothing home says the shaft is worked out (the autoplay's
## program cannot mine it twice).
func test_the_hub_does_not_go_back_to_a_dry_dig() -> void:
	var d := _driver()
	d.skip_to("first_upgrade")
	GameState.story["deposits"] = ["deep_canyon"]
	StoryDirector.set_flag("lumenite_found")
	Economy.from_dict({"iron": 100})
	GameState.results["dig"] = {"reason": "returned", "site_id": "deep_canyon", "ore": 0}
	d.on_step("dig", "results:dig")
	check_eq(d.plan_hub()["kind"], "run")
	d.free()


## Built through the base screen itself, so a change to it shows up here.
func test_it_builds_through_the_base_screen() -> void:
	StoryDirector.set_flag("lumenite_found")
	Economy.from_dict({"iron": 200, "ice": 50, "lumenite": 20})
	var base: Control = load("res://base/Base.tscn").instantiate()
	tree.root.add_child(base)
	var d := _driver()
	check(d.build_at_base(base, "optics_lab"), "a new building, on a free plot")
	check_eq(Buildings.tier("optics_lab"), 1, "built")
	check(not d.build_at_base(base, "armoury"), "a locked one says so")
	base.free()
	d.free()
	HUD.clear()


## The miniboss: fire on the player's own cue, get out of a boulder's lane.
func test_the_pilot_fires_on_the_cue_and_dodges_what_is_thrown() -> void:
	var auto := Link.auto_step
	Link.auto_step = false
	Link.reset(1.0)
	var d := _driver()
	var echo := FakeEcho.new()
	var pilot := DemoPilot.new()
	var road := FakeRun.new()
	echo.wait = 2.0
	d.fight(road, pilot, echo)
	check_eq(echo.fired, 0, "armour shut")
	echo.wait = 0.0
	d.fight(road, pilot, echo)
	check_eq(echo.fired, 1, "on the cue")
	echo.hurler.thrown = [{"id": 7, "type": "boulder", "lane": 1, "strike_at": Link.now + 30.0}]
	d.fight(road, pilot, echo)
	check_eq(Link.in_flight_commands().size(), 0, "not yet")
	echo.hurler.thrown = [{"id": 7, "type": "boulder", "lane": 1, "strike_at": Link.now + 2.0}]
	d.fight(road, pilot, echo)
	d.fight(road, pilot, echo)
	check_eq(Link.in_flight_commands().size(), 1, "one lane change")
	check(pilot._lane != 1, "out of its lane")
	road.free()
	pilot.free()
	d.free()
	Link.reset(0.0)
	Link.auto_step = auto


class FakeEcho:
	extends RefCounted
	var wait := 0.0
	var fired := 0
	var hurler := FakeHurler.new()

	func trigger() -> String:
		return "rover_cannon"

	func fire_in(_weapon: String) -> float:
		return wait

	func press_fire() -> void:
		fired += 1


class FakeHurler:
	extends RefCounted
	var active := true
	var thrown: Array = []
	var director: FakeHurler:
		get:
			return self

	func pending() -> Array:
		return thrown


class FakeRun:
	extends Node

	func hazards() -> Array[Dictionary]:
		return []

	func true_rover() -> RunRover:
		var rover := RunRover.new()
		rover.speed = 12.0
		return rover


## A player calls RETURN when Houston warns of the battery, and does not travel
## somewhere for a trace that sieves to nothing.
func test_the_player_returns_on_a_low_battery_and_ignores_traces() -> void:
	check(not Driver.time_to_return(10.0, 0.8), "plenty left")
	check(Driver.time_to_return(10.0, Tuning.RUN_BATTERY_LOW), "battery low")
	check(Driver.time_to_return(Driver.RUN_S, 0.8), "a full outing")
	check_eq(Driver._share({"ice": 8, "lumenite": 0.2}, {"lumenite": true}), 0.0, "a trace")
	check(Driver._share({"iron": 7, "lumenite": 1}, {"lumenite": true}) > 0.0, "a real share")


## With the base built, the canister still burns propellant, which is ice.
func test_the_player_goes_for_ice_when_the_tanks_are_short() -> void:
	var d := _driver()
	d.skip_to("earth_shipment")
	for item: Array in Driver.SHOPPING:
		GameState.buildings[item[0]] = maxi(int(item[1]), int(GameState.buildings.get(item[0], 0)))
	Economy.from_dict({"iron": 500, "lumenite": 50, "vantrium": 20})
	GameState.set_site_state("polar_rim", "available")
	GameState.propellant = 0
	check_eq(d.plan_hub(), {"do": "launch", "site": "polar_rim", "kind": "run"})
	d.free()


## Everything The Silence's readiness list asks for is on the shopping list, with
## what it stands on.
func test_the_player_buys_toward_the_readiness_list() -> void:
	var want := {}
	for item: Array in Driver.SHOPPING:
		want[item[0]] = maxi(int(item[1]), int(want.get(item[0], 0)))
	check_eq([want.get("armoury"), want.get("comms_array"), want.get("water_plant"), want.get("sensor_mast"),
			want.get("command_hab")], [3, 3, 3, 2, 3])
	var d := _driver()
	GameState.buildings = {"return_launcher": 1}
	GameState.propellant = 2
	Economy.from_dict({"iron": 500, "lumenite": 50, "vantrium": 50, "areite": 50, "solite": 50, "ice": 1})
	StoryDirector.set_flag("shipment_arrived")
	StoryDirector.set_flag("unlocked_earth_missiles")
	check_eq(d.next_shipment(), "earth_missiles", "until there are enough")
	GameState.story[Shipments.MISSILES] = Tuning.SILENCE_MISSILES_NEEDED
	check_eq(d.next_shipment(), "relay_satellite")
	StoryDirector.set_flag("relay_satellite")
	StoryDirector.set_flag("earth_missiles_delivered")
	check_eq(d.next_shipment(), "orbital_interceptor")
	GameState.story["orbital_interceptor"] = 1
	check_eq(d.next_shipment(), "laser_array")
	GameState.story["laser_array"] = 1
	check_eq(d.next_shipment(), "", "nothing left to order")
	d.free()


## Solite and areite are rich only at Ash Ridge, which a long drive has to find.
func test_the_player_drives_long_to_find_ash_ridge_then_goes_there() -> void:
	var d := _driver()
	d.skip_to("final_boss")
	for item: Array in Driver.SHOPPING:
		GameState.buildings[item[0]] = maxi(int(item[1]), int(GameState.buildings.get(item[0], 0)))
	GameState.propellant = 2
	Economy.from_dict({"iron": 500, "lumenite": 50, "vantrium": 50, "ice": 50})
	StoryDirector.set_flag("shipment_arrived")
	GameState.story[Shipments.MISSILES] = Tuning.SILENCE_MISSILES_NEEDED
	StoryDirector.set_flag("relay_satellite")
	StoryDirector.set_flag("earth_missiles_delivered")
	check(d.hunting(), "short of solite and Ash Ridge unknown")
	check(d.run_seconds() > Driver.RUN_S, "so it drives further")
	GameState.set_site_state("ash_ridge", "available")
	check(not d.hunting(), "found")
	check_eq(d.plan_hub()["site"], "ash_ridge", "the rarest thing it lacks is there")
	d.free()


## The pilot's way to the ore, written as blocks: left in the background, it
## brings the same ore home and AutoDig pays for it (#308).
func test_the_players_program_pays_when_left_in_the_background() -> void:
	var dig: RefCounted = load("res://missions/dig/DigState.gd").new(
			load("res://missions/dig/DigSite.gd").level("deep_canyon"), {})
	var ops: Array = load("res://missions/dig/DigPilot.gd").plan(dig)
	var program: Array = Driver.program_for(ops, dig.heading)
	check(program.any(func(b: Dictionary) -> bool: return b["op"] == "extract"), "it takes ore")
	AutoDig.start(program, "deep_canyon")
	var report: Dictionary = AutoDig.resolve_after_run()[0]
	check(not report["lost"], "the rover is not lost: %s" % report["reason"])
	check(not report["res"].is_empty(), "and is paid")


## One background dig once programs are unlocked, then a repeating one once the
## Workshop allows it, which the player only builds after the first has paid.
func test_the_player_owes_one_background_dig_then_a_repeating_one() -> void:
	var d := _driver()
	d.skip_to("final_boss")
	GameState.story["deposits"] = ["deep_canyon"]
	check_eq(d.auto_due(), "", "no Autonomy yet")
	GameState.buildings = {"sensor_mast": 1, "workshop": 1}
	check_eq(d.auto_due(), "autodig_single")
	check(not d._shopping().has(["workshop", 3]), "a Workshop 3 now would make the first one repeat")
	for item: Array in Driver.SHOPPING:
		if item[0] != "workshop":
			GameState.buildings[item[0]] = maxi(int(item[1]), int(GameState.buildings.get(item[0], 0)))
	check_eq(d.plan_hub(), {"do": "launch", "site": "deep_canyon", "kind": "dig"}, "a dig, to leave it there")
	d.autodig_started("deep_canyon")
	check_eq(d.auto_due(), "", "waiting for its report")
	_report(d, "deep_canyon", {"iron": 3}, {"iron": 3}, false)
	d.autodig_hub_shows(true)
	check(d._shopping().has(["workshop", 3]), "now the Workshop")
	GameState.buildings["workshop"] = 3
	check_eq(d.auto_due(), "autodig_repeat")
	d.autodig_started("deep_canyon")
	_report(d, "deep_canyon", {"iron": 2}, {"iron": 2}, true)
	d.autodig_hub_shows(true)
	check_eq(d.autodig_outstanding(), [] as Array[String])
	check_eq(d.missing, {})
	check(d.lines.any(func(l: String) -> bool: return l.begins_with("FULL autodig_repeat ok ")), "reported")
	d.free()


func test_a_background_dig_that_does_not_pay_or_show_is_missing() -> void:
	for case: Array in [
		[{"iron": 3}, {}, false, true],        # nothing reached the stores
		[{}, {}, false, true],                 # nothing brought home
		[{"iron": 3}, {"iron": 3}, true, true],  # a single dig that says it carries on
		[{"iron": 3}, {"iron": 3}, false, false],  # the hub never showed it
	]:
		var d := _driver(true)
		Economy.from_dict({})
		GameState.buildings = {"sensor_mast": 1}
		d.autodig_started("deep_canyon")
		_report(d, "deep_canyon", case[0], case[1], case[2])
		d.autodig_hub_shows(case[3])
		check_eq(d.missing.keys(), ["autodig_single"], str(case))
		d.free()


## The report as the game leaves it after a mission, with what that put in the stores.
func _report(d: Node, site: String, res: Dictionary, earned: Dictionary, running: bool) -> void:
	var before := Economy.inventory()
	Economy.earn(earned)
	d.autodig_report([{"site_id": site, "res": res, "lost": false, "reason": "", "running": running, "trips": 1}],
			before)


## A dig left running brings nothing back on the day: the shaft is not worked out.
func test_a_dig_left_running_is_not_a_dry_one() -> void:
	var d := _driver()
	d.skip_to("first_upgrade")
	GameState.story["deposits"] = ["deep_canyon"]
	StoryDirector.set_flag("lumenite_found")
	Economy.from_dict({"iron": 100, "lumenite": 2})
	GameState.results["dig"] = {"reason": "returned", "site_id": "deep_canyon", "ore": 0, "background": true}
	d.on_step("dig", "results:dig")
	check_eq(d.plan_hub()["kind"], "dig")
	d.free()


## The child stops at its first missing step (exit 2) or, once the arc is whole,
## finishes it (exit 0). Either way the opening plays and nothing errors.
func test_full_soak_plays_the_real_flow_and_names_where_it_stops() -> void:
	var out: Array = []
	var args := PackedStringArray([
		"--headless", "--fixed-fps", "60", "--path", ProjectSettings.globalize_path("res://"),
		"--", "--full", "--autoplay", "--soak",
	])
	var code := OS.execute(OS.get_executable_path(), args, out, true)
	var log_text: String = "\n".join(out)
	for bad: String in ["SCRIPT ERROR", "ERROR:", "Parse Error"]:
		check(not log_text.contains(bad), "log has no '%s'" % bad)
	for id: String in ["new_game", "launch", "landing", "base_arrival"]:
		check(log_text.contains("FULL step %s " % id), id + " reached")
	check(code == 0 or code == 2, "exit code %d" % code)
	check_eq(log_text.contains("FULL MISSING "), code == 2, "a stop is named")


## The first run ends itself at the cave: RETURN would cut it short.
func test_return_is_never_called_on_the_tutorial_run() -> void:
	var run := TutorialRun.new()
	check(not Driver.may_call_return(run), "the tutorial")
	run.tutorial = false
	check(Driver.may_call_return(run), "an ordinary run")
	run.free()


class TutorialRun:
	extends Node
	var tutorial := true

	func is_tutorial() -> bool:
		return tutorial
