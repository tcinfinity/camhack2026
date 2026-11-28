extends "res://tests/TestCase.gd"
## Run mission: rover simulation, level loader, and the scene end to end.
## The scene tests step Link and the mission by hand, so they are deterministic.

const DT := 1.0 / 60.0
const RUN_SCENE := "res://missions/run/Run.tscn"

var run: Node = null
var result := {}
var done := false


func before() -> void:
	Link.auto_step = false
	GameState.demo_mode = false


func after() -> void:
	if run != null:
		run.free()
		run = null
	Link.reset(0.0)
	Link.auto_step = true
	HUD.set_mode("")
	GameState.demo_mode = false


func test_rover_lanes_and_speed_steps_clamp() -> void:
	var rover := RunRover.new()
	for i in 5:
		rover.apply({"type": "lane_left"})
		rover.apply({"type": "slow_down"})
	check_eq(rover.lane, 0, "leftmost lane")
	check_eq(rover.speed_step, 0, "slowest step")
	for i in 5:
		rover.apply({"type": "lane_right"})
		rover.apply({"type": "speed_up"})
	check_eq(rover.lane, Tuning.RUN_LANES - 1, "rightmost lane")
	check_eq(rover.speed_step, Tuning.RUN_SPEEDS.size() - 1, "fastest step")
	for i in 300:
		rover.step(DT)
	check_near(rover.x, RunRover.lane_x(Tuning.RUN_LANES - 1), 0.001, "x settles on the lane")
	check_near(rover.speed, Tuning.RUN_SPEEDS[-1], 0.001, "speed settles on the step")


func test_rover_jump_goes_up_and_lands() -> void:
	var rover := RunRover.new()
	rover.apply({"type": "jump"})
	var top := 0.0
	for i in roundi(Tuning.RUN_JUMP_S / DT) + 2:
		rover.step(DT)
		top = maxf(top, rover.jump_height)
	check_near(top, Tuning.RUN_JUMP_HEIGHT, 0.05, "peak height")
	check(not rover.airborne(), "landed")
	check_eq(rover.jump_height, 0.0, "back on the road")


func test_level_loads() -> void:
	var level := RunLevel.load_file("res://levels/run_01.json")
	check(level != null, "run_01.json loads")
	if level == null:
		return
	check_near(level.length, Tuning.RUN_LENGTH_M, 0.01, "level length")
	var last: Dictionary = level.segments[-1]
	check_near(last["start"] + last["length"], level.length, 0.01, "segments are contiguous")


func test_input_reaches_the_rover_only_after_the_delay() -> void:
	_start()
	var press := InputEventAction.new()
	press.action = "move_left"
	press.pressed = true
	run._unhandled_input(press)
	check_eq(Link.in_flight_commands().size(), 1, "input goes through Link")
	_tick(Tuning.RUN_DELAY_START - 0.1)
	check_eq(run._rover.lane, 1, "no effect before the delay")
	_tick(0.2)
	check_eq(run._rover.lane, 0, "lane changed after the delay")


func test_visible_rover_is_drawn_from_delayed_telemetry() -> void:
	_start()
	check_eq(run._rover_view.position, Vector3.ZERO, "start pose before any telemetry")
	_tick(10.0)
	var shown: float = Link.displayed_state()["distance"]
	var lag: float = run._rover.distance - shown
	var expected := Tuning.RUN_SPEEDS[Tuning.RUN_START_STEP] * Link.delay
	check_near(lag, expected, 2.5, "displayed rover is about v * delay behind")
	check_near(run._rover_view.position.z, -shown, 0.001, "view follows displayed_state")


func test_completes_in_about_75_s() -> void:
	_start()
	_tick(120.0)
	check(done, "mission finished")
	check(result.get("time", 0.0) > 70.0 and result.get("time", 0.0) < 82.0,
		"time %.1f s" % result.get("time", 0.0))


func test_demo_completes_in_about_40_s() -> void:
	GameState.demo_mode = true
	_start()
	_tick(120.0)
	check(done, "mission finished")
	check(result.get("time", 0.0) > 37.0 and result.get("time", 0.0) < 46.0,
		"time %.1f s" % result.get("time", 0.0))


func _start() -> void:
	done = false
	result = {}
	run = load(RUN_SCENE).instantiate()
	run.finished.connect(_on_finished)
	tree.root.add_child(run)


func _tick(seconds: float) -> void:
	for i in roundi(seconds / DT):
		if done:
			return
		Link.advance(DT)
		run._physics_process(DT)
		run._process(DT)


func _on_finished(r: Dictionary) -> void:
	result = r
	done = true
