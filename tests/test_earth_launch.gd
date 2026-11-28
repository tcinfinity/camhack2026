extends "res://tests/TestCase.gd"
## The Earth part of Launch (CB-002 §1.2): countdown, hold SPACE, ignition,
## liftoff and the hand-over to the tutorial field. Stepped by hand.

const DT := 1.0 / 60.0
const SCENE := "res://missions/launch/Launch.tscn"

var launch: Node = null
var earth: EarthLaunch = null


func before() -> void:
	Link.auto_step = false
	GameState.demo_mode = false


func after() -> void:
	tree.paused = false
	if launch != null:
		launch.free()
		launch = null
	Link.reset(0.0)
	Link.auto_step = true
	HUD.set_mode("")
	GameState.demo_mode = false


func test_launch_starts_on_the_pad_with_the_count_running() -> void:
	_start()
	check(earth != null and launch._phase == "earth", "Earth part first")
	check_near(earth.count, -Tuning.EARTH_COUNT_S, 0.001, "T-20")
	check_eq(Link.delay, 0.0, "no delay on Earth")
	check_eq(GameState.camera_tier, 4, "full camera quality")
	check(not launch.is_flying(), "not flying")
	check(not launch._gauge.visible, "no old throttle gauge")
	check_eq(earth._overlay.prompt, "", "no prompt yet")
	_tick(Tuning.EARTH_COUNT_S - Tuning.EARTH_PROMPT_AT_S + 0.1)
	check_eq(earth._overlay.prompt, "Hold SPACE to launch", "prompt at T-10")


func test_count_holds_at_ignition_until_space_is_held() -> void:
	_start()
	_tick(Tuning.EARTH_COUNT_S + 5.0)
	check_near(earth.count, -Tuning.EARTH_IGNITION_AT_S, 0.001, "holding at T-3")
	check(earth.held_at_ignition(), "held")
	check_eq(earth.engine, 0.0, "engines cold")
	check_eq(earth._overlay.state_text, "Count holding", "says so")
	_space(true)
	_tick(Tuning.EARTH_IGNITION_AT_S + 0.2)
	check_eq(earth.phase, "ascent", "lifted off")
	check_near(earth.engine, 1.0, 0.001, "full thrust")
	check_eq(earth.aborts, 0, "no abort")
	check_eq(launch._rocket.throttle, 0.0, "the tutorial rocket is untouched")


func test_letting_go_during_ignition_recycles_the_count() -> void:
	_start()
	_space(true)
	_tick(Tuning.EARTH_COUNT_S - 1.5)
	check(earth.engine > 0.4, "engines lit (%.2f)" % earth.engine)
	_space(false)
	_tick(0.1)
	check_eq(earth.aborts, 1, "aborted")
	check(earth.count <= -Tuning.EARTH_IGNITION_AT_S, "recycled (%.1f)" % earth.count)
	_tick(1.5)
	check_eq(earth.engine, 0.0, "engines out")
	_space(true)
	_tick(Tuning.EARTH_RECYCLE_S + 0.2)
	check_eq(earth.phase, "ascent", "second try lifts off")


func test_releasing_after_liftoff_is_fine_and_the_climb_hands_over() -> void:
	_start()
	_space(true)
	_tick(Tuning.EARTH_COUNT_S + 1.0)
	_space(false)
	_tick(0.5)
	check_eq(earth.phase, "ascent", "still climbing")
	check(earth.altitude > 1.0, "off the pad")
	_tick(Tuning.EARTH_ASCENT_S)
	check_eq(launch._phase, "field", "the tutorial field took over")
	check(launch._earth == null and launch._feed.visible, "Earth gone, the field's feed shows")
	check(launch.is_flying(), "flying")
	check_near(Link.delay, Tuning.LAUNCH_DELAY_CLIMB, 0.05, "the tutorial's first delay")


func test_enter_skips_only_after_liftoff() -> void:
	_start()
	earth.skip()
	check_eq(earth.phase, "count", "the countdown cannot be skipped")
	_space(true)
	_tick(Tuning.EARTH_COUNT_S + 0.5)
	earth.skip()
	check_eq(launch._phase, "field", "skipped to the tutorial")


func test_autopilot_launches_the_demo_cut_by_itself() -> void:
	GameState.demo_mode = true
	_start()
	earth.autopilot = true
	var t := 0.0
	while launch._phase == "earth" and t < 30.0:
		_tick(0.5)
		t += 0.5
	check_eq(launch._phase, "field", "reached the tutorial")
	check(t <= 15.0, "demo pad and liftoff take %.1f s" % t)


func _start() -> void:
	launch = load(SCENE).instantiate()
	tree.root.add_child(launch)
	earth = launch._earth
	earth.autopilot = false


func _space(on: bool) -> void:
	Link.send({"type": "throttle", "on": on})
	_tick(DT)


func _tick(seconds: float) -> void:
	for i in maxi(roundi(seconds / DT), 1):
		Link.advance(DT)
		if launch._earth != null:
			launch._earth.step(DT)
			if launch._earth != null:
				launch._earth.render(DT)
		launch._physics_process(DT)
		launch._process(DT)
