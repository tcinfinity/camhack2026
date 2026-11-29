extends "res://tests/TestCase.gd"
## CB-005: continuing a saved game opens the hub on a short "previously" card.

var _main: Node
var _demo := false
var _saved := {}


func before() -> void:
	_demo = GameState.demo_mode
	_saved = SaveGame.snapshot()
	GameState.demo_mode = false
	SaveGame.new_game()


## The runner does not await this, so nothing here waits a frame.
func after() -> void:
	if _main != null:
		_main.free()
		_main = null
	tree.paused = false
	GameState.demo_mode = _demo
	SaveGame.restore(_saved)
	Link.reset(0.0)
	HUD.clear()
	HUD.set_mode("")


func _frames(n: int) -> void:
	for i in n:
		await tree.process_frame


func _continue() -> void:
	_main = load("res://Main.tscn").instantiate()
	tree.root.add_child(_main)
	await _frames(3)
	_main._screen.continue_game.emit()
	await _frames(5)


func _recap_up() -> bool:
	return tree.root.get_node_or_null("Cutscene_recap") != null


func _end_cutscenes() -> void:
	Cutscene.skip_all()
	await _frames(3)


func test_every_chapter_has_its_words() -> void:
	for c: Dictionary in StoryDirector.chapters():
		GameState.chapter = int(c["n"])
		var line := StoryDirector.recap_line()
		check(line != "" and RadioLines.text(line) != line, "chapter %d" % c["n"])


func test_a_seen_beat_moves_the_words_on() -> void:
	GameState.chapter = 3
	check_eq(StoryDirector.recap_line(), "recap_3")
	GameState.story["seen_cutscene_solkin_plea"] = true
	check_eq(StoryDirector.recap_line(), "recap_plea")
	GameState.chapter = 7
	GameState.story["seen_cutscene_epilogue"] = true
	check_eq(StoryDirector.recap_line(), "recap_done")


func test_the_card_says_where_we_were_and_what_is_next() -> void:
	StoryDirector.on_event("landed")
	var s := CutsceneScript.load_id("recap")
	check(s.data.get("skippable", false), "skippable")
	check(s.duration <= 12.0, "short")
	check_eq(s.data["card"]["lines"], [RadioLines.text("recap_1"), StoryDirector.next_goal()])
	check_eq(s.data["radio"][0]["line"], "recap_1", "and Houston says it")


func test_a_continued_game_opens_on_the_recap_once() -> void:
	StoryDirector.on_event("landed")
	await _continue()
	check_eq(_main.step, "globe")
	check(_recap_up(), "the recap is over the hub")
	await _end_cutscenes()
	_main._go("globe")
	await _frames(3)
	check(not _recap_up(), "not on later visits")
	await _end_cutscenes()


func test_no_recap_in_the_demo() -> void:
	GameState.demo_mode = true
	await _continue()
	check(not _recap_up(), "never in --demo")
	await _end_cutscenes()
