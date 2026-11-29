extends "res://tests/TestCase.gd"
## F in a surface run: real key presses, through the same input path the game uses.

const DT := 1.0 / 60.0

var run: Node = null
var _story := {}
var _modules: Array[String] = []
var _demo := false


func before() -> void:
	Link.auto_step = false
	Combat.auto_step = false
	_story = GameState.story.duplicate(true)
	_modules.assign(Loadout.modules)
	_demo = GameState.demo_mode
	GameState.story = {}
	GameState.demo_mode = false
	Loadout.modules.clear()
	HUD.clear()


func after() -> void:
	if run != null:
		run.free()
		run = null
	tree.paused = false
	GameState.story = _story
	GameState.demo_mode = _demo
	Loadout.modules.assign(_modules)
	RunState.active = false
	GameState.camera_tier = 1
	HUD.clear()
	HUD.set_mode("")
	Combat.reset()
	Combat.auto_step = true
	Link.reset(0.0)
	Link.auto_step = true


func test_f_with_no_weapon_says_so() -> void:
	_start()
	_press_f()
	check_eq(Combat.pending_shots().size(), 0, "nothing fired")
	check_eq(run.cannon().last_note, RunCannon.NO_WEAPON, "and says why")


func test_f_fires_the_fitted_cannon_through_the_link() -> void:
	Loadout.modules.assign(["rover_cannon"])
	_start()
	_press_f()
	check_eq(Combat.pending_shots().size(), 1, "one shot in flight")


func test_f_reaches_the_echo_fight() -> void:
	Loadout.modules.assign(["rover_cannon"])
	GameState.story["taught_fire"] = true
	_start(true)
	_tick(6.0)
	_press_f()
	check_eq(Combat.pending_shots().size(), 1, "one shot, not none or two")


func test_a_shot_breaks_the_rock_ahead_when_it_lands() -> void:
	Loadout.modules.assign(["rover_cannon"])
	_start()
	var course: RunCourse = run.course()
	course.prune(INF)
	var at: float = run.true_rover().distance + 45.0
	course.add_entries([{"type": "rock", "lane": run.true_rover().lane, "at": at}])
	_press_f()
	var rock: Dictionary = course.items[0]
	check(not rock["hit"], "still there while the shot is in the Link")
	_tick(Combat.lead_time("rover_cannon") + 0.1)
	check(rock["hit"] and not rock["view"].visible, "gone once the feed shows the hit")
	check_eq(run.true_rover().hull, 99, "and never run into")


func test_the_first_armed_run_teaches_f_once_and_never_in_the_demo() -> void:
	Loadout.modules.assign(["rover_cannon"])
	GameState.demo_mode = true
	_start()
	_tick(RunCannon.TEACH_AFTER_S + 0.2)
	check(not GameState.story.get("taught_fire", false), "not in --demo")
	run.free()
	GameState.demo_mode = false
	_start()
	_tick(RunCannon.TEACH_AFTER_S + 0.2)
	check(HUD.is_teaching() and GameState.story.get("taught_fire", false), "taught")
	check(StoryText.text("teach", "run_fire") != "run_fire", "with its words")


func _start(echo := false) -> void:
	RunState.begin("prospect", "deep_canyon", 8)
	run = load("res://missions/run/Run.tscn").instantiate()
	run.set_meta("seed", 11)
	if echo:
		run.set_meta("echo_demo", true)
	tree.root.add_child(run)
	run.true_rover().hull = 99


func _press_f() -> void:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_F
	key.keycode = KEY_F
	key.pressed = true
	tree.root.push_input(key)


func _tick(seconds: float) -> void:
	for i in maxi(roundi(seconds / DT), 1):
		if tree.paused:
			return
		Link.advance(DT)
		Combat.advance(DT)
		run._physics_process(DT)
		run._process(DT)
