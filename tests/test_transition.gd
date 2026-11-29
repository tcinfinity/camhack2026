extends "res://tests/TestCase.gd"
## CB-005: the scene-change wipe (fx/Transition) and Main's use of it. The
## clock is advanced by hand, so nothing here depends on the frame rate.

const TransitionScript := preload("res://fx/Transition.gd")

var _t: CanvasLayer
var _swaps: Array[String] = []
var _main: Node
var _demo := false
var _saved := {}


func before() -> void:
	_demo = GameState.demo_mode
	_saved = SaveGame.snapshot()
	GameState.demo_mode = false
	SaveGame.new_game()
	_t = TransitionScript.new()
	tree.root.add_child(_t)
	_t.set_process(false)
	_t.instant = false


## No await here: the runner does not wait for after().
func after() -> void:
	_t.free()
	if _main != null:
		_main.free()
		_main = null
	tree.paused = false
	GameState.demo_mode = _demo
	GameState.results = {}
	SaveGame.restore(_saved)
	Link.reset(0.0)
	HUD.clear()
	HUD.set_mode("")


func _swap(name: String) -> Callable:
	return func() -> void: _swaps.append(name)


func test_the_swap_waits_for_black_then_the_screen_clears() -> void:
	_t.play(_swap("a"))
	check(_t.visible and _t.is_covering(), "strips coming in")
	_t.advance(TransitionScript.COVER_S * 0.5)
	check_eq(_swaps, [] as Array[String], "not yet black")
	check_near(_t.phase, 0.5, 0.001, "half covered")
	_t.advance(TransitionScript.COVER_S * 0.5)
	check_eq(_swaps, ["a"] as Array[String], "swapped under black")
	check_near(_t.phase, 1.0, 0.001, "still black")
	check(not _t.is_covering() and _t.visible, "now clearing")
	_t.advance(TransitionScript.REVEAL_S)
	check(not _t.visible, "gone")
	check_eq(_swaps.size(), 1, "once")


func test_each_side_is_about_0_6_s() -> void:
	check_near(TransitionScript.COVER_S, 0.6, 0.05, "in")
	check_near(TransitionScript.REVEAL_S, 0.6, 0.05, "out")


func test_a_long_frame_cannot_jump_over_the_wipe() -> void:
	_t.play(_swap("a"))
	_t.advance(3.0)
	check_eq(_swaps, ["a"] as Array[String])
	check(_t.visible, "the clearing half still plays")


func test_the_mouse_is_held_only_while_covering() -> void:
	_t.play(_swap("a"))
	check_eq(_t.blocks_mouse(), true, "nothing clicked on the way out")
	_t.advance(TransitionScript.COVER_S)
	check_eq(_t.blocks_mouse(), false, "the new screen is live at once")


func test_instant_swaps_at_once_with_nothing_drawn() -> void:
	_t.instant = true
	_t.play(_swap("a"))
	check_eq(_swaps, ["a"] as Array[String])
	check(not _t.visible)


func test_finish_does_the_pending_swap_now() -> void:
	_t.play(_swap("a"))
	_t.finish()
	check_eq(_swaps, ["a"] as Array[String])
	check(not _t.visible)
	_t.finish()
	check_eq(_swaps.size(), 1, "not twice")


func test_a_second_change_while_covering_takes_over() -> void:
	_t.play(_swap("a"))
	_t.advance(0.1)
	_t.play(_swap("b"))
	_t.advance(1.0)
	check_eq(_swaps, ["b"] as Array[String])


func test_a_change_while_clearing_covers_again() -> void:
	_t.play(_swap("a"))
	_t.advance(1.0)
	_t.advance(0.2)
	_t.play(_swap("b"))
	check(_t.is_covering() and _t.phase < 1.0)
	_t.advance(1.0)
	check_eq(_swaps, ["a", "b"] as Array[String])


func _start_main(step: String) -> void:
	_main = load("res://Main.tscn").instantiate()
	tree.root.add_child(_main)
	await _frames(3)
	_main._go(step)
	await _frames(3)
	_main.transition.set_process(false)
	_main.transition.instant = false


func _frames(n: int) -> void:
	for i in n:
		await tree.process_frame


func test_main_changes_screen_under_black_and_holds_the_old_one_still() -> void:
	await _start_main("results:run")
	var old: Node = _main._screen
	_main._next()
	check_eq(_main.step, "results:run", "the old screen while the strips come in")
	check_eq(old.process_mode, Node.PROCESS_MODE_DISABLED, "and it takes no more keys")
	_main.transition.advance(1.0)
	check_eq(_main.step, "globe", "swapped under black")


func test_a_finished_mission_stays_on_screen_until_black() -> void:
	await _start_main("chase")
	var mission: Node = _main._mission
	mission.finish({"kind": "chase", "reason": "lost", "time": 1.0})
	await _frames(3)
	check(is_instance_valid(mission) and mission.is_inside_tree(), "still there to wipe over")
	check_eq(_main.step, "chase")
	_main.transition.advance(1.0)
	await _frames(2)
	check_eq(_main.step, "globe")
	check(not is_instance_valid(mission), "freed under black")


func test_the_dev_skip_is_instant() -> void:
	await _start_main("results:run")
	_main.skip()
	await _frames(3)
	check_eq(_main.step, "globe")
	check(not _main.transition.visible, "no wipe")


func test_the_dev_skip_ends_a_wipe_under_way_without_skipping_more() -> void:
	await _start_main("results:run")
	_main._next()
	_main.skip()
	await _frames(3)
	check_eq(_main.step, "globe", "arrived, and no further")
	check(not _main.transition.visible)
