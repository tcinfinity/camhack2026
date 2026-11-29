extends "res://tests/TestCase.gd"
## The dust-storm landing (CB-002 §1.4): the true lander, the touchdown rules,
## the mission over the delayed link and the autopilot. Stepped by hand.

const DT := 1.0 / 60.0
const SCENE := "res://missions/landing/Landing.tscn"

var landing: Node = null
var results: Array[Dictionary] = []
var _touch := Vector3.ZERO
var _off := 0.0
var _fuel := 0.0
var _held: Array[Key] = []


func before() -> void:
	Link.auto_step = false
	GameState.demo_mode = false
	GameState.hull = Tuning.HULL_MAX
	results = []


func after() -> void:
	tree.paused = false
	for code: Key in _held.duplicate():
		_hold(code, false)
	if landing != null:
		landing.free()
		landing = null
	Link.reset(0.0)
	Tuning.FEED_DELAY = 0.0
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
	check_eq(LandingSim.judge(1.0, 0.0, 0.0, false, Tuning.LANDING_PAD_M + 1.0), "hard", "off the pad")
	check_eq(LandingSim.judge(1.0, 0.0, 0.0, false, Tuning.LANDING_PAD_CRASH_M + 1.0), "crash", "in the rocks")


func test_throttle_is_thrust_against_mars_gravity() -> void:
	var sim := _calm(500.0)
	var hover: float = Tuning.LANDING_GRAVITY / Tuning.LANDING_THRUST
	sim.level = hover
	var held := sim.vy
	_fly(sim, 1.0)
	check_near(sim.vy, held, 0.05, "the hover setting holds the descent rate")
	sim.apply({"type": "throttle", "on": true})
	_fly(sim, 2.0)
	check(sim.level > 0.99 and sim.vy > held + 4.0, "full thrust brakes hard (%.1f)" % sim.vy)
	sim.apply({"type": "cutoff"})
	var before_cut := sim.vy
	_fly(sim, 1.0)
	check_near(sim.vy, before_cut - Tuning.LANDING_GRAVITY, 0.1, "free fall")


func test_full_thrust_all_the_way_runs_dry_and_crashes() -> void:
	var sim := LandingSim.new()
	sim.apply({"type": "throttle", "on": true})
	_fly(sim, 90.0)
	check(sim.flameout and sim.fuel <= 0.0, "out of fuel")
	check_eq(sim.outcome, "crash", "and then it falls")


func test_creeping_down_runs_dry_but_falling_then_braking_does_not() -> void:
	var creep := _calm(Tuning.LANDING_START_ALT_M)
	creep.vel = Vector2.ZERO
	creep.vy = -3.0
	creep.level = Tuning.LANDING_GRAVITY / Tuning.LANDING_THRUST
	_fly(creep, 90.0)
	check(creep.flameout, "a slow, steady descent burns too long")
	var burn := _calm(Tuning.LANDING_START_ALT_M)
	burn.vel = Vector2.ZERO
	burn.level = 0.0
	while burn.outcome == "" and not LandingSim.brake_now(burn.alt, -burn.vy, 0.0):
		burn.step(DT)
	while burn.outcome == "" and burn.vy < -2.0:
		burn.apply({"type": "throttle", "on": true})
		burn.step(DT)
	burn.apply({"type": "throttle", "on": false})
	burn.level = Tuning.LANDING_GRAVITY / Tuning.LANDING_THRUST
	while burn.outcome == "" and burn.alt > 0.8:
		burn.step(DT)
	burn.apply({"type": "cutoff"})
	_fly(burn, 5.0)
	check_eq(burn.outcome, "soft", "suicide burn (%s)" % burn.touchdown)
	check(burn.fuel > 0.0 and not burn.flameout, "with fuel to spare (%.1f)" % burn.fuel)


func test_gusts_change_direction_and_are_announced_first() -> void:
	var sim := LandingSim.new()
	check_eq(sim.next_gust(0.0), {}, "calm, nothing announced yet")
	var warned := sim.next_gust(Tuning.LANDING_GUST_FIRST_S - 1.0)
	check_near(warned.get("in", -1.0), 1.0, 0.001, "seconds until it hits")
	check(Tuning.LANDING_GUST_WARN_S > Tuning.LANDING_DELAY + 0.5, "time to react through the delay")
	check_eq(sim.wind(Tuning.LANDING_GUST_FIRST_S - 0.1), Vector2.ZERO, "not before it is due")
	var first := sim.wind(Tuning.LANDING_GUST_FIRST_S + 1.0)
	var second := sim.wind(Tuning.LANDING_GUST_FIRST_S + sim.gust_period + 1.0)
	check(first.length() > 0.2 and second.length() > 0.2, "both push")
	check(first.normalized().dot(second.normalized()) < 0.0, "from a new side")
	check((warned["push"] as Vector2).is_equal_approx(first), "the warning told the truth")


