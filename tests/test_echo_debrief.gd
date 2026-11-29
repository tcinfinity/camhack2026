extends "res://tests/TestCase.gd"
## CB-005 step 6: after the first Echo encounter (the chase) Houston recommends
## the Armoury and a simple weapon, mentions a shield as optional, and NEXT
## points there until the rover is armed.

const Debrief := preload("res://story/EchoDebrief.gd")

var _saved := {}
var _demo := false
var _main: Node


func before() -> void:
	_demo = GameState.demo_mode
	_saved = SaveGame.snapshot()
	GameState.demo_mode = false
	SaveGame.new_game()


func after() -> void:
	if _main != null:
		_main.free()
		_main = null
	GameState.demo_mode = _demo
	GameState.results = {}
	SaveGame.restore(_saved)
	Link.reset(0.0)
	HUD.clear()
	HUD.set_mode("")


func test_next_points_at_the_armoury_then_the_cannon_after_the_first_echo() -> void:
	StoryDirector.set_flag("landed")
	GameState.chapter = 3
	var before_chase: String = StoryDirector.next_goal()
	StoryDirector.on_event("chase_finished")
	check_eq(StoryDirector.next_goal(), "NEXT: build the Armoury")
	GameState.story[Buildings.PENDING] = {"armoury": {"tier": 1, "runs_left": 1}}
	check_eq(StoryDirector.next_goal(), "NEXT: drive a run while the Armoury is built")
	GameState.story.erase(Buildings.PENDING)
	GameState.buildings["armoury"] = 1
	check_eq(StoryDirector.next_goal(), "NEXT: fit the Rover cannon before your next run")
	Loadout.toggle_module("rover_cannon")
	check_eq(StoryDirector.next_goal(), before_chase, "armed: the chapter goal again")


func test_once_armed_into_a_fight_the_goal_does_not_come_back() -> void:
	StoryDirector.set_flag("landed")
	StoryDirector.on_event("chase_finished")
	GameState.buildings["armoury"] = 1
	StoryDirector.set_flag("echo_armed")
	check(not StoryDirector.next_goal().contains("cannon"), "a lost craft is not a new lesson")


func test_the_debrief_comes_once_and_only_after_the_chase() -> void:
	check(Debrief.take().is_empty(), "no Echo met yet")
	StoryDirector.on_event("chase_finished")
	var d := Debrief.take()
	check(RadioLines.text(d["line"]) != d["line"], "Houston's line is written")
	check(d["build"].contains("Armoury") and d["build"].contains("Rover cannon"), d["build"])
	check(d["optional"].contains("Shield"), d["optional"])
	check(Debrief.take().is_empty(), "once")


func test_the_hub_after_the_chase_debriefs_and_a_skipped_chase_does_not() -> void:
	await _start("chase")
	_main.skip()
	await tree.process_frame
	await tree.process_frame
	check(not StoryDirector.flag("chase_finished"), "F1 is not an encounter")
	_main.free()
	await _start("chase")
	var mission: Mission = _main.get_children().filter(func(c: Node) -> bool: return c is Mission)[0]
	mission.finish({"kind": "chase", "reason": "escaped"})
	await tree.process_frame
	await tree.process_frame
	check_eq(_main.step, "globe")
	check(StoryDirector.flag("chase_finished"), "remembered")
	check(_main.find_child("EchoDebrief", true, false) != null, "Houston speaks at the hub")


func _start(step: String) -> void:
	_main = load("res://Main.tscn").instantiate()
	tree.root.add_child(_main)
	await tree.process_frame
	_main._go(step)
	await tree.process_frame
