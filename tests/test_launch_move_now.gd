extends "res://tests/TestCase.gd"
## Timothy: if the player doesn't move at the first red crosshair, pause before
## the collision, say to move, and resume on a direction key.

const DT := 1.0 / 60.0

var launch: Node


func before() -> void:
	Link.auto_step = false
	GameState.demo_mode = false
	launch = load("res://missions/launch/Launch.tscn").instantiate()
	launch.earth = false
	tree.root.add_child(launch)
	launch.start_tutorial()
	while not launch._teach.finished():
		launch._teach.update(999.0, launch._field, launch._rocket)
		HUD.clear()
	launch._field.clear()
	launch._field.hold_s = 9999.0   # only the rocks the test sends
	Link.ramp_delay(Tuning.LAUNCH_DELAY_FIELD, 0.0)
	_tick(0.5)


func after() -> void:
	for action: String in ["move_left", "move_right", "move_up", "move_down"]:
		Input.action_release(action)
	launch.free()
	tree.paused = false
	Link.reset(0.0)
	Link.auto_step = true
	HUD.set_mode("")


func test_a_player_who_sits_still_is_paused_in_time_and_resumes_by_steering() -> void:
	var rock := _send_rock()
	_tick_until_up(6.0)
	var beat: LaunchMoveNow = launch._move_now
	check(beat.is_up() and tree.paused, "paused")
	if not beat.is_up():
		return
	check_eq(launch._reticle.state, "blocked", "while the crosshair is red")
	var left: float = -rock["pos"].z / LaunchField.speed_of(rock)
	check(left > Link.delay + 0.2 and left < Link.delay + 1.2, "at the last moment (%.2f s left)" % left)
	check_eq(beat.text(), StoryText.text("teach", "move_now"), "says to move now")
	check(beat.text().contains("W A S D"), "names the keys")
	check(beat.rock_rect().has_area(), "rings the rock")
	_press("ui_accept")
	check(beat.is_up(), "only a direction resumes")
	_press("move_right")
	check(not beat.is_up() and not tree.paused, "resumed")
	launch._resend_axis()   # deferred in the game
	_tick(3.0)
	check(rock["crossed"], "the rock has gone by")
	check_eq(launch._rocket.hull, Tuning.HULL_MAX, "and missed: there was still time")


func test_once_per_game_even_after_a_restart() -> void:
	_send_rock()
	_tick_until_up(6.0)
	_press("move_left")
	launch.start_tutorial()   # the checkpoint
	launch._field.hold_s = 9999.0
	_tick(0.5)
	_send_rock()
	_tick_until_up(6.0)
	check(not launch._move_now.is_up(), "not again")


func test_a_player_who_steers_at_the_red_crosshair_is_left_alone() -> void:
	_send_rock()
	_tick(1.5)
	check_eq(launch._reticle.state, "blocked", "red")
	launch.send_axis(Vector2(1.0, 0.0))
	_tick(0.05)
	launch.send_axis(Vector2.ZERO)   # even a tap too short to clear it
	_tick_until_up(5.0)
	check(not launch._move_now.is_up() and not tree.paused, "no pause")
	_send_rock()
	_tick_until_up(6.0)
	check(not launch._move_now.is_up(), "they know the keys: not at a later rock either")


func test_autoplay_is_never_paused() -> void:
	launch._move_now.done = false
	launch._move_now.autoplay = true
	_send_rock()
	_tick_until_up(6.0)
	check(not launch._move_now.is_up() and not tree.paused, "no pause")


func test_never_in_the_blind_stretch() -> void:
	launch._phase_t = launch._field_s - Tuning.LAUNCH_BLIND_S
	launch._field._t = launch._phase_t
	_tick(0.2)
	_send_rock()
	_tick_until_up(6.0)
	check(not launch._move_now.is_up() and not tree.paused, "no pause")


## A rock dead ahead of the ship, spawned at the usual distance.
func _send_rock() -> Dictionary:
	return launch._field.spawn_at(launch._rocket.pos, Tuning.LAUNCH_SPAWN_Z, 1.6)


func _press(action: String) -> void:
	Input.action_press(action)
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	launch._move_now._input(event)


func _tick_until_up(seconds: float) -> void:
	for i in roundi(seconds / DT):
		if launch._move_now.is_up():
			return
		_tick(DT)


func _tick(seconds: float) -> void:
	for i in maxi(roundi(seconds / DT), 1):
		Link.advance(DT)
		launch._physics_process(DT)
		launch._process(DT)
