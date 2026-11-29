extends "res://tests/TestCase.gd"
## The Earth part of Launch (CB-002 §1.2): countdown, hold SPACE, ignition,
## liftoff, the cut to orbit, the trans-Mars injection burn and the hand-over to
## the tutorial field. Stepped by hand.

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
	_tick(DT)
	check_eq(earth._feed.quality, 1.0, "native at Earth")
	check_eq(launch._feed.quality, 1.0, "and so is the HUD's camera tag")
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


func test_each_countdown_number_is_called_on_its_own_second() -> void:
	_start()
	var at := {}
	var seen := func(id: String, _late: float) -> void: at[id] = earth.count
	Link.radio_arrived.connect(seen)
	_tick(Tuning.EARTH_COUNT_S - 3.5)
	Link.radio_arrived.disconnect(seen)
	check(at.has("launch_e_t5") and at.has("launch_e_t4"), "five and four")
	if at.has("launch_e_t5") and at.has("launch_e_t4"):
		check_near(at["launch_e_t5"], -5.0, 2.0 * DT, "five at T-5")
		check_near(at["launch_e_t4"] - at["launch_e_t5"], 1.0, DT * 0.5, "exactly a second apart")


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


func test_releasing_after_liftoff_is_fine_and_the_cut_ends_in_orbit() -> void:
	_start()
	_space(true)
	_tick(Tuning.EARTH_COUNT_S + 1.0)
	_space(false)
	_tick(0.5)
	check_eq(earth.phase, "ascent", "still climbing")
	check(earth.altitude > 1.0, "off the pad")
	check(earth.on_pad(), "pad cameras")
	_tick(float(earth.beats["high"]))
	check(not earth.on_pad() and earth._world == null, "cut to the high cameras")
	check(earth._orbit.is_inside_tree(), "orbit world shown")
	_tick(float(earth.beats["end"]))
	check_eq(earth.phase, "tmi", "waiting in orbit")
	check_eq(earth.engine, 0.0, "engines off in orbit")
	check_near(earth.flight_data().y, 7.8, 0.01, "orbital speed")
	check_eq(earth._overlay.prompt, "Start burn toward Mars", "asks for the burn")
	_tick(20.0)
	check_eq(launch._phase, "earth", "waits for the player")


func test_the_cut_is_45_to_60_s_after_liftoff() -> void:
	var length: float = Tuning.EARTH_BEATS["end"]
	check(length >= 45.0 and length <= 60.0, "full cut %.0f s" % length)
	for beats: Dictionary in [Tuning.EARTH_BEATS, Tuning.EARTH_BEATS_DEMO]:
		var last := 0.0
		for id: String in ["high", "maxq", "meco", "sep", "ses", "upper", "seco", "orbit", "end"]:
			check(beats[id] > last, "%s after the one before" % id)
			last = beats[id]


func test_the_mission_clock_jumps_to_believable_times_at_each_cut() -> void:
	_start()
	check_eq(earth._overlay.clock_text, "T−00:00:20", "counting down")
	_space(true)
	_tick(Tuning.EARTH_COUNT_S + float(earth.beats["meco"]) + Tuning.EARTH_DISSOLVE_S)
	check_near(earth.mission_time(), Tuning.EARTH_MET["staging"] + Tuning.EARTH_DISSOLVE_S, 0.2, "staging")
	_tick(float(earth.beats["end"]))
	check_eq(earth.phase, "tmi", "in orbit")
	check(earth.mission_time() >= Tuning.EARTH_MET["tmi"], "orbits later at the burn")
	check(earth._overlay.clock_text.begins_with("T+02:4"), earth._overlay.clock_text)


func test_the_clock_reads_days_in_transit() -> void:
	check_eq(EarthLaunch.clock_string(160.4), "T+00:02:40", "minutes")
	check_eq(EarthLaunch.clock_string(8294400.0), "T+96 d 00:00", "days")


func test_the_burn_display_fades_in_slowly() -> void:
	_to_orbit()
	_tick(DT)
	check(earth._overlay.prompt_alpha < 0.1, "starts invisible")
	_tick(Tuning.EARTH_TMI_FADE_S * 1.5)
	check_near(earth._overlay.prompt_alpha, 1.0, 0.001, "fully shown")


func test_a_space_held_since_the_pad_does_not_burn() -> void:
	_start()
	_space(true)
	_tick(Tuning.EARTH_COUNT_S + float(earth.beats["end"]) + 3.0)
	check_eq(earth.phase, "tmi", "in orbit")
	check_eq(earth.burn, 0.0, "no burn until a new press")


func test_burning_into_the_green_leaves_for_mars() -> void:
	_to_orbit()
	_space(true)
	_tick(Tuning.EARTH_TMI_BURN_S)
	check(earth.engine > 0.0, "engine burning")
	_space(false)
	check_eq(earth.phase, "coast", "good burn")
	check(earth.burn >= Tuning.EARTH_TMI_GREEN.x and earth.burn <= Tuning.EARTH_TMI_GREEN.y,
		"in the green (%.2f)" % earth.burn)
	_tick(Tuning.EARTH_TMI_COAST_S + 0.2)
	check_eq(earth.phase, "transit", "the transit card")
	check(earth._overlay.transit > 0.0, "card shown")
	check(earth.mission_time() > 86400.0, "days have passed")
	_tick(Tuning.EARTH_TRANSIT_S)
	check_eq(launch._phase, "field", "the tutorial field took over")
	check(launch._earth == null and launch._feed.visible, "Earth gone, the field's feed shows")
	check(launch.is_flying(), "flying")
	check_near(launch._feed.quality, Tuning.FIELD_QUALITY.x, 0.05, "the camera has weakened")
	check_near(Link.delay, Tuning.LAUNCH_DELAY_CLIMB, 0.05, "the tutorial's first delay")


