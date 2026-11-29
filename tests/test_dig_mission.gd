extends "res://tests/TestCase.gd"
## The layered dig mission end to end, headless (CB-005 §5): commands through Link,
## the clock stepped by hand, and what Earth is shown.

const SCENE := "res://missions/dig/Dig.tscn"
const DT := 1.0 / 30.0

var mission: Node
var results: Array = []
var states: Array = []
var _snap := {}


func before() -> void:
	_snap = SaveGame.snapshot()
	Link.auto_step = false
	GameState.reset()
	GameState.story = {}
	GameState.buildings = {}
	for site: String in GameState.sites:
		GameState.sites[site].erase("dig")
	Loadout.from_dict({})
	results = []
	_open()


func after() -> void:
	mission.free()
	if RunState.active:
		RunState.finish("returned")
	HUD.clear()
	HUD.set_mode("")
	Link.reset(0.0)
	Link.auto_step = true
	GameState.demo_mode = false
	SaveGame.restore(_snap)


func _open() -> void:
	states = []
	mission = load(SCENE).instantiate()
	mission.finished.connect(func(r: Dictionary) -> void: results.append(r))
	mission.dig_hud_changed.connect(func(s: Dictionary) -> void: states.append(s))
	tree.root.add_child(mission)


func _reopen(buildings: Dictionary) -> void:
	mission.free()
	RunState.finish("returned")
	GameState.buildings = buildings
	_open()


func _run(seconds: float) -> void:
	for i in roundi(seconds / DT):
		if not results.is_empty():
			return
		Link.advance(DT)
		mission._physics_process(DT)
		mission._process(DT)


func _until(done: Callable, limit: float) -> float:
	var t := 0.0
	while t < limit and not done.call():
		_run(0.5)
		t += 0.5
	return t


func test_a_command_moves_the_rover_only_once_it_has_arrived() -> void:
	var w: DigState = mission.world()
	mission.send("east")
	check_eq(Link.command_states()[0]["state"], "sent")
	_run(Tuning.DIG_DELAY - 0.5)
	check_eq(w.rover_cell, w.shaft, "still parked while it is in flight")
	check_eq(mission.view().path, [w.shaft, w.shaft + Vector2i.RIGHT] as Array[Vector2i], "previewed")
	_run(2.0)
	check_eq(w.rover_cell, w.shaft + Vector2i.RIGHT)
	check_eq(mission.view().survey["rover"], w.rover_cell, "and Earth is shown it")
	check(Link.command_states().is_empty() or Link.command_states()[0]["state"] != "sent")


func test_commands_that_arrive_together_are_done_in_turn() -> void:
	var w: DigState = mission.world()
	for i in 3:
		mission.send("east")
	_run(Tuning.DIG_DELAY + Tuning.DIG_MOVE_S * 3.0 + 1.0)
	check_eq(w.rover_cell, w.shaft + Vector2i(3, 0))


func test_abort_drops_what_is_waiting_and_retreat_comes_home() -> void:
	var w: DigState = mission.world()
	for i in 4:
		mission.send("east")
	_run(Tuning.DIG_DELAY + Tuning.DIG_MOVE_S * 6.0)
	mission.send("retreat")
	_until(func() -> bool: return not results.is_empty(), 60.0)
	check(w.at_shaft(), "home")
	check_eq(results.size(), 1)
	check_eq(results[0]["reason"], "returned")


func test_lifting_to_the_surface_ends_the_dig_with_what_was_banked() -> void:
	_run(1.0)
	check(results.is_empty(), "sitting at the shaft is not the end")
	var w: DigState = mission.world()
	mission._autoplay_t = 0.0  # what --autoplay sends: the pilot's commands
	_until(func() -> bool: return not results.is_empty(), 200.0)
	check_eq(results.size(), 1)
	if results.size() != 1:
		return
	var r: Dictionary = results[0]
	check_eq(r["reason"], "returned")
	check_eq(r["kind"], "dig")
	check(r["resources"].get("lumenite", 0) > 0, "the tutorial cave's seam: %s" % r["resources"])
	check_eq(r["ore"], mission.get_true_state()["banked"])
	check_eq(r["background"], false)
	check_eq(w.layer, 0)
	check(GameState.story.get("lumenite_found", false), "the discovery")
	check(not RunState.active, "the run is closed")


func test_a_locked_layer_is_refused_on_earth_with_its_requirement() -> void:
	mission.send("lift", 3)
	check_eq(Link.in_flight_commands().size(), 0, "nothing sent")
	check_eq(mission.view().news_head, "LIFT REFUSED")


