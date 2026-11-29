extends "res://tests/TestCase.gd"
## The "Rover lost" page: every run or dig that did not come back shows the wreck,
## what was lost and what was kept, and one CONTINUE.

const DT := 1.0 / 30.0

var _screen: ResultsScreen
var _mission: Node
var _main: Node
var _result := {}
var _dones := [0]


func before() -> void:
	SaveGame.new_game()
	Link.auto_step = false
	GameState.demo_mode = false
	_dones = [0]
	_result = {}


func after() -> void:
	if _screen != null:
		_screen.free()
	if _mission != null:
		_mission.free()
	if _main != null:
		_main.free()
	RunState.active = false
	HUD.clear()
	HUD.set_mode("")
	Link.reset(0.0)
	Link.auto_step = true
	GameState.camera_tier = 1
	SaveGame.new_game()


func _open(result: Dictionary) -> void:
	_screen = load("res://scenes/Results.tscn").instantiate()
	_screen.result = result
	_screen.done.connect(func() -> void: _dones[0] += 1)
	tree.root.add_child(_screen)
	_screen.set_process(false)  # the test is the clock


func _lost(reason := "destroyed", craft_lost := true, banked := 20) -> Dictionary:
	return {"reason": reason, "site_id": "deep_canyon", "kind": "prospect", "distance": 820.0,
			"banked": banked, "lost": 7, "salvaged": 0, "craft_lost": craft_lost}


func _words() -> String:
	var parts := PackedStringArray()
	for l: Label in _screen.find_children("*", "Label", true, false):
		parts.append(l.text)
	return "\n".join(parts)


func _check_says(parts: Array) -> void:
	for part: String in parts:
		check(part in _words(), "%s in:\n%s" % [part, _words()])


func _check_wreck_page() -> void:
	check(_screen.wreck != null, "the wreck")
	check(_screen.sequence == null and _screen.scene == null, "not the Back safe page")
	check_eq(_screen.stage(), "wreck", "one stage")
	for old: String in ["Back safe", "Sieving", "Separating", "sieve", "per 10"]:
		check(old not in _words(), "nothing of the old layout: %s" % old)
	check_eq(_screen.find_children("*", "Button", true, false).size(), 1, "one button")
	check(_screen.button("continue").text.begins_with("CONTINUE"), "which continues")


func test_a_destroyed_rover_says_what_was_lost_and_what_was_kept() -> void:
	_open(_lost())
	_check_wreck_page()
	_check_says(["ROVER LOST", "LOST", "7 unbanked units", "chassis and paid modules",
			"KEPT", "20 units banked", "+12", "+4", "+3"])
	check_eq(Economy.amount("iron"), 12, "what was banked is still earned")


func test_nothing_banked_is_said() -> void:
	_open(_lost("destroyed", true, 0))
	_check_says(["Nothing was banked"])
	check_eq(Economy.amount("iron"), 0, "nothing earned")


func test_a_flat_dig_bot_is_lost_but_not_mangled() -> void:
	_open({"reason": "battery", "site_id": "deep_canyon", "kind": "dig", "banked": 3, "lost": 2})
	_check_wreck_page()
	check(not _screen.wreck.mangled, "intact")
	_check_says(["ROVER LOST", "Battery empty", "chassis and paid modules"])


func test_a_held_space_does_not_dismiss_it_at_once() -> void:
	_open(_lost())
	_screen.button("continue").pressed.emit()
	check_eq(_dones[0], 0, "too soon")
	_screen.advance(Tuning.LOST_PRESS_GUARD_S + 0.01)
	_screen.button("continue").pressed.emit()
	_screen.button("continue").pressed.emit()
	check_eq(_dones[0], 1, "done once")


func test_f1_goes_straight_on() -> void:
	_open(_lost())
	_screen.proceed()
	check_eq(_dones[0], 1, "done")


func test_a_rover_that_came_home_is_not_shown_wrecked() -> void:
	var result := _lost("returned", false)
	result["salvaged"] = 4
	_open(result)
	check(_screen.wreck == null and _screen.scene != null, "Back safe")


# --- every way a run or a dig ends ----------------------------------------------

func _start(path: String, kind: String) -> void:
	RunState.begin(kind, "plains_of_dust", 8)
	_mission = load(path).instantiate()
	_mission.finished.connect(func(r: Dictionary) -> void: _result = r)
	tree.root.add_child(_mission)
	RunState.scoop(3)


func _until_finished(limit: float) -> void:
	var t := 0.0
	while _result.is_empty() and t < limit:
		Link.advance(DT)
		_mission._physics_process(DT)
		_mission._process(DT)
		t += DT
	check(not _result.is_empty(), "the mission ended")


func test_a_run_that_wrecks_the_rover_ends_on_the_wreck() -> void:
	_start("res://missions/run/Run.tscn", "prospect")
	while not _mission.true_rover().wrecked:
		_mission.true_rover().damage()
	_until_finished(20.0)
	_open(_result)
	_check_wreck_page()
	check(_screen.wreck.mangled, "mangled")
	_check_says(["ROVER LOST", "3 unbanked units"])


func test_a_run_that_runs_flat_ends_on_the_dark_rover() -> void:
	_start("res://missions/run/Run.tscn", "prospect")
	_mission.true_rover().battery = 0.2
	_until_finished(30.0)
	_open(_result)
	_check_wreck_page()
	check(not _screen.wreck.mangled, "intact")
	_check_says(["BATTERY EMPTY"])


func _lose_the_dig(lost_reason: String) -> void:
	_start("res://missions/dig/Dig.tscn", "dig")
	_mission.world().lost = true
	_mission.world().lost_reason = lost_reason
	_until_finished(30.0)
	_open(_result)
	_check_wreck_page()
	_check_says(["ROVER LOST"])


func test_a_dig_lost_to_magma_ends_on_the_wreck() -> void:
	_lose_the_dig("magma")
	check(_screen.wreck.mangled, "mangled")


func test_a_dig_that_runs_flat_ends_on_the_dark_rover() -> void:
	_lose_the_dig("battery")
	check(not _screen.wreck.mangled, "intact")


## Main's flow: the result goes to results:<kind>, whatever the reason.
func test_the_flow_takes_a_wrecked_run_to_the_wreck() -> void:
	_main = load("res://Main.tscn").instantiate()
	tree.root.add_child(_main)
	for i in 3:
		await tree.process_frame
	for i in 6:
		if _main.step == "globe":
			break
		for j in 20:
			await tree.process_frame
		_main.skip()
		for j in 3:
			await tree.process_frame
	_main._screen.select("deep_canyon")
	_main._screen.confirm("run")
	for i in 3:
		await tree.process_frame
	_main._screen.confirm()
	for i in 20:
		await tree.process_frame
	var result := RunState.finish("destroyed")
	result["craft_lost"] = true
	_main._mission.finish(result)
	for i in 3:
		await tree.process_frame
	check_eq(_main.step, "results:run", "the results step")
	check(_main._screen is ResultsScreen and _main._screen.wreck != null, "on the wreck")
