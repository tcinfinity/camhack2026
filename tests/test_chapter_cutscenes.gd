extends "res://tests/TestCase.gd"
## Review #173 finding 7: a chapter's cutscene plays once, when the hub opens
## after the chapter has started; never in --demo or --autoplay.

var _main: Node
var _demo := false


func before() -> void:
	_demo = GameState.demo_mode
	GameState.demo_mode = false
	SaveGame.new_game()
	_main = load("res://Main.tscn").instantiate()
	tree.root.add_child(_main)


## The runner does not await this, so nothing here may: each test that opens a
## cutscene ends it itself (_done).
func after() -> void:
	_main.free()
	tree.paused = false
	GameState.demo_mode = _demo
	SaveGame.new_game()
	Link.reset(0.0)
	HUD.clear()
	HUD.set_mode("")


func _frames(n: int) -> void:
	for i in n:
		await tree.process_frame


## Ends whatever is up and lets it leave the tree.
func _done() -> void:
	Cutscene.skip_all()
	await _frames(3)


func _players() -> Array:
	return tree.root.get_children().filter(func(n: Node) -> bool:
		return n is CutscenePlayer and not n.is_queued_for_deletion())


func _playing() -> String:
	var players := _players()
	return "" if players.is_empty() else players[0].id


func _reach_chapter_3() -> void:
	for flag: String in ["landed", "surface_run_done"]:
		StoryDirector.set_flag(flag)
	GameState.story["distance_m"] = 6000.0


func test_the_story_lists_the_cutscenes_still_to_show() -> void:
	check_eq(StoryDirector.unseen_cutscenes(), [], "chapter 1 has none")
	_reach_chapter_3()
	StoryDirector.on_event("landed")
	check_eq(GameState.chapter, 3)
	check_eq(StoryDirector.unseen_cutscenes(), ["first_solkin", "first_echo"], "in order")
	GameState.story["seen_cutscene_first_solkin"] = true
	check_eq(StoryDirector.unseen_cutscenes(), ["first_echo"])
	GameState.chapter = 5
	check_eq(StoryDirector.unseen_cutscenes(), ["first_echo"], "a chapter with no file yet is skipped")


func test_the_hub_plays_each_once() -> void:
	_reach_chapter_3()
	_main._go("globe")
	await _frames(3)
	check_eq(_playing(), "first_solkin")
	Debug.skip_mission.emit()  # F1 skips the cutscene, not the hub under it
	await _frames(3)
	check_eq(_main.step, "globe", "still at the hub")
	check_eq(_playing(), "first_echo", "the next one follows")
	Debug.skip_mission.emit()
	await _frames(3)
	check_eq(_playing(), "")
	check(not tree.paused, "the game runs again")
	_main._go("globe")
	await _frames(3)
	check_eq(_playing(), "", "seen once is enough")
	await _done()


func test_a_cutscene_does_not_outlive_the_flow() -> void:
	_reach_chapter_3()
	_main._go("globe")
	await _frames(3)
	check(tree.paused, "paused under it")
	_main.free()
	check(not tree.paused, "and running again once the flow is gone")
	await _frames(3)
	check_eq(_playing(), "")
	_main = Node.new()  # for after()
	tree.root.add_child(_main)


func test_never_in_the_demo() -> void:
	_reach_chapter_3()
	GameState.demo_mode = true
	_main._go("globe")
	await _frames(3)
	check_eq(_playing(), "")
	await _done()