func test_a_short_burn_can_be_continued() -> void:
	_to_orbit()
	_space(true)
	_tick(Tuning.EARTH_TMI_BURN_S * 0.5)
	_space(false)
	_tick(1.0)
	check_eq(earth.phase, "tmi", "short: still in orbit")
	var so_far := earth.burn
	check_near(so_far, 0.5, 0.02, "half done")
	_space(true)
	_tick(Tuning.EARTH_TMI_BURN_S * 0.5)
	_space(false)
	check_eq(earth.phase, "coast", "finished by the second press")


func test_the_computer_cuts_a_burn_held_too_long() -> void:
	_to_orbit()
	_space(true)
	_tick(Tuning.EARTH_TMI_BURN_S * (Tuning.EARTH_TMI_MAX + 0.1))
	check_eq(earth.phase, "coast", "cut by itself")
	check_near(earth.burn, Tuning.EARTH_TMI_MAX, 0.001, "at the limit")


func test_enter_skips_only_the_cut() -> void:
	_start()
	earth.skip()
	check_eq(earth.phase, "count", "the countdown cannot be skipped")
	_space(true)
	_tick(Tuning.EARTH_COUNT_S + 0.5)
	_space(false)
	earth.skip()
	check_eq(earth.phase, "tmi", "skipped to the burn")
	check(not earth.on_pad(), "in orbit")
	earth.skip()
	check_eq(launch._phase, "earth", "the burn cannot be skipped")


func test_autopilot_flies_the_demo_cut_by_itself() -> void:
	GameState.demo_mode = true
	_start()
	earth.autopilot = true
	var t := 0.0
	while launch._phase == "earth" and t < 60.0:
		_tick(0.25)
		t += 0.25
	check_eq(launch._phase, "field", "reached the tutorial")
	check(t <= 30.0, "demo Earth part takes %.1f s" % t)  # the pad line is heard out
	check(earth == null or not is_instance_valid(earth) or earth.burn <= Tuning.EARTH_TMI_GREEN.y,
		"autopilot burned cleanly")


func test_the_field_leads_to_mars_and_the_launch_ends_in_orbit() -> void:
	var results := []
	_arrive(results)
	check_eq(launch._phase, "arrival", "approaching Mars")
	check(not launch.is_flying() and not launch._feed.visible, "the field is over")
	check_near(Link.delay, Tuning.ARRIVAL_DELAY, 0.001, "arrival delay")
	_arrival_tick(Tuning.ARRIVAL_TRIM_S + Tuning.ARRIVAL_FLIP_S + Tuning.ARRIVAL_BURN_S
		+ Tuning.ARRIVAL_ORBIT_S + 0.5)
	check_eq(results.size(), 1, "finished once, in orbit")
	check(not launch._arrival.on_target, "nobody trimmed: the computer did")
	check_near(launch._arrival.periapsis, Tuning.ARRIVAL_TARGET_KM, 1.0, "captured anyway")


func test_trimming_arrives_after_the_delay() -> void:
	_arrive([])
	var arrival: MarsArrival = launch._arrival
	Link.send({"type": "axis", "x": 0.0, "y": -1.0})
	_arrival_tick(Tuning.ARRIVAL_DELAY * 0.8)
	check_eq(arrival.periapsis, Tuning.ARRIVAL_PERIAPSIS_KM, "not there yet")
	_arrival_tick(Tuning.ARRIVAL_DELAY)
	check(arrival.periapsis < Tuning.ARRIVAL_PERIAPSIS_KM - 50.0, "lowering (%.0f)" % arrival.periapsis)


func test_autopilot_trims_into_the_corridor_in_demo() -> void:
	GameState.demo_mode = true
	_arrive([])
	launch._arrival.autopilot = true
	_arrival_tick(Tuning.ARRIVAL_TRIM_DEMO_S + 0.2)
	check(launch._arrival.on_target, "in the corridor (%.0f km)" % launch._arrival.periapsis)


func _arrive(results: Array) -> void:
	_start()
	launch.finished.connect(func(r: Dictionary) -> void: results.append(r))
	launch.start_tutorial()
	launch._start_arrival()
	launch._arrival.autopilot = false


func _arrival_tick(seconds: float) -> void:
	for i in roundi(seconds / DT):
		if HUD.is_teaching():
			HUD.clear()  # dismiss the beat, as Space would
		Link.advance(DT)
		launch._arrival.step(DT)
		launch._arrival.render()


func _to_orbit() -> void:
	_start()
	_space(true)
	_tick(Tuning.EARTH_COUNT_S + 0.5)
	_space(false)
	earth.skip()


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
