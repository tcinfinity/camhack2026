extends "res://tests/TestCase.gd"
## The dust-storm landing (CB-002 §1.4): the true lander, the touchdown rules,
## the mission over the delayed link and the autopilot. Stepped by hand.

const DT := 1.0 / 60.0
const SCENE := "res://missions/landing/Landing.tscn"

var landing: Node = null
var results: Array[Dictionary] = []
var _touch := Vector3.ZERO


func before() -> void:
	Link.auto_step = false
	GameState.demo_mode = false
	GameState.hull = Tuning.HULL_MAX
	results = []


func after() -> void:
	tree.paused = false
	if landing != null:
		landing.free()
		landing = null
	Link.reset(0.0)
	Link.downlink_scale = 1.0
	Link.auto_step = true
	HUD.clear()
	HUD.set_mode("")
	GameState.demo_mode = false
	GameState.hull = Tuning.HULL_MAX


func test_touchdown_rules() -> void:
	check_eq(LandingSim.judge(1.5, 0.5, 0.05, false), "soft", "gentle, engines cut")
	check_eq(LandingSim.judge(1.5, 0.5, 0.05, true), "hard", "engines still running")
	check_eq(LandingSim.judge(4.5, 0.5, 0.05, false), "hard", "too fast")
	check_eq(LandingSim.judge(1.5, 2.5, 0.05, false), "hard", "sliding")
	check_eq(LandingSim.judge(1.5, 0.5, 0.25, false), "hard", "leaning")
	check_eq(LandingSim.judge(9.0, 0.0, 0.0, false), "crash", "far too fast")
	check_eq(LandingSim.judge(1.0, 5.0, 0.0, false), "crash", "far too much drift")
	check_eq(LandingSim.judge(1.0, 0.0, 0.4, false), "crash", "tips over")


func test_throttle_sets_the_descent_rate_and_cutoff_drops_it() -> void:
	var sim := _calm(100.0)
	var start := sim.vy
	check(start < -5.0 and start > -7.0, "starts at about 6 m/s down (%.1f)" % start)
	sim.apply({"type": "throttle", "on": true})
	_fly(sim, 1.5)
	sim.apply({"type": "throttle", "on": false})
	_fly(sim, 2.0)
	check(sim.vy > start + 3.0, "slower after throttling up (%.1f)" % sim.vy)
	var held := sim.vy
	sim.apply({"type": "throttle", "on": false, "down": true})
	_fly(sim, 1.0)
	check(sim.vy < held - 1.0, "faster after throttling down")
	sim.apply({"type": "cutoff"})
	var before_cut := sim.vy
	_fly(sim, 1.0)
	check_near(sim.vy, before_cut - Tuning.LANDING_GRAVITY, 0.1, "free fall")


func test_tilt_pushes_the_lander_that_way() -> void:
	var sim := _calm(100.0)
	sim.vel = Vector2.ZERO
	sim.apply({"type": "tilt", "x": -1.0, "y": 0.0})
	_fly(sim, 0.5)
	sim.apply({"type": "tilt", "x": 0.0, "y": 0.0})
	_fly(sim, 2.0)
	check(sim.tilt.x < -0.03, "still leaning left (%.2f)" % sim.tilt.x)
	check(sim.vel.x < -0.2, "drifting left (%.2f)" % sim.vel.x)


func test_cutting_high_crashes_and_cutting_low_is_soft() -> void:
	var high := _calm(20.0)
	high.vel = Vector2.ZERO
	high.apply({"type": "cutoff"})
	_fly(high, 10.0)
	check_eq(high.outcome, "crash", "cut at 20 m")
	var low := _calm(0.8)
	low.vel = Vector2.ZERO
	low.vy = -1.2
	low.apply({"type": "cutoff"})
	_fly(low, 2.0)
	check_eq(low.outcome, "soft", "cut just above the ground (%.1f m/s)" % low.touchdown.x)


func test_hands_off_does_not_land_softly() -> void:
	var sim := LandingSim.new()
	_fly(sim, 60.0)
	check(sim.outcome != "soft" and sim.outcome != "", "no free landing: %s" % sim.outcome)


func test_mission_starts_with_the_relay_delay_and_its_own_hud_mode() -> void:
	_start()
	check_near(Link.delay, Tuning.LANDING_DELAY, 0.001, "relay delay")
	check_eq(GameState.camera_tier, Tuning.CAMERA_TIER_START["landing"], "landing camera tier")
	check_near(landing._sim.alt, Tuning.LANDING_START_ALT_M, 0.001, "at the top")


func test_entry_then_prepare_come_before_the_controls() -> void:
	landing = load(SCENE).instantiate()
	tree.root.add_child(landing)
	var entry: MarsEntry = landing._intro
	check(entry != null and entry.phase == "entry", "entry cutscene first")
	check(not landing._layer.visible, "no gauges yet")
	var alt: float = landing._sim.alt
	_key(KEY_E, true)
	_tick(0.5)
	check_eq(Link.in_flight_commands().size(), 0, "no input yet")
	check_eq(landing._sim.alt, alt, "the lander waits")
	_entry_tick(Tuning.ENTRY_S + 0.1)
	check_eq(entry.phase, "prepare", "prepare for landing")
	check(landing._feed.visible and not landing._layer.visible, "over the nose camera")
	_entry_tick(Tuning.ENTRY_PREPARE_S + 0.1)
	check(landing._intro == null, "controls live")
	_tick(0.5)
	check(landing._sim.alt < alt, "descending")


