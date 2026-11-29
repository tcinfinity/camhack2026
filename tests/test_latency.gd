extends "res://tests/TestCase.gd"
## Press -> visible move: with the live video (Tuning.FEED_DELAY
## 0), the rover on screen moves Link.delay after the key press, not 2 x delay.
## (Up to one telemetry snapshot interval plus interpolation is added on top.)

const DT := 1.0 / 60.0
const RUN_SCENE := "res://missions/run/Run.tscn"

var run: Node = null


func before() -> void:
	Link.auto_step = false
	GameState.demo_mode = false


func after() -> void:
	if run != null:
		run.free()
		run = null
	GameState.camera_tier = 1
	HUD.set_mode("")
	Link.reset(0.0)
	Link.auto_step = true


func test_the_feed_is_live_by_default() -> void:
	check_near(Tuning.FEED_DELAY, 0.0, 0.0001, "only commands are late")


func test_run_lane_change_shows_after_the_delay() -> void:
	run = load(RUN_SCENE).instantiate()
	tree.root.add_child(run)
	Link.delay = 1.5   # stops the run's ramp, so the delay is fixed
	_tick(3.0)
	var x0: float = run._rover_view.position.x
	var press := InputEventAction.new()
	press.action = "move_left"
	press.pressed = true
	run._unhandled_input(press)
	var t := 0.0
	var moved := INF
	while t < 6.0:
		_tick(DT)
		t += DT
		if not is_equal_approx(run._rover_view.position.x, x0):
			moved = t
			break
	var slack := 1.0 / Tuning.SNAPSHOT_HZ + 3.0 * DT
	check(moved >= 1.5 - 0.0001 and moved <= 1.5 + slack,
		"visible rover moved %.3f s after the press (delay 1.5 s)" % moved)


func _tick(seconds: float) -> void:
	for i in maxi(roundi(seconds / DT), 1):
		Link.advance(DT)
		run._physics_process(DT)
		run._process(DT)