## CB-003: a hazard leads by at least d + f + 1.5 s, the first one too (#215 6).
func test_every_gust_warning_leaves_time_to_choose_on_a_late_feed() -> void:
	for f: float in [0.0, Tuning.LANDING_DELAY]:
		Tuning.FEED_DELAY = f
		for period: float in [Tuning.LANDING_GUST_PERIOD_S, Tuning.LANDING_GUST_PERIOD_DEMO_S]:
			var sim := LandingSim.new(500.0, 100.0, period)
			var announced := {}   # gust's arrival time -> seconds of warning
			var t := 0.0
			while t < 14.0:
				var next := sim.next_gust(t)
				if not next.is_empty():
					var at := snappedf(t + float(next["in"]), 0.1)
					if not announced.has(at):
						announced[at] = float(next["in"])
						check(sim.wind(at - 0.2).is_equal_approx(sim.wind(at - 0.1)), "blows early, %.1f" % at)
				t += DT
			check(announced.size() >= 2, "gusts announced")
			for at: float in announced:
				check(announced[at] >= Tuning.LANDING_DELAY + f + 1.5 - 2.0 * DT,
					"f %.1f: the gust at %.1f s warned %.2f s ahead" % [f, at, announced[at]])
	Tuning.FEED_DELAY = 0.0


func test_hands_off_a_gust_tips_the_dot_out_of_the_ring_and_off_the_pad() -> void:
	for start_alt: float in [Tuning.LANDING_START_ALT_M, Tuning.LANDING_START_ALT_DEMO_M]:
		var sim := LandingSim.new(start_alt)
		sim.level = Tuning.LANDING_GRAVITY / Tuning.LANDING_THRUST  # just hold the speed
		_fly(sim, Tuning.LANDING_GUST_FIRST_S + 1.5)
		check(sim.tilt.length() > Tuning.LANDING_SOFT.z, "tipped past safe (%.2f)" % sim.tilt.length())
		check(sim.vel.length() > Tuning.LANDING_SOFT.y, "sliding (%.1f m/s)" % sim.vel.length())
		_fly(sim, 4.0)
		check(sim.pos.length() > Tuning.LANDING_PAD_M, "off the pad (%.1f m)" % sim.pos.length())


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


func test_the_gauges_say_when_to_brake_and_which_key_fights_a_gust() -> void:
	check(not LandingSim.brake_now(100.0, 6.0, 0.8), "plenty of height")
	check(LandingSim.brake_now(30.0, 14.0, 0.8), "falling fast near the ground")
	check(not LandingSim.brake_now(1.0, 1.5, 0.8), "already slow")
	check_eq(LandingGauges.key_against(Vector2(0.5, 0.1)), "A", "pushed right, lean left")
	check_eq(LandingGauges.key_against(Vector2(-0.5, 0.1)), "D", "pushed left")
	check_eq(LandingGauges.key_against(Vector2(0.1, 0.5)), "S", "pushed up the screen")


func test_doing_nothing_never_lands_softly() -> void:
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


func test_entry_heating_wraps_the_capsule_and_rises_and_falls() -> void:
	check_near(EntryPlasma.profile(0.0), 0.0, 0.001, "cold at the start")
	check_near(EntryPlasma.profile(0.5), 1.0, 0.001, "peak in the middle")
	check_near(EntryPlasma.profile(1.0), 0.0, 0.001, "cold again in the dust")
	var plasma := EntryPlasma.new()
	var widest := 0.0
	var furthest := 0.0
	for child in plasma.get_children():
		if child is MeshInstance3D:
			var box: AABB = (child as MeshInstance3D).mesh.get_aabb()
			widest = maxf(widest, box.end.x)
			furthest = maxf(furthest, box.end.y)
	check(widest > EntryPlasma.SHIELD_R * 1.3, "the sheath reaches past the shield's edge (%.1f)" % widest)
	check(furthest > 5.0, "and streams back behind the capsule (%.1f)" % furthest)
	plasma.free()
	landing = load(SCENE).instantiate()
	tree.root.add_child(landing)
	var entry: MarsEntry = landing._intro
	_entry_tick(Tuning.ENTRY_S * 0.5)
	entry.render()
	check(entry._plasma.heat > 0.9, "hot half way down")


func _entry_tick(seconds: float) -> void:
	for i in roundi(seconds / DT):
		if landing._intro != null:
			landing._intro.step(DT)


func test_it_pauses_to_teach_at_the_start_and_again_at_the_first_gust() -> void:
	_start()
	landing.lessons = true
	_tick(DT)
	check(HUD.is_teaching() and tree.paused, "paused to teach the controls")
	check_eq(landing.lesson, "landing_teach_fly", "throttle first")
	HUD._teach.proceed()
	check(not tree.paused, "and on")
	while landing._sim.next_gust(landing._sim.time).is_empty():
		check(not HUD.is_teaching(), "nothing more until a gust is announced")
		_tick(0.1)
	_tick(0.1)
	check(HUD.is_teaching(), "paused at the first gust")
	check_eq(landing.lesson, "landing_teach_gust", "how to lean against it")
	check(landing._sim.next_gust(landing._sim.time).get("in", 0.0) > Tuning.LANDING_DELAY, "still time to act")
	HUD._teach.proceed()
	landing._begin()   # a crash retry
	_tick(Tuning.LANDING_GUST_FIRST_S + 1.0)
	check(not HUD.is_teaching(), "each lesson only once")


