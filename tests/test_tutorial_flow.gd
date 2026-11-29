extends "res://tests/TestCase.gd"
## CB-005 §2-3: the first surface run is the tutorial, autoplay does not cut it
## short, and its results lead on to the first dig.

const RunTutorialScript := preload("res://missions/run/RunTutorial.gd")


class Stub:
	extends Mission
	var tutorial := false

	func is_tutorial() -> bool:
		return tutorial


var _main: Node
var _demo := false


func before() -> void:
	_demo = GameState.demo_mode
	GameState.demo_mode = false
	SaveGame.new_game()
	_main = load("res://Main.tscn").instantiate()
	tree.root.add_child(_main)


func after() -> void:
	_main.queue_free()
	await tree.process_frame
	GameState.demo_mode = _demo
	SaveGame.new_game()
	RunState.active = false
	Link.reset(0.0)
	HUD.clear()
	HUD.set_mode("")


func _frames(n: int) -> void:
	for i in n:
		await tree.process_frame


func _start_run() -> void:
	await _frames(3)
	_main._go("loadout")
	await _frames(3)
	_main._screen.launch.emit("deep_canyon", "run")
	await _frames(5)


func test_the_tutorial_is_for_the_first_surface_run_only() -> void:
	check(RunTutorialScript.wanted({}), "a new game")
	check(not RunTutorialScript.wanted({"surface_runs": 1}), "after a run")
	check(not RunTutorialScript.wanted({"deposits": ["deep_canyon"]}), "an old save with a run")


func test_the_first_run_is_marked_as_the_tutorial() -> void:
	await _start_run()
	check_eq(_main.step, "run", "on the run")
	check(_main._mission.get_meta("tutorial", false), "first run")
	_main._go("globe")
	_main._mission.queue_free()
	_main._mission = null
	GameState.story["surface_runs"] = 1
	await _start_run()
	check(not _main._mission.get_meta("tutorial", false), "second run")


func test_the_tutorial_run_leads_on_to_the_first_dig() -> void:
	await _start_run()
	_main._mission.finish({"tutorial": true, "kind": "prospect", "reason": "returned"})
	await _frames(5)
	check_eq(_main.step, "results:run", "its results first")
	_main.skip()
	await _frames(5)
	check_eq(_main.step, "loadout", "then fitting out")
	check_eq(_main._screen.kind, "dig", "for the dig")


func test_an_ordinary_run_still_goes_back_to_the_hub() -> void:
	await _start_run()
	_main._mission.finish({"kind": "prospect", "reason": "returned"})
	await _frames(5)
	_main.skip()
	await _frames(5)
	check_eq(_main.step, "globe", "the hub")


func test_autoplay_does_not_cut_the_tutorial_short() -> void:
	await _frames(3)
	var stub := Stub.new()
	var finished := [false]
	stub.finished.connect(func(_r: Dictionary) -> void: finished[0] = true)
	RunState.begin("prospect", "deep_canyon", 8)
	_main._autoplay = true
	_main._mission = stub
	_main.step = "run"
	stub.tutorial = true
	_main._mission_t = 0.0
	_main._end_long_demo_run(Tuning.PROSPECT_DEMO_END_S + 1.0)
	check(not finished[0], "the tutorial ends itself")
	stub.tutorial = false
	_main._end_long_demo_run(Tuning.PROSPECT_DEMO_END_S + 1.0)
	check(finished[0], "another long run is still ended")
	_main._mission = null
	_main._autoplay = false
	_main.step = ""
	stub.free()
