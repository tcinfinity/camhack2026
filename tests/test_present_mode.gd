extends "res://tests/TestCase.gd"
## --present, the live pitch: New Game, five sections and an end card, Tab skips from
## anywhere, Shift+Tab goes back, nothing dead-ends and no save is touched.

const PresentMode := preload("res://scenes/PresentMode.gd")

var _mode: Node
var _demo := false
var _saved := {}
var _seen: Array[String] = []


func before() -> void:
	_demo = GameState.demo_mode
	_saved = SaveGame.snapshot()
	GameState.demo_mode = true
	_seen = []
	_mode = PresentMode.new()
	_mode.section_changed.connect(func(id: String) -> void: _seen.append(id))
	tree.root.add_child(_mode)


func after() -> void:
	_mode.free()
	tree.paused = false
	SaveGame.restore(_saved)
	GameState.reset()
	GameState.demo_mode = _demo
	Link.reset(0.0)
	HUD.clear()
	HUD.set_mode("")


func _frames(n := 6) -> void:
	for i in n:
		await tree.process_frame


func _tab(shift := false) -> void:
	var key := InputEventKey.new()
	key.keycode = KEY_TAB
	key.physical_keycode = KEY_TAB
	key.shift_pressed = shift
	key.pressed = true
	tree.root.push_input(key)
	await _frames()


## SPACE on the splash's New Game, which leads to the launch pad.
func _new_game() -> void:
	await _frames()
	var key := InputEventKey.new()
	key.keycode = KEY_SPACE
	key.physical_keycode = KEY_SPACE
	for down: bool in [true, false]:
		key = key.duplicate()
		key.pressed = down
		tree.root.push_input(key)
	await _frames()


## Past the section's title card, if it has one.
func _into() -> void:
	if _mode.on_title():
		await _tab()


func test_present_is_a_demo_that_never_touches_the_players_saves() -> void:
	check(SaveGame.uses_scratch(false, PackedStringArray(["--present"])), "scratch saves")


func test_it_opens_on_new_game_and_then_the_rocket_on_the_pad() -> void:
	await _frames()
	check_eq(_mode.section(), "splash", "the title screen first")
	check(_mode.screen() is Splash and _mode.mission() == null, "New Game waits for the presenter")
	await _new_game()
	check_eq(_mode.section(), "launch")
	check_eq(_mode.mission().scene_file_path, "res://missions/launch/Launch.tscn")
	check(not _mode.mission().has_meta("demo_cut"), "the whole launch, from the pad")


func test_every_section_is_reached_and_tab_skips_mid_mission() -> void:
	await _frames(20)
	await _tab()
	check_eq(_mode.section(), "launch", "Tab skips the splash too")
	for id: String in ["run", "chase", "home", "silence", "end"]:
		await _into()
		await _frames(20)  # mid-mission
		var mission: Mission = _mode.mission()
		var results: Array[Dictionary] = []
		if mission != null:
			mission.finished.connect(func(r: Dictionary) -> void: results.append(r))
		await _tab()
		check_eq(_mode.section(), id, "next section")
		if mission != null:
			check_eq(results, [{"skipped": true}] as Array[Dictionary], "ended cleanly before " + id)
		check(not tree.paused, "not left paused at " + id)
	check_eq(_seen, ["splash", "launch", "run", "chase", "home", "silence", "end"] as Array[String])
	await _tab()
	check_eq(_mode.section(), "end", "the end card stays")


func test_title_cards_lead_into_their_missions() -> void:
	await _new_game()
	await _tab()
	check(_mode.on_title() and _mode.mission() == null, "a card first")
	await _tab()
	check_eq(_mode.mission().scene_file_path, "res://missions/run/Run.tscn")


func test_shift_tab_goes_back_one_section() -> void:
	await _new_game()
	await _tab()
	await _into()
	await _tab()
	check_eq(_mode.section(), "chase")
	await _tab(true)
	check_eq(_mode.section(), "run")
	await _tab(true)
	check_eq(_mode.section(), "launch")
	await _tab(true)
	check_eq(_mode.section(), "splash")
	await _tab(true)
	check_eq(_mode.section(), "splash", "the first section restarts")


func test_tab_works_through_a_teach_pause_and_f1_skips_too() -> void:
	await _new_game()
	await _frames(20)
	HUD.teach("", "held")
	check(tree.paused, "paused by the beat")
	await _tab()
	check_eq(_mode.section(), "run")
	check(not tree.paused and not HUD.is_teaching(), "the beat is gone")
	Debug.skip()  # what F1 and Shift+Enter send
	await _frames()
	check(_mode.mission() != null, "past the card")


func test_a_lost_mission_moves_on_and_the_haul_is_still_sieved() -> void:
	await _new_game()
	await _tab()
	await _into()
	_mode.mission().finish({"kind": "prospect", "reason": "destroyed", "banked": 0, "site_id": "deep_canyon"})
	await _frames()
	check_eq(_mode.section(), "chase", "no retry screen, no dead end")
	await _into()
	_mode.mission().finish({"kind": "chase", "reason": "caught"})
	await _frames()
	check_eq(_mode.section(), "home")
	var iron := Economy.amount("iron")
	await _into()
	check(_mode.screen() is ResultsScreen, "the Back safe page")
	check(Economy.amount("iron") > iron, "ore counted into the store")