func test_both_lessons_are_written_in_plain_words() -> void:
	var fly := StoryText.text("radio", "landing_teach_fly")
	for word: String in ["SPACE", "SHIFT", "fuel", " E "]:
		check(fly.contains(word), "the first lesson mentions '%s'" % word)
	check(StoryText.text("radio", "landing_teach_gust").contains("W A S D"), "the second says how to lean")


func test_the_plume_follows_the_throttle_and_dust_rises_near_the_ground() -> void:
	var engines := LanderEngines.new()
	engines.update(0.15, true, 0.0, 0.0)
	var low := engines.plume_length
	engines.update(1.0, true, 0.0, 0.0)
	check(engines.plume_length > low * 2.0, "much longer at full thrust (%.2f, %.2f)" % [low, engines.plume_length])
	check(not engines.is_dusty(), "no dust high up")
	engines.update(0.6, true, 0.8, 0.0)
	check(engines.is_dusty(), "dust curls up near the ground")
	engines.update(0.6, false, 0.8, 0.0)
	check_near(engines.plume_length, 0.0, 0.001, "no flame with the engines off")
	check(not engines.is_dusty(), "and nothing stirs the dust")
	engines.free()


func test_commands_reach_the_lander_only_after_the_delay() -> void:
	_start()
	Link.send({"type": "cutoff"})
	_tick(Tuning.LANDING_DELAY - 0.1)
	check(landing._sim.engines, "still running")
	_tick(0.2)
	check(not landing._sim.engines, "cut after the delay")


func test_keys_send_throttle_and_cutoff_commands() -> void:
	_start()
	_hold(KEY_SHIFT, true)
	_tick(DT)
	_key(KEY_E, true)
	var sent := Link.in_flight_commands().map(func(e: Dictionary) -> Dictionary: return e["cmd"])
	check_eq(sent.size(), 2, "two commands")
	if sent.size() == 2:
		check(sent[0]["type"] == "throttle" and sent[0]["down"] and not sent[0]["on"], "Shift: throttle down")
		check_eq(sent[1]["type"], "cutoff", "E: cut the engines")


## #215 7: the throttle and tilt follow the keys as they are, whatever events
## the paused or restarting lander missed.
func test_a_key_let_go_while_paused_does_not_stick() -> void:
	_start()
	_hold(KEY_SPACE, true)
	_hold(KEY_A, true)
	_tick(Tuning.LANDING_DELAY + 0.2)
	check_eq(landing._sim.throttle_input, 1, "thrusting")
	check_eq(landing._sim.tilt_input.x, -1.0, "leaning")
	tree.paused = true   # the Esc menu
	_hold(KEY_SPACE, false)
	_hold(KEY_A, false)
	tree.paused = false
	_tick(Tuning.LANDING_DELAY + 0.2)
	check_eq(landing._sim.throttle_input, 0, "throttle stuck")
	check_eq(landing._sim.tilt_input, Vector2.ZERO, "tilt stuck")


func test_keys_held_through_a_crash_retry_still_work() -> void:
	_start()
	_hold(KEY_SPACE, true)
	_hold(KEY_D, true)
	_tick(0.2)
	landing._begin()   # the retry
	_tick(Tuning.LANDING_DELAY + 0.2)
	check_eq(landing._sim.throttle_input, 1, "held SPACE gone dead")
	check_eq(landing._sim.tilt_input.x, 1.0, "held D gone dead")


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
	Tuning.FEED_DELAY = Tuning.LANDING_DELAY  # a late picture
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
	check_eq(results[0].get("outcome"), "soft", "normal descent (%s, %.1f m off)" % [_touch, _off])


func test_autopilot_lands_the_demo_cut_in_about_20_s() -> void:
	GameState.demo_mode = true
	var sent := [0]
	var count := func(_e: Dictionary) -> void: sent[0] += 1
	Link.command_sent.connect(count)
	var t := _autoland()
	Link.command_sent.disconnect(count)
	check(sent[0] < 80, "steers like a player, not every tick (%d commands)" % sent[0])
	print("      autoland: %.1f s, %d commands, touchdown %s, %.1f m off, fuel %.1f" % [t, sent[0], _touch, _off, _fuel])
	check_eq(results[0].get("outcome"), "soft", "demo descent")
	check(t >= 12.0 and t <= 22.0, "demo takes %.1f s" % t)


func _autoland() -> float:
	_start()
	landing.autopilot = true
	var t := 0.0
	while results.is_empty() and t < 90.0:
		_tick(0.5)
		t += 0.5
		_touch = landing._sim.touchdown
		_off = landing._sim.pos.length()
		_fuel = landing._sim.fuel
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
	landing.lessons = false
	landing.finished.connect(func(r: Dictionary) -> void: results.append(r))
	tree.root.add_child(landing)
	landing.autopilot = false


## Presses or lets go of a key as the keyboard would, so Input knows its state.
func _hold(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	_held.erase(code)
	if pressed:
		_held.append(code)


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
