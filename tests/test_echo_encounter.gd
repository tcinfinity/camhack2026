extends "res://tests/TestCase.gd"
## The Hurler on a surface run: the runner hook (off by default), the dig and
## cannon commands, the authored trenches. CB-003 §5.

const DT := 1.0 / 60.0

var run: Node = null


func before() -> void:
	Link.auto_step = false


func after() -> void:
	if run != null:
		run.free()
		run = null
	GameState.flags.erase("echo_hurler")
	RunState.active = false
	GameState.camera_tier = 1
	Link.reset(0.0)
	Link.auto_step = true
	HUD.set_mode("")


func test_a_surface_run_has_no_hurler_unless_the_flag_is_on() -> void:
	_start(false)
	check(run._echo == null, "off by default")


func test_the_demo_meets_the_hurler_with_trenches_already_ahead() -> void:
	_start(true)
	_tick(6.0)
	var echo: EchoEncounter = run._echo
	check(echo.hurler.active, "it appeared")
	var ahead := echo.hurler.trenches.filter(func(t: Dictionary) -> bool:
		return t["at"] > run.true_rover().distance + 40.0)
	check(ahead.size() >= 3, "trenches well ahead: %d" % ahead.size())


func test_dig_and_fire_are_commands_that_take_the_delay() -> void:
	_start(true)
	_tick(6.0)
	var echo: EchoEncounter = run._echo
	var hp: float = echo.hurler.damageable.hp
	echo.press_fire()
	echo.press_dig()
	_tick(Link.delay - 0.2)
	check(not echo.hurler.shovel.is_digging(Link.now), "dig still on its way")
	_tick(0.3)
	check(echo.hurler.shovel.is_digging(Link.now), "digging")
	check_eq(echo.hurler.damageable.hp, hp, "shell still in flight")
	_tick(Tuning.ECHO_CANNON_FLIGHT_S + 0.1)
	check_eq(echo.hurler.damageable.hp, hp - Tuning.ECHO_CANNON_DAMAGE, "hit")


func test_an_unarmed_rover_without_a_shovel_sends_nothing() -> void:
	_start(true)
	_tick(6.0)
	var echo: EchoEncounter = run._echo
	echo.armed = false
	echo.has_shovel = false
	echo.press_fire()
	echo.press_dig()
	check_eq(Link.in_flight_commands().size(), 0, "nothing sent")


func test_the_demo_scene_runs_alone() -> void:
	var demo: Node = load("res://enemies/HurlerDemo.tscn").instantiate()
	tree.root.add_child(demo)
	check(demo.run != null and demo.run._echo != null, "a run with the Hurler")
	demo.free()


func _start(echo: bool) -> void:
	RunState.begin("prospect", "deep_canyon", 8)
	run = load("res://missions/run/Run.tscn").instantiate()
	run.set_meta("seed", 11)
	if echo:
		run.set_meta("echo_demo", true)
	tree.root.add_child(run)
	run.true_rover().hull = 99


func _tick(seconds: float) -> void:
	for i in roundi(seconds / DT):
		Link.advance(DT)
		run._physics_process(DT)
		run._process(DT)
