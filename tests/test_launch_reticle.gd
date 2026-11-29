extends "res://tests/TestCase.gd"
## The launch crosshair: where the commands already sent take the ship, and its colour.

const DT := 1.0 / 60.0

var reticle: LaunchReticle
var rocket: LaunchRocket


func before() -> void:
	reticle = LaunchReticle.new()
	rocket = LaunchRocket.new()
	rocket.launched = true


func after() -> void:
	reticle.free()


func test_idle_ship_has_a_white_crosshair_on_it() -> void:
	_update([])
	check_eq(reticle.state, "idle")
	check_eq(reticle.target, Vector2.ZERO)
	check_eq(reticle.colour(), LaunchReticle.WHITE)


func test_target_is_where_a_tap_takes_the_ship() -> void:
	# press and release, both still on their way
	var sent := [_axis(1.0, 0.0, 0.5), _axis(0.0, 0.0, 0.8)]
	_update(sent)
	check_near(reticle.target.x, _fly(sent).x, 0.15, "end of the tap")
	check(reticle.target.x > 1.5, "ahead of the ship")
	check_eq(reticle.state, "moving")
	check_eq(reticle.colour(), LaunchReticle.YELLOW)


func test_held_key_aims_where_a_release_now_would_stop() -> void:
	rocket.apply({"type": "axis", "x": 1.0, "y": 0.0})
	_update([], 0.5)
	# 0.5 s more at 8 m/s (less while speeding up), then braking
	check(reticle.target.x > 3.0 and reticle.target.x < 5.5, "stop point %.1f" % reticle.target.x)


func test_green_once_the_ship_is_inside_then_white_again() -> void:
	rocket.apply({"type": "axis", "x": 1.0, "y": 0.0})
	for i in 30:
		rocket.step(DT)
		_update([])
	rocket.apply({"type": "axis", "x": 0.0, "y": 0.0})
	while rocket.vel != Vector2.ZERO:
		rocket.step(DT)
		_update([])
	check_eq(reticle.state, "inside")
	check_eq(reticle.colour(), LaunchReticle.GREEN)
	for i in roundi((Tuning.LAUNCH_RETICLE_GREEN_S + 0.1) / DT):
		_update([])
	check_eq(reticle.state, "idle")


func test_red_when_an_asteroid_is_ahead_on_the_path() -> void:
	var sent := [_axis(1.0, 0.0, 0.2), _axis(0.0, 0.0, 0.5)]
	var end := _fly(sent)
	_update(sent, 0.2, [_rock(end, 2.0)])
	check_eq(reticle.state, "blocked", "waiting where the ship will be")
	check_eq(reticle.colour(), LaunchReticle.RED)
	_update(sent, 0.2, [_rock(Vector2(-4.0, 0.0), 2.0)])
	check_eq(reticle.state, "moving", "off the path")
	_update([], 0.2, [_rock(Vector2.ZERO, 2.0)])
	check_eq(reticle.state, "blocked", "a still ship in a rock's way")


func test_a_rock_the_ship_has_left_behind_is_not_red() -> void:
	var sent := [_axis(1.0, 0.0, 0.2), _axis(0.0, 0.0, 0.7)]
	# arrives where the ship is now, after it has gone
	_update(sent, 0.2, [_rock(Vector2.ZERO, 2.0)])
	check_eq(reticle.state, "moving")


func test_launch_shows_the_crosshair_in_the_field_and_teaches_it() -> void:
	Link.auto_step = false
	var launch: Node = load("res://missions/launch/Launch.tscn").instantiate()
	launch.earth = false
	tree.root.add_child(launch)
	launch.start_tutorial()
	launch._process(DT)
	check(launch._reticle.visible, "shown on a live feed")
	launch._start_arrival()
	check(not launch._reticle.visible, "gone at Mars")
	launch.free()
	HUD.set_mode("")
	Link.reset(0.0)
	Link.auto_step = true
	for beats: Array in [LaunchTeach.BEATS, LaunchTeach.DEMO_BEATS]:
		check(beats.any(func(b: Dictionary) -> bool:
				return StoryText.text("teach", b["id"]).contains("crosshair")), "a beat explains it")


func _update(sent: Array, delay := 0.2, rocks: Array[Dictionary] = []) -> void:
	reticle.update(rocket, rocket.pos, sent, delay, rocks, DT)


func _axis(x: float, y: float, remaining: float) -> Dictionary:
	return {"cmd": {"type": "axis", "x": x, "y": y}, "remaining": remaining}


## A rock that reaches the ship's plane `seconds` from now at `at`.
func _rock(at: Vector2, seconds: float) -> Dictionary:
	return {"pos": Vector3(at.x, at.y, -seconds * Tuning.LAUNCH_ROCK_SPEED), "radius": 0.6,
		"crossed": false}


## Where a fresh ship really ends up when those commands arrive.
func _fly(sent: Array) -> Vector2:
	var r := LaunchRocket.new()
	r.launched = true
	var t := 0.0
	for i in 600:
		for e: Dictionary in sent:
			if e["remaining"] > t - DT and e["remaining"] <= t:
				r.apply(e["cmd"])
		r.step(DT)
		t += DT
	return r.pos
