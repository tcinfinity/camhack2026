extends "res://tests/TestCase.gd"
## The chase's flashing launch prompt and its one pause-and-teach beat, in both
## variants: pressing when it says NOW (even a little late) hits the Echo.

const DT := 1.0 / 60.0
const Chase := preload("res://missions/chase/Chase.gd")


func before() -> void:
	Link.auto_step = false
	Chase.taught = false


func after() -> void:
	Link.reset(0.0)
	Link.auto_step = true


func _start(variant: String) -> Mission:
	var chase: Mission = load("res://missions/chase/Chase.tscn").instantiate()
	chase.variant = variant
	tree.root.add_child(chase)
	chase.interceptor.auto_step = false
	chase.set_process(false)
	chase.set_physics_process(false)
	chase.rules.hazards.clear()
	return chase


func _tick(chase: Mission) -> void:
	Link.advance(DT)
	chase._physics_process(DT)
	chase.rules.hazards.clear()   # the encounter lays them when it turns round
	chase.interceptor.advance()
	chase._process(DT)


## Ticks until the prompt's title contains `words`; returns it ("" if never).
func _until(chase: Mission, words: String) -> String:
	for i in roundi(30.0 / DT):
		if words in chase.prompt.title:
			return chase.prompt.title
		_tick(chase)
	return ""


func test_it_prompts_a_launch_then_counts_down_to_get_out_and_pressing_then_hits() -> void:
	for variant: String in ["pursuit", "encounter"]:
		for react: float in [0.0, 0.5]:
			var chase := _start(variant)
			_tick(chase)
			check_eq(chase.prompt.title, "", "%s: prompts before the interceptor is ready" % variant)
			check(_until(chase, "PRESS 1  2  3") != "", variant + ": no launch prompt")
			check(chase.prompt.flash_hz > 0.0, "it flashes")
			check("LANDS IN %.0f s" % Tuning.CHASE_MISSILE_LEAD in chase.prompt.detail, chase.prompt.detail)
			chase.interceptor.strike(1)
			_tick(chase)
			check_eq(chase.prompt.title, "LEAD IT INTO LANE 2", variant)
			check("GET OUT IN" in chase.prompt.detail, chase.prompt.detail)
			check_eq(_until(chase, "NOW"), "GET OUT OF LANE 2 NOW", variant)
			for i in roundi(react / DT):
				_tick(chase)
			chase.send("lane_left")
			for i in roundi(4.0 / DT):
				_tick(chase)
			check_eq(chase.rules.pursuer_hits, 1, "%s, %.1f s late: missed" % [variant, react])
			check_eq(chase.rules.rover_hits, 0, "%s, %.1f s late: rover caught" % [variant, react])
			chase.free()
			Link.reset(0.0)


func test_it_says_speed_up_while_the_echo_gains_and_stops_once_the_rover_does() -> void:
	for variant: String in ["pursuit", "encounter"]:
		var chase := _start(variant)
		_until(chase, "PRESS 1")
		for i in roundi(20.0 / DT):
			if chase.speed_prompt.title != "":
				break
			_tick(chase)
		check_eq(chase.speed_prompt.title, "PRESS W: SPEED UP", variant)
		check(chase.speed_prompt.flash_hz > 0.0, "it flashes")
		chase.send("speed_up")
		_tick(chase)
		check_eq(chase.speed_prompt.title, "", "still asking with the command on its way")
		var gap: float = chase.rules.gap
		for i in roundi(3.0 / DT):
			_tick(chase)
		check(chase.rules.gap > gap + 0.5, "%s: %.1f -> %.1f" % [variant, gap, chase.rules.gap])
		chase.free()
		Link.reset(0.0)


func test_speeding_up_after_the_call_does_not_spoil_the_strike() -> void:
	for command: String in ["speed_up", "slow_down"]:
		var chase := _start("pursuit")
		_until(chase, "PRESS 1")
		chase.interceptor.strike(1)
		chase.send(command)
		_until(chase, "NOW")
		chase.send("lane_left")
		for i in roundi(4.0 / DT):
			_tick(chase)
		check_eq(chase.rules.pursuer_hits, 1, command)
		check_eq(chase.rules.rover_hits, 0, command)
		chase.free()
		Link.reset(0.0)


func test_it_teaches_the_keys_once() -> void:
	var chase := _start("pursuit")
	_until(chase, "PRESS")
	check(HUD.is_teaching(), "no teach beat")
	chase.free()
	check(not HUD.is_teaching() and not tree.paused, "left paused")
	Link.reset(0.0)
	chase = _start("pursuit")
	_until(chase, "PRESS")
	check(not HUD.is_teaching(), "taught twice")
	chase.free()
