extends "res://tests/TestCase.gd"
## Main flow (M6): every step in order, each mission really loads and runs a
## few frames, and the flow loops back to the title. Uses Main.skip() (= F1).

const MainScript := preload("res://Main.gd")

var _main: Node
var _steps: Array[String] = []


func before() -> void:
	_main = load("res://Main.tscn").instantiate()
	_main.step_changed.connect(func(s: String) -> void: _steps.append(s))
	tree.root.add_child(_main)


func after() -> void:
	_main.queue_free()
	await tree.process_frame
	Link.reset(0.0)
	HUD.clear()
	HUD.set_mode("")


func _frames(n: int) -> void:
	for i in n:
		await tree.process_frame


func test_full_flow_in_order_and_back_to_the_splash() -> void:
	await _frames(3)
	for i in MainScript.STEPS.size():
		await _frames(20)  # missions run their _ready and a few frames
		if MainScript.STEPS[i] == "end":
			for id in MainScript.MISSIONS:
				check_eq(GameState.results.get(id, {}).get("skipped", false), true, "%s result" % id)
		_main.skip()
		await _frames(2)
	await _frames(3)
	var want: Array[String] = MainScript.STEPS.duplicate()
	want.append("splash")
	check_eq(_steps, want, "steps")
	# The end card read every mission's result before the splash reset them.
	check(GameState.results.is_empty(), "splash resets results for the next run")
	check_eq(HUD.visible, false, "HUD hidden on the splash")


func test_cards_have_story_lines() -> void:
	for id: String in ["after_launch", "after_run", "after_mining", "end"]:
		check(StoryCards.lines(id).size() >= 1, "%s has lines" % id)
		check(StoryCards.lines(id).size() <= 3, "%s has at most 3 lines" % id)


func test_stats_text() -> void:
	check_eq(StoryCard.stats_text({"time": 62.25, "hits": 1, "ore": 3}), "TIME 1:02.2 · HITS 1 · ORE 3", "full")
	check_eq(StoryCard.stats_text({"skipped": true}), "SKIPPED", "skipped")
	check_eq(StoryCard.stats_text({}), "", "empty")


func test_new_game_goes_to_the_pad_and_load_goes_to_the_hub() -> void:
	await _frames(3)
	check_eq(_main.step, "splash", "starts on the splash")
	_main._screen.start_new_game()
	await _frames(3)
	check_eq(_main.step, "launch", "New Game goes straight to the launch pad")
	_main.queue_free()
	await tree.process_frame
	Economy.earn({"iron": 5})
	SaveGame.autosave()
	Economy.reset()
	_main = load("res://Main.tscn").instantiate()
	tree.root.add_child(_main)
	await _frames(3)
	check(_main._screen.start_load(), "Load works with a save")
	await _frames(3)
	check_eq(_main.step, "globe", "Load goes to the hub")
	check_eq(Economy.amount("iron"), 5, "with the saved inventory")
	DirAccess.remove_absolute(SaveGame.path(SaveGame.AUTO_SLOT))
	Economy.reset()