func test_nothing_reaches_the_rover_below_the_radio_shadow() -> void:
	var w: DigState = mission.world()
	w.layer = 4
	mission.send("east")
	_run(Tuning.DIG_DELAY + 1.0)
	check_eq(w.rover_cell, w.shaft, "it did not hear")
	check_eq(mission.get_true_state()["missed"], 1, "and Earth is told")


func test_an_idle_rover_below_the_shadow_is_lost() -> void:
	mission.world().layer = 4
	_until(func() -> bool: return not results.is_empty(), Tuning.DIG_STRANDED_S + 10.0)
	check_eq(results.size(), 1)
	if results.size() == 1:
		check_eq(results[0]["reason"], "destroyed")


func test_programs_are_locked_until_the_base_has_autonomy() -> void:
	mission.upload([{"op": "forward"}], "P1")
	check_eq(Link.in_flight_commands().size(), 0)
	mission.controls().set_mode("program")
	check_eq(mission.controls().mode, "manual", "the tab stays shut")
	_reopen({"sensor_mast": 1})
	mission.controls().set_mode("program")
	check_eq(mission.controls().mode, "program")
	mission.upload([{"op": "forward", "n": 2}, {"op": "go_to_shaft"}], "P1")
	_until(func() -> bool: return not results.is_empty(), 60.0)
	check_eq(results.size(), 1, "the program ends the dig at the shaft")
	check_eq(results[0]["reason"], "returned")


func test_simulate_previews_without_revealing_or_moving() -> void:
	var known: int = mission.view().survey["tiles"].size()
	mission.editor().set_program([{"op": "forward", "n": 9}])
	mission.simulate()
	var path: Array = mission.view().path
	check(path.size() > 1, "a preview path")
	for cell: Vector2i in path:
		check(mission.view().survey["tiles"].has(cell), "only known tiles: %s" % cell)
	check_eq(mission.view().survey["tiles"].size(), known)
	check_eq(mission.world().rover_cell, mission.world().shaft)
	check_eq(Link.in_flight_commands().size(), 0, "nothing sent")


func test_the_hud_is_given_the_contract_dictionary() -> void:
	_run(0.5)
	check(not states.is_empty(), "emitted")
	var s: Dictionary = states[-1]
	for key: String in ["site_title", "layer", "layers", "shadow_m", "mode", "program_locked", "battery",
			"cargo", "cargo_max", "drill_tier", "counts"]:
		check(s.has(key), key)
	check_eq(s["layer"], 1)
	check_eq(s["shadow_m"], Tuning.RADIO_SHADOW_DEPTH)
	check_eq(s["mode"], "manual")
	check_eq(s["program_locked"], true)
	check_eq(s["layers"].size(), 5)
	var third: Dictionary = s["layers"][2]
	check_eq([third["id"], third["locked"], third["reason"], third["depth_m"]], [3, true, "Needs Drill Mk II", [40.0, 60.0]])
	check(s["layers"][0]["explored"] > 0.0 and s["layers"][0]["explored"] < 1.0)
	var count := states.size()
	_run(0.5)
	check_eq(states.size(), count, "only when something changes")


func test_leaving_the_dig_early_closes_the_run() -> void:
	check(RunState.active, "a dig is in progress")
	mission.free()
	check(not RunState.active, "closed")
	_open()


func test_the_first_lumenite_seen_is_a_discovery_once() -> void:
	mission._show_news({"minerals": {"iron": 2}})
	check(not GameState.story.get("lumenite_found", false), "iron is no news")
	mission._show_news({"minerals": {"lumenite": 2}})
	check(GameState.story.get("lumenite_found", false), "flagged for the base")
	check_eq(mission.view().discovery, "lumenite", "highlighted")
	mission.view().discovery = ""
	mission._show_news({"minerals": {"lumenite": 4}})
	check_eq(mission.view().discovery, "", "only the first time")


## AutoDig is another worker's: the button takes the program there if it exists.
func test_a_program_can_be_left_running_in_the_background() -> void:
	_reopen({"sensor_mast": 1})
	mission.leave_running()
	check(results.is_empty(), "nothing uploaded yet")
	mission.upload([{"op": "wait"}], "P1")
	mission.leave_running()
	if ResourceLoader.exists("res://missions/dig/AutoDig.gd"):
		check_eq(results.size(), 1, "the dig is left")
		check_eq(results[0]["background"], true)
		check(load("res://missions/dig/AutoDig.gd").status("deep_canyon")["running"])
		load("res://missions/dig/AutoDig.gd").stop("deep_canyon")
	else:
		check(results.is_empty(), "nowhere to leave it")