func _entry_tick(seconds: float) -> void:
	for i in roundi(seconds / DT):
		if landing._intro != null:
			landing._intro.step(DT)


func test_commands_reach_the_lander_only_after_the_delay() -> void:
	_start()
	Link.send({"type": "cutoff"})
	_tick(Tuning.LANDING_DELAY - 0.1)
	check(landing._sim.engines, "still running")
	_tick(0.2)
	check(not landing._sim.engines, "cut after the delay")


func test_keys_send_throttle_and_cutoff_commands() -> void:
	_start()
	_key(KEY_SHIFT, true)
	_key(KEY_E, true)
	var sent := Link.in_flight_commands().map(func(e: Dictionary) -> Dictionary: return e["cmd"])
	check_eq(sent.size(), 2, "two commands")
	if sent.size() == 2:
		check(sent[0]["type"] == "throttle" and sent[0]["down"] and not sent[0]["on"], "Shift: throttle down")
		check_eq(sent[1]["type"], "cutoff", "E: cut the engines")


func test_a_crash_restarts_the_descent() -> void:
	_start()
	Link.send({"type": "cutoff"})
	var t := 0.0
	while landing.crashes == 0 and t < 40.0:
		_tick(0.5)
		t += 0.5
	check_eq(landing.crashes, 1, "Earth saw the crash")
	_tick(Tuning.LANDING_RETRY_S + 0.2)
	check(landing._sim.engines and landing._sim.outcome == "", "fresh lander")
	check(landing._sim.alt > Tuning.LANDING_START_ALT_M * 0.8, "back at the top")
	check_eq(results.size(), 0, "not finished")


func test_a_hard_landing_costs_hull_and_finishes() -> void:
	_start()
	landing._sim.alt = 0.5
	landing._sim.vel = Vector2.ZERO
	landing._sim.vy = -4.5
	_tick(Tuning.LANDING_DELAY + Tuning.LANDING_OUTCOME_S + 1.0)
	check_eq(results.size(), 1, "finished")
	check_eq(results[0].get("outcome"), "hard", "outcome")
	check_eq(GameState.hull, Tuning.HULL_MAX - Tuning.LANDING_HARD_DAMAGE, "damage")


func test_earth_sees_nothing_before_the_first_snapshot_arrives() -> void:
	_start()
	Link.downlink_scale = 1.0  # the mission sets 0 (live video); this covers delayed telemetry
	landing._sim.alt = 0.5
	landing._sim.vy = -4.5
	_tick(Tuning.LANDING_DELAY * 0.5)
	check(landing._sim.outcome != "", "down")
	check_eq(landing._seen, "", "not seen yet")


func test_the_verdict_shows_the_real_touchdown_numbers() -> void:
	_start()
	_tick(Tuning.LANDING_DELAY + 0.5)
	landing._sim.alt = 0.5
	landing._sim.vel = Vector2.ZERO
	landing._sim.vy = -4.5
	# A display faster than the snapshots: Earth first sees the touchdown part-way
	# between two of them.
	for i in 1200:
		Link.advance(DT * 0.25)
		landing._physics_process(DT * 0.25)
		landing._process(DT * 0.25)
		if landing._seen != "":
			break
	var want := "%.1f m/s down" % landing._sim.touchdown.x
	check(landing._gauges.verdict_detail.begins_with(want),
		"%s, wanted %s" % [landing._gauges.verdict_detail, want])


func test_autopilot_lands_softly() -> void:
	_autoland()
	check_eq(results[0].get("outcome"), "soft", "normal descent")


func test_autopilot_lands_the_demo_cut_in_about_20_s() -> void:
	GameState.demo_mode = true
	var sent := [0]
	var count := func(_e: Dictionary) -> void: sent[0] += 1
	Link.command_sent.connect(count)
	var t := _autoland()
	Link.command_sent.disconnect(count)
	check(sent[0] < 80, "steers like a player, not every tick (%d commands)" % sent[0])
	print("      autoland: %.1f s, %d commands, touchdown %s" % [t, sent[0], _touch])
	check_eq(results[0].get("outcome"), "soft", "demo descent")
	check(t >= 12.0 and t <= 25.0, "demo takes %.1f s" % t)


func _autoland() -> float:
	_start()
	landing.autopilot = true
	var t := 0.0
	while results.is_empty() and t < 90.0:
		_tick(0.5)
		t += 0.5
		_touch = landing._sim.touchdown
	check_eq(results.size(), 1, "finished")
	if results.is_empty():
		results = [{}]
	check_eq(landing.crashes, 0, "no crash")
	return t


func _calm(alt: float) -> LandingSim:
	var sim := LandingSim.new(alt)
	sim.gusts = false
	return sim


func _fly(sim: LandingSim, seconds: float) -> void:
	for i in roundi(seconds / DT):
		sim.step(DT)


func _start() -> void:
	landing = load(SCENE).instantiate()
	landing.intro = false
	landing.finished.connect(func(r: Dictionary) -> void: results.append(r))
	tree.root.add_child(landing)
	landing.autopilot = false


func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	landing._unhandled_input(event)


func _tick(seconds: float) -> void:
	for i in maxi(roundi(seconds / DT), 1):
		Link.advance(DT)
		landing._physics_process(DT)
		landing._process(DT)
