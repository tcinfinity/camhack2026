extends "res://tests/TestCase.gd"
## Launch mission: rocket simulation and the scene end to end (stepped by hand).

const DT := 1.0 / 60.0
const SCENE := "res://missions/launch/Launch.tscn"

var launch: Node = null
var result := {}
var done := false


func before() -> void:
	Link.auto_step = false
	GameState.demo_mode = false


func after() -> void:
	if launch != null:
		launch.free()
		launch = null
	Link.reset(0.0)
	Link.auto_step = true
	HUD.set_mode("")
	GameState.demo_mode = false


func test_release_in_the_green_lifts_off() -> void:
	var rocket := LaunchRocket.new()
	rocket.apply({"type": "throttle", "on": true})
	while not LaunchRocket.in_green(rocket.throttle):
		rocket.step(DT)
	rocket.apply({"type": "throttle", "on": false})
	check(rocket.launched, "launched")
	check_eq(rocket.misses, 0, "no miss")


func test_early_release_and_overthrottle_are_misses() -> void:
	var rocket := LaunchRocket.new()
	rocket.apply({"type": "throttle", "on": true})
	rocket.step(0.2)
	rocket.apply({"type": "throttle", "on": false})
	check(not rocket.launched, "too early")
	check_eq(rocket.throttle, 0.0, "throttle reset")
	rocket.apply({"type": "throttle", "on": true})
	for i in roundi(Tuning.LAUNCH_THROTTLE_FILL_S / DT) + 5:
		rocket.step(DT)
	check(not rocket.launched, "held too long")
	check_eq(rocket.misses, 2, "two misses")


func test_steering_stays_in_the_box() -> void:
	var rocket := LaunchRocket.new()
	rocket.launched = true
	rocket.apply({"type": "axis", "x": 1.0, "y": 1.0})
	for i in 300:
		rocket.step(DT)
	check_near(rocket.pos.x, Tuning.LAUNCH_BOX.x, 0.001, "right wall")
	check_near(rocket.pos.y, Tuning.LAUNCH_BOX.y, 0.001, "top wall")


func test_liftoff_through_link_then_steering_arrives_late() -> void:
	_start()
	_liftoff()
	check_eq(launch._phase, "climb", "climb after Earth sees liftoff")
	_tick(_climb_s() * 0.5 + 0.2)   # delay ramped to 0.3 s
	launch.send_axis(Vector2(1.0, 0.0))
	_tick(Link.delay - 0.1)
	check_eq(launch._rocket.axis, Vector2.ZERO, "not yet")
	_tick(0.2)
	check_eq(launch._rocket.axis, Vector2(1.0, 0.0), "arrived after the delay")


func test_demo_launch_fits_about_30_s() -> void:
	GameState.demo_mode = true
	_start()
	_liftoff()
	_tick(60.0)
	check(done, "finished")
	check(result.get("time", 0.0) < 32.0, "time %.1f s" % result.get("time", 0.0))
	check_eq(result.get("next", ""), "Next stop: Mars. Delay: 2 seconds.", "end card line")


func _climb_s() -> float:
	return Tuning.pick(Tuning.LAUNCH_CLIMB_S, Tuning.LAUNCH_CLIMB_DEMO_S)


func _start() -> void:
	done = false
	result = {}
	launch = load(SCENE).instantiate()
	launch.finished.connect(func(r: Dictionary) -> void:
		result = r
		done = true)
	tree.root.add_child(launch)


## Holds the throttle and lets go in the green, like a good player.
func _liftoff() -> void:
	Link.send({"type": "throttle", "on": true})
	_tick(DT)
	var middle := (Tuning.LAUNCH_GREEN_MIN + Tuning.LAUNCH_GREEN_MAX) * 0.5
	while launch._rocket.throttle < middle:
		_tick(DT)
	Link.send({"type": "throttle", "on": false})
	_tick(0.3)


func _tick(seconds: float) -> void:
	for i in maxi(roundi(seconds / DT), 1):
		if done:
			return
		Link.advance(DT)
		launch._physics_process(DT)
		launch._process(DT)
