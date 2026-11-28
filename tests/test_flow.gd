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


func test_full_flow_in_order_and_back_to_title() -> void:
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
	want.append("title")
	check_eq(_steps, want, "steps")
	# The end card read every mission's result before the title reset them.
	check(GameState.results.is_empty(), "title resets results for the next run")
	check_eq(HUD.visible, false, "HUD hidden on the title")


func test_cards_have_story_lines() -> void:
	for id: String in ["after_launch", "after_run", "after_mining", "end"]:
		check(StoryCards.lines(id).size() >= 1, "%s has lines" % id)
		check(StoryCards.lines(id).size() <= 3, "%s has at most 3 lines" % id)


func test_stats_text() -> void:
	check_eq(StoryCard.stats_text({"time": 62.25, "hits": 1, "ore": 3}), "TIME 1:02.2 · HITS 1 · ORE 3", "full")
	check_eq(StoryCard.stats_text({"skipped": true}), "SKIPPED", "skipped")
	check_eq(StoryCard.stats_text({}), "", "empty")
