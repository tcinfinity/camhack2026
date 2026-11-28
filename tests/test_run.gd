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


func test_height_profile_follows_the_slopes() -> void:
	var level := RunLevel.load_file("res://levels/run_01.json")
	var first: Dictionary = level.segments[1]   # 80 m uphill at +8 %
	check_near(level.height_at(first["start"]), 0.0, 0.001, "flat start")
	check_near(level.height_at(first["start"] + 40.0), 3.2, 0.001, "half way up")
	check_near(level.height_at(-10.0), 0.0, 0.001, "before the start line")
	check_eq(RunLevel.speed_mult(0.08), Tuning.RUN_SLOPE_UP_MULT, "uphill multiplier")
	check_eq(RunLevel.speed_mult(-0.08), Tuning.RUN_SLOPE_DOWN_MULT, "downhill multiplier")
	check_eq(RunLevel.speed_mult(0.0), 1.0, "flat multiplier")


func test_rover_slows_uphill_and_speeds_up_downhill() -> void:
	var level := RunLevel.load_file("res://levels/run_01.json")
	var rover := RunRover.new()
	rover.level = level
	rover.distance = 125.0  # uphill from 120 m
	for i in 60:
		rover.step(DT)
	var base := Tuning.RUN_SPEEDS[rover.speed_step]
	check_near(rover.speed, base * Tuning.RUN_SLOPE_UP_MULT, 0.01, "uphill speed")
	check_near(rover.get_true_state()["position"].y, level.height_at(rover.distance), 0.001,
		"rides on the road")
	rover.distance = 210.0  # downhill from 200 m
	for i in 60:
		rover.step(DT)
	check_near(rover.speed, base * Tuning.RUN_SLOPE_DOWN_MULT, 0.01, "downhill speed")


func test_slope_texts() -> void:
	var run_script: GDScript = load("res://missions/run/Run.gd")
	check_eq(run_script.slope_status(0.08)["slope_label"], "UPHILL +8%", "uphill label")
	check_eq(run_script.slope_status(-0.08)["slope_label"], "DOWNHILL −8%", "downhill label")
	check_eq(run_script.slope_notice(0.08, -0.08),
		["CREST AHEAD", "then downhill +25% speed"] as Array[String], "crest then downhill")
	check_eq(run_script.slope_notice(0.0, 0.08)[0], "UPHILL AHEAD · +8%", "uphill ahead")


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


func test_fresh_marker_lands_at_landing_distance() -> void:
	_start()
	_tick(4.0)  # flat road, constant speed
	_press("move_left")
	_tick(DT)
	var shown := Link.displayed_state()
	var v: float = shown["speed"]
	var got := _marker_distances()
	check_eq(got.size(), 1, "one marker per command")
	if got.size() == 1:
		check_near(got[0] - float(shown["distance"]), Link.landing_distance(v), 2.0,
			"marker ahead of the displayed rover")


func test_queued_slow_down_pulls_later_markers_closer() -> void:
	_start()
	_tick(4.0)
	var v: float = Link.displayed_state()["speed"]
	_press("move_down")
	_tick(1.0)
	_press("move_left")
	_tick(DT)
	var got := _marker_distances()
	check_eq(got.size(), 2, "two markers")
	if got.size() == 2:
		var ahead: float = got[1] - float(Link.displayed_state()["distance"])
		check(ahead < Link.landing_distance(v) - 2.0,
			"lane marker %.1f m ahead, unslowed %.1f m" % [ahead, Link.landing_distance(v)])


func test_markers_go_once_the_effect_is_on_screen() -> void:
	_start()
	_tick(4.0)
	_press("move_right")
	_tick(2.0 * Link.delay + 0.5)
	check_eq(_marker_distances().size(), 0, "marker removed")
	check_eq(run._rover.lane, 2, "command was applied")


func test_slope_changes_are_announced_before_the_displayed_rover_reaches_them() -> void:
	_start()
	var first: Dictionary = run._slope_changes[0]
	while run._next_slope_change == 0 and not done:
		_tick(DT)
	var d: float = Link.displayed_state()["distance"]
	var eta: float = (first["at"] - d) / float(Link.displayed_state()["speed"])
	check_near(eta, Tuning.RUN_SLOPE_WARN_S, 0.1, "announced about 2 s ahead")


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


func _press(action: String) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	run._unhandled_input(ev)


## Marker distances along the road, nearest first.
func _marker_distances() -> Array[float]:
	var out: Array[float] = []
	for view: Node3D in run._markers.get_children():
		if not view.is_queued_for_deletion():
			out.append(-view.position.z)
	out.sort()
	return out


func _tick(seconds: float) -> void:
	for i in maxi(roundi(seconds / DT), 1):
		if done:
			return
		Link.advance(DT)
		run._physics_process(DT)
		run._process(DT)


func _on_finished(r: Dictionary) -> void:
	result = r
	done = true
