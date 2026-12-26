extends "res://tests/TestCase.gd"
## CB-003 hub integration step 1: a finished run or dig moves shipments,
## construction and the story on, exactly once (WS-1).

var _main: Node
var _demo := false
var _saved := {}
var _slot := 1


func before() -> void:
	_demo = GameState.demo_mode
	_saved = SaveGame.snapshot()
	_slot = SaveGame.current_slot
	GameState.demo_mode = false
	SaveGame.new_game()
	_main = load("res://Main.tscn").instantiate()
	tree.root.add_child(_main)


## No await here: the runner does not wait for after().
func after() -> void:
	_main.free()
	GameState.demo_mode = _demo
	SaveGame.restore(_saved)
	if SaveGame.current_slot != _slot:   # New Game took the first empty one
		SaveGame.delete_slot(SaveGame.current_slot)
		SaveGame.current_slot = _slot
	Link.reset(0.0)
	HUD.clear()
	HUD.set_mode("")


func _frames(n: int) -> void:
	for i in n:
		await tree.process_frame


## Splash -> ... -> the hub, by F1.
func _to_hub() -> void:
	await _frames(3)
	for i in 6:
		if _main.step == "globe":
			return
		await _frames(20)
		_main.skip()
		await _frames(3)
	check_eq(_main.step, "globe", "reached the hub")


func _launch(kind: String) -> void:
	GameState.story["deposits"] = ["deep_canyon"]
	_main._screen.select("deep_canyon")
	_main._screen.confirm(kind)
	await _frames(3)
	_main._screen.confirm()
	await _frames(20)


## A canister on its first leg and a Workshop two runs from done.
func _queue_work() -> void:
	Shipments.from_dict({"in_transit": [{"id": 1, "recipe": "funding", "batches": 1, "done": 0,
			"runs": [2, 1, 2], "doomed": false}]})
	GameState.story[Buildings.PENDING] = {"workshop": {"tier": 1, "runs_left": 2}}


func _runs_left() -> Array:
	return [Shipments.in_transit()[0]["runs_left"], Buildings.pending()[0]["runs_left"]]


func _finish(result: Dictionary) -> void:
	_main._mission.finish(result)
	await _frames(3)


func test_the_hub_counts_as_landed() -> void:
	await _to_hub()
	check(StoryDirector.flag("landed"))
	check_eq(StoryDirector.next_goal(), "NEXT: drive a surface run")


func test_a_finished_run_moves_everything_on_once() -> void:
	await _to_hub()
	await _launch("run")
	_queue_work()
	RunState.add_distance(400.0)
	await _finish(RunState.finish("returned"))
	check_eq(_runs_left(), [1, 1], "one run, once")
	check(StoryDirector.flag("run_finished"))
	check_eq(GameState.chapter, 2, "a surface run starts chapter 2")
	check(float(GameState.story.get("distance_m", 0.0)) >= 400.0, "the distance is counted")


func test_a_lost_rover_is_still_a_finished_run() -> void:
	await _to_hub()
	await _launch("run")
	_queue_work()
	await _finish(RunState.finish("destroyed"))
	check_eq(_runs_left(), [1, 1])


func test_a_finished_dig_moves_everything_on_once() -> void:
	await _to_hub()
	await _launch("dig")
	_queue_work()
	await _finish(RunState.finish("returned"))
	check_eq(_runs_left(), [1, 1])


func test_a_skipped_run_changes_nothing() -> void:
	await _to_hub()
	await _launch("run")
	_queue_work()
	_main.skip()
	await _frames(3)
	check_eq(_runs_left(), [2, 2])
	check(not StoryDirector.flag("run_finished"))


func test_the_demo_does_not_advance() -> void:
	await _to_hub()
	GameState.demo_mode = true
	await _launch("run")
	_queue_work()
	await _finish(RunState.finish("returned"))
	check_eq(_runs_left(), [2, 2])
