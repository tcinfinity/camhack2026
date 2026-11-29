extends "res://tests/TestCase.gd"
## The miniboss on a surface run (CB-005 step 7): when and where it appears, the
## fitted weapon fired through Combat under the delay, the shovel and trenches.

const DT := 1.0 / 60.0

var run: Node = null
var _story := {}
var _modules: Array[String] = []


func before() -> void:
	Link.auto_step = false
	Combat.auto_step = false
	_story = GameState.story.duplicate(true)
	_modules.assign(Loadout.modules)
	GameState.story = {}
	Loadout.modules.clear()


func after() -> void:
	if run != null:
		run.free()
		run = null
	GameState.story = _story
	Loadout.modules.assign(_modules)
	RunState.active = false
	GameState.camera_tier = 1
	Combat.reset()
	Combat.auto_step = true
	Link.reset(0.0)
	Link.auto_step = true
	HUD.set_mode("")


func test_no_miniboss_before_the_first_echo_or_in_the_demo() -> void:
	_start()
	check(run._echo == null, "not met yet")
	StoryDirector.set_flag("chase_finished")
	check(EchoEncounter.wanted(), "from then on")
	var demo := GameState.demo_mode
	GameState.demo_mode = true
	check(not EchoEncounter.wanted(), "never in --demo")
	GameState.demo_mode = demo


func test_it_appears_at_the_sites_distance_after_a_warning() -> void:
	StoryDirector.set_flag("chase_finished")
	_start()
	var echo: EchoEncounter = run._echo
	var at: float = Tuning.ECHO_BOSS_SITES["deep_canyon"]["at"]
	check_eq(echo.appear_at, at, "Deep Canyon's spot")
	run.true_rover().distance = at - Tuning.ECHO_ANNOUNCE_M + 1.0
	echo.tick(run.true_rover())
	check(echo.announced and not echo.hurler.active, "announced first")
	run.true_rover().distance = at + 1.0
	echo.tick(run.true_rover())
	check(echo.hurler.active, "it appeared")
	check_eq(echo.hurler.damageable.hp, float(Tuning.ECHO_BOSS_SITES["deep_canyon"]["hp"]))


func test_a_cannon_fired_on_the_cue_can_miss_one_opening_and_still_win() -> void:
	var openings := floori((Tuning.ECHO_STAYS_S.x - Tuning.ECHO_OPEN_FIRST_S)
		/ Tuning.ECHO_OPEN_EVERY_S) + 1
	for site: String in Tuning.ECHO_BOSS_SITES:
		var hits := ceili(Tuning.ECHO_BOSS_SITES[site]["hp"] / Combat.weapon("rover_cannon").damage)
		check(hits < openings, "%s: %d hits from %d openings" % [site, hits, openings])


func test_the_fitted_cannon_fires_through_combat_and_lands_on_time() -> void:
	Loadout.modules.assign(["rover_cannon"])
	_start(true)
	_tick(6.0)
	var echo: EchoEncounter = run._echo
	check(StoryDirector.flag("echo_armed"), "the goal is done with")
	var hp: float = echo.hurler.damageable.hp
	echo.press_fire()
	check_eq(Combat.pending_shots().size(), 1, "a shot with a marker")
	var lead := Combat.lead_time("rover_cannon")
	_tick(lead - 0.1)
	check_eq(echo.hurler.damageable.hp, hp, "still on its way")
	_tick(0.2)
	check(echo.hurler.damageable.hp < hp, "hit after the delay and the flight")


func test_a_shot_sent_on_the_cue_hits_the_open_armour() -> void:
	_start(true)
	_tick(4.0)
	var echo: EchoEncounter = run._echo
	for i in 600:
		if echo.fire_in("rover_cannon") == 0.0:
			break
		_tick(DT)
	check_eq(echo.fire_in("rover_cannon"), 0.0, "the cue comes")
	var hp: float = echo.hurler.damageable.hp
	echo.press_fire()
	_tick(Combat.lead_time("rover_cannon") + 0.1)
	check_near(hp - echo.hurler.damageable.hp, Combat.weapon("rover_cannon").damage, 0.001,
		"full damage")


func test_dig_is_a_command_that_takes_the_delay() -> void:
	_start(true)
	_tick(6.0)
	var echo: EchoEncounter = run._echo
	echo.press_dig()
	_tick(Link.delay - 0.2)
	check(not echo.hurler.shovel.is_digging(Link.now), "still on its way")
	_tick(0.3)
	check(echo.hurler.shovel.is_digging(Link.now), "digging")


func test_an_unarmed_rover_without_a_shovel_sends_nothing() -> void:
	StoryDirector.set_flag("chase_finished")
	_start()
	var echo: EchoEncounter = run._echo
	echo.has_shovel = false
	run.true_rover().distance = echo.appear_at + 1.0
	echo.tick(run.true_rover())
	echo.press_fire()
	echo.press_dig()
	check_eq(Link.in_flight_commands().size(), 0, "nothing sent")
	check(not StoryDirector.flag("echo_armed"), "still to be armed")


func test_the_demo_scene_runs_alone() -> void:
	var demo: Node = load("res://enemies/HurlerDemo.tscn").instantiate()
	tree.root.add_child(demo)
	check(demo.run != null and demo.run._echo != null, "a run with the Hurler")
	demo.free()


func _start(echo := false) -> void:
	RunState.begin("prospect", "deep_canyon", 8)
	run = load("res://missions/run/Run.tscn").instantiate()
	run.set_meta("seed", 11)
	if echo:
		run.set_meta("echo_demo", true)
	tree.root.add_child(run)
	run.true_rover().hull = 99


func _tick(seconds: float) -> void:
	for i in maxi(roundi(seconds / DT), 1):
		Link.advance(DT)
		Combat.advance(DT)
		run._physics_process(DT)
		run._process(DT)


## Chapter 6 (Earth missiles) waits on this, whichever chapter the win comes in;
## it must not count as the final boss, which also listens for "boss_defeated".
func test_driving_it_off_opens_the_way_to_earth_missiles() -> void:
	var chapter := GameState.chapter
	GameState.chapter = 7
	StoryDirector.set_flag("chase_finished")
	_start()
	run._echo._on_ended(false)
	check(not StoryDirector.flag("mirror_defeated"), "a retreat is not a win")
	run._echo._on_ended(true)
	check(StoryDirector.flag("mirror_defeated"), "what chapter 6 needs")
	check(StoryDirector.flag("boss_defeated"), "a miniboss is down")
	check(not StoryDirector.flag("silence_defeated"), "not The Silence")
	GameState.chapter = chapter
