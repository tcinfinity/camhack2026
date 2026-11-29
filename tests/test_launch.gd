extends "res://tests/TestCase.gd"
## Launch mission: rocket simulation and the scene end to end (stepped by hand).

const DT := 1.0 / 60.0
const SCENE := "res://missions/launch/Launch.tscn"

var launch: Node = null
var result := {}
var done := false
var bot := false   # steer away from incoming rocks (see _bot_step)
var human := false # like bot, but as a person would (see _human_step)
var _human_seen: Array = []     # [time, displayed pos, rock positions] snapshots
var _human_next_key := 0.0
var _now := 0.0


func before() -> void:
	Link.auto_step = false
	GameState.demo_mode = false


func after() -> void:
	tree.paused = false   # a teach beat pauses the tree once HUD.teach is real
	if launch != null:
		launch.free()
		launch = null
	Tuning.FEED_DELAY = 0.0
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


func test_release_anywhere_in_the_drawn_band_lifts_off() -> void:
	# Let go when the throttle shows each point of the band; the release reaches
	# the rocket one tick later, as at delay 0.
	var level := Tuning.LAUNCH_GREEN_MIN
	while level <= Tuning.LAUNCH_GREEN_MAX:
		var rocket := LaunchRocket.new()
		rocket.apply({"type": "throttle", "on": true})
		while rocket.throttle < level:
			rocket.step(DT)
		rocket.step(DT)
		rocket.apply({"type": "throttle", "on": false})
		check(rocket.launched, "release at %.2f lifts off" % level)
		level += 0.01


func test_release_inside_the_drawn_green_band_lifts_off() -> void:
	# Worker C, issue #45 finding 1; reads what the gauge draws.
	_start()
	_tick(0.5)
	Link.send({"type": "throttle", "on": true})
	var shown_top := Tuning.LAUNCH_GREEN_MAX - 0.03  # clearly green on the gauge
	for i in roundi(3.0 / DT):
		_tick(DT)
		if launch._gauge.level >= shown_top:
			Link.send({"type": "throttle", "on": false})
			break
	_tick(0.5)
	check(launch._rocket.launched, "letting go while the gauge shows green lifts off")


func test_gauge_shows_the_true_throttle_before_liftoff() -> void:
	_start()
	Link.send({"type": "throttle", "on": true})
	_tick(0.9)
	check_near(launch._gauge.level, launch._rocket.throttle, 0.001, "gauge = TRUE throttle")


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


func test_rock_crossing_the_true_rocket_hits_it() -> void:
	var field := LaunchField.new()
	tree.root.add_child(field)
	var rocket := LaunchRocket.new()
	rocket.launched = true
	field.mode = "asteroids"
	field.step(DT, rocket)               # spawns one rock
	var rock: Dictionary = field.rocks[0]
	rock["pos"] = Vector3(0.0, 0.0, -1.0)
	field.mode = ""
	field.step(0.1, rocket)
	check_eq(rocket.hull, Tuning.HULL_MAX - 1, "hit at the true position")
	rock = {"node": Node3D.new(), "pos": Vector3(3.0, 0.0, -1.0), "radius": 0.5, "track": -1,
		"crossed": false}
	field.add_child(rock["node"])
	field.rocks.append(rock)
	field.step(0.1, rocket)
	check_eq(rocket.hull, Tuning.HULL_MAX - 1, "a miss beside the rocket")
	field.free()


func test_close_rock_blocks_glitches_far_rock_does_not() -> void:
	_start()
	_liftoff()
	var glitch: Node = launch._feed.glitch
	var far := {"node": Node3D.new(), "pos": Vector3(Tuning.LAUNCH_BOX.x, 0.0, -20.0),
		"radius": 0.5, "track": -1, "crossed": false}
	launch._field.add_child(far["node"])
	launch._field.rocks.append(far)
	_tick(DT)
	check(glitch.can_glitch() or glitch._banner_final_second(), "a far rock does not block")
	var near := far.duplicate()
	near["node"] = Node3D.new()
	near["pos"] = Vector3(0.0, 0.0, -0.6 * Tuning.LAUNCH_ROCK_SPEED)   # 0.6 s out, straight at us
	launch._field.add_child(near["node"])
	launch._field.rocks.append(near)
	_tick(DT)
	check(not glitch.can_glitch(), "a close rock under 1 s away blocks glitches")


func test_no_true_position_outline_or_telemetry_tag_on_a_live_feed() -> void:
	_start()
	launch.start_tutorial()
	_tick(0.5)
	check(not launch._helper.visible, "the outline would sit on the ship")
	await tree.process_frame
	check(not HUD.teach_rect("telemetry_tag").has_area(), "no T-x.x s on a live picture")


func test_helper_turns_off_when_the_radio_line_arrives() -> void:
	Tuning.FEED_DELAY = 0.5
	GameState.demo_mode = true
	bot = true
	_start()
	_liftoff()
	_tick(0.5)
	check(launch._helper.visible, "helper on in the climb")
	while not launch._predictor_line_sent and not done:
		_tick(DT)
	check(launch._helper.visible, "still on right after the line is sent")
	_tick(Tuning.FEED_DELAY + 0.1)
	check(not launch._helper.visible, "off once the line has arrived")


func test_hull_breach_restarts_the_field() -> void:
	_start()
	_liftoff()
	_tick(_climb_s() + 0.5)
	check_eq(launch._phase, "field", "in the field")
	var field_t_before: float = launch._phase_t
	for i in Tuning.HULL_MAX:
		launch._rocket.damage()
	_tick(Link.delay + 0.2)
	check(launch._restart_in >= 0.0, "restart once Earth sees the breach")
	_tick(Tuning.LAUNCH_RESTART_S + 0.1)
	check_eq(launch._phase, "field", "back at the start of the field")
	check(launch._phase_t < field_t_before + Tuning.LAUNCH_RESTART_S,
		"field timer restarted (%.2f)" % launch._phase_t)
	check_eq(launch._rocket.hull, Tuning.HULL_MAX, "hull restored")
	check(launch._hits >= Tuning.HULL_MAX, "hits counted")


func test_demo_launch_is_under_60_s() -> void:
	GameState.demo_mode = true
	bot = true
	_start()
	_liftoff()
	_tick(60.0)
	check(done, "finished")
	check(result.get("time", 0.0) < 60.0, "time %.1f s" % result.get("time", 0.0))
	check(result.get("hits", 99) < Tuning.HULL_MAX, "completable without a breach (%d hits)"
		% result.get("hits", 99))
	check_eq(result.get("next", ""), "Next stop: Mars. Delay: 2 seconds.", "end card line")


## Hits a person takes: the whole --demo and normal launch with the human model
## and four seeds. It is the tutorial: up to the blind stretch, no hit in the
## demo and at most one normally (the stretch has its own sweep below).
func test_field_is_dodgeable_by_a_person() -> void:
	for demo: bool in [true, false]:
		for seed_i in 4:
			GameState.demo_mode = demo
			human = true
			_human_seen.clear()
			_human_next_key = 0.0
			_start()
			launch._field.rng.seed = 100 + seed_i
			_liftoff()
			var hits := 0
			for i in roundi(240.0 / DT):
				var hull: int = launch._rocket.hull
				_tick(DT)
				if launch._phase != "field" or launch._phase_t < _blind_at():
					hits += maxi(hull - launch._rocket.hull, 0)
			var allowed := 0 if demo else 1
			check(done and hits <= allowed, "demo=%s seed=%d: %d hits, at most %d allowed"
				% [demo, seed_i, hits, allowed])
			launch.free()
			launch = null
			Link.reset(0.0)
	human = false


func test_pilot_accessors() -> void:
	_start()
	check(not launch.is_flying(), "not flying on the pad")
	_liftoff()
	check(launch.is_flying(), "flying after liftoff")
	check_near(launch.throttle(), launch._rocket.throttle, 0.0001, "throttle")
	check_eq(launch.true_rocket_pos(), launch._rocket.pos, "true position")
	_tick(_climb_s() + 1.5)
	var rocks: Array[Dictionary] = launch.incoming_rocks()
	check(rocks.size() > 0, "rocks in the field")
	for rock in rocks:
		check(rock.has("pos") and rock.has("radius") and rock.has("crossed"), "rock keys")
	rocks[0]["pos"] = Vector3(99, 99, 99)
	check(launch._field.rocks[0]["pos"] != Vector3(99, 99, 99), "copies, not the live rocks")


func test_telemetry_tag_hangs_clear_of_the_rocket() -> void:
	_start()
	_tick(0.2)
	var a: Vector3 = launch._tag_anchor.position
	var r: Vector3 = launch._rocket_view.position
	check(absf(a.x - r.x) >= 1.5, "beside the rocket on the pad")
	_liftoff()
	_tick(Tuning.LAUNCH_PITCH_S + 0.5)
	a = launch._tag_anchor.position
	r = launch._rocket_view.position
	check(r.y - a.y >= 1.2, "below the rocket in flight")


func test_objective_per_phase() -> void:
	_start()
	var obj: Node = HUD._objective
	check_eq(obj._text.text, "Lift off: let go in the green", "pad text")
	check_eq(obj._progress, -1.0, "no progress line on the pad")
	check_eq(obj._detail.text, "Hull 3 / 3", "hull detail")
	_liftoff()
	_tick(_climb_s() * 0.5)
	check_eq(obj._text.text, "Climb out through the debris", "climb text")
	check_near(obj._progress, launch._phase_t / _climb_s(), 0.01, "share of the climb")


# --- CB-002 §1.3: the slow tutorial field ------------------------------------

func test_start_tutorial_works_from_anywhere() -> void:
	Tuning.FEED_DELAY = 0.5        # the outline shows only on a late picture
	_start()                       # sitting on the pad
	_tick(0.5)
	launch.start_tutorial()        # the entry point for the cutscene / TMI before it
	_tick(0.2)
	check_eq(launch._phase, "field", "in the field")
	check(launch.is_flying() and launch._rocket.launched, "ship under way")
	check_near(Link.delay, Tuning.LAUNCH_DELAY_CLIMB, 0.05, "starts at 0.2 s")
	check(not launch._gauge.visible and not launch._pad.visible, "no pad or gauge")
	check(launch._helper.visible, "true-position outline on")


func test_delay_ramps_from_0_2_to_1_0_through_the_field() -> void:
	_start()
	launch.start_tutorial()
	var start: float = Link.delay
	launch._field.hold_s = 999.0   # no rocks: a breach would restart the ramp
	_tick(launch._field_s * 0.5)
	var middle: float = Link.delay
	_tick(launch._field_s * 0.4)
	check_near(start, 0.2, 0.01, "start")
	check(middle > 0.4 and middle < 0.9, "ramping, %.2f s half way" % middle)
	check_near(Link.delay, Tuning.LAUNCH_DELAY_FIELD, 0.01, "1.0 s near the end")


func test_teach_beats_in_order_once_and_only_one_in_demo() -> void:
	_start()
	launch.start_tutorial()
	for i in 5:
		launch._teach.update(float(LaunchTeach.BEATS[i]["at"]), launch._field, launch._rocket)
		HUD.clear()  # dismiss the beat, as Space would
	launch._teach.update(99.0, launch._field, launch._rocket)
	var shown: Array[String] = launch._teach.shown
	check_eq(shown, ["delay", "packet_line", "status_light", "queue", "queue", ""] as Array[String],
		"the five beats of CB-002 and the crosshair")
	HUD.clear()
	launch._restart()
	launch._teach.update(99.0, launch._field, launch._rocket)
	check_eq(launch._teach.shown.size(), 6, "not repeated after a checkpoint restart")
	HUD.clear()
	var demo := LaunchTeach.new(true)
	demo.update(99.0, launch._field, launch._rocket)
	HUD.clear()
	demo.update(199.0, launch._field, launch._rocket)
	check_eq(demo.shown.size(), 1, "one beat in --demo")


func test_easy_rock_is_dodged_by_steering_when_it_appears() -> void:
	_start()
	launch.start_tutorial()
	launch._field.hold_s = 99.0
	_tick(float(LaunchTeach.BEATS[-1]["at"]) + 0.1)   # the last beat: the rock appears
	check(launch._teach.finished(), "all beats shown")
	var rocks: Array[Dictionary] = launch.incoming_rocks()
	check_eq(rocks.size(), 1, "one easy rock in a calm sky")
	if rocks.size() == 1:
		var aim := Vector2(rocks[0]["pos"].x, rocks[0]["pos"].y)
		check(aim.distance_to(launch.true_rocket_pos()) < 1.5, "aimed at the ship")
	_tick(1.0)                                 # a relaxed reaction
	launch.send_axis(Vector2(1.0, 0.0))
	_tick(0.8)
	launch.send_axis(Vector2.ZERO)
	_tick(6.0)
	check_eq(launch._rocket.hull, Tuning.HULL_MAX, "dodged")


# --- Playtest amendments: longer field, Mars ahead --------------------------

func test_field_is_90_s_with_a_15_s_blind_end_and_40_and_12_in_demo() -> void:
	check_eq(Tuning.LAUNCH_FIELD_S, 90.0, "full game")
	check_eq(Tuning.LAUNCH_FIELD_DEMO_S, 40.0, "--demo")
	check_eq(Tuning.LAUNCH_BLIND_S, 15.0, "the last stretch")
	check_eq(Tuning.LAUNCH_BLIND_DEMO_S, 12.0, "--demo")
	check(Tuning.LAUNCH_FIELD_DEMO_S - 30.0 <= 10.0, "adds at most 10 s to the demo")


func test_teach_beats_are_spread_out_and_leave_room_for_rocks() -> void:
	for i in range(1, LaunchTeach.BEATS.size()):
		check(float(LaunchTeach.BEATS[i]["at"]) - float(LaunchTeach.BEATS[i - 1]["at"]) >= 4.0,
			"beat %d has room" % i)
	var calm := LaunchTeach.new(false).calm_s()
	check(calm > 20.0 and calm < Tuning.LAUNCH_FIELD_S * 0.4, "calm %.0f s" % calm)


func test_mars_is_called_and_grows_at_the_end_of_the_field() -> void:
	for demo: bool in [false, true]:
		GameState.demo_mode = demo
		var field := LaunchField.new()
		tree.root.add_child(field)
		var rocket := LaunchRocket.new()
		rocket.launched = true
		field.mode = "asteroids"
		var length := 40.0 if demo else 90.0
		var approach := 18.0 if demo else 30.0   # called before the blind stretch
		_step_field(field, rocket, length - approach - 0.5)
		check(not field.mars_called, "demo=%s: not yet" % demo)
		var small: float = field.mars.scale.x
		_step_field(field, rocket, 1.0)
		check(field.mars_called, "demo=%s: Houston calls Mars" % demo)
		_step_field(field, rocket, approach)
		check(field.mars.scale.x > small * 4.0, "demo=%s: Mars grows" % demo)
		check_near(field.mars.scale.x, MarsPlanet.END_RADIUS, 0.01, "ends at the defined size")
		check_eq(field.mars.position, MarsPlanet.END_POS, "and place")
		check(field.rocks.is_empty(), "demo=%s: clear sky at the end" % demo)
		field.clear()
		check(not field.mars_called, "restart calls it again")
		check_near(field.mars.scale.x, MarsPlanet.START_RADIUS, 0.01, "and Mars is far again")
		field.free()


func test_scenery_stays_out_of_the_steering_box() -> void:
	var field := LaunchField.new()
	tree.root.add_child(field)
	check(field.scenery_positions().size() > 0, "there is scenery")
	for at: Vector3 in field.scenery_positions():
		if Vector2(at.x, at.y).length() < Tuning.LAUNCH_SCENERY_CLEAR_M:
			check(false, "scenery rock at %s could be mistaken for a threat" % at)
			break
	field.free()


func test_asteroid_shapes_match_their_hit_radius() -> void:
	for variant in AsteroidMesh.VARIANTS:
		var mesh := AsteroidMesh.get_mesh(variant)
		var verts: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var total := 0.0
		var far := 0.0
		for v in verts:
			total += v.length()
			far = maxf(far, v.length())
		check_near(total / verts.size(), 0.5, 0.01, "mean radius of variant %d" % variant)
		check(far < 0.7, "no long spikes (%.2f)" % far)


# Timothy: a gentle first stretch, then a clear ramp in rate and count.
func test_asteroids_start_gently_then_ramp_in_rate_and_count() -> void:
	for demo: bool in [false, true]:
		GameState.demo_mode = demo
		var ramp: Vector2 = Tuning.pick(Tuning.LAUNCH_RAMP_S, Tuning.LAUNCH_RAMP_DEMO_S)
		var waves := _field_waves(0.0 if demo else LaunchTeach.new(false).calm_s())
		var gentle := waves.filter(func(w: Array) -> bool: return w[0] < ramp.x)
		var rush := waves.filter(func(w: Array) -> bool: return w[0] >= ramp.y and w[0] < _blind_at())
		check(gentle.size() >= 3 and rush.size() >= 3, "demo=%s: both stretches (%d, %d waves)"
			% [demo, gentle.size(), rush.size()])
		check(gentle.all(func(w: Array) -> bool: return w[1].size() == 1), "one rock at a time at first")
		check(rush.all(func(w: Array) -> bool: return w[1].size() == 2), "two at a time at the end")
		var slow: float = gentle[1][0] - gentle[0][0]
		var fast: float = rush[1][0] - rush[0][0]
		check(fast < slow * 0.65, "demo=%s: %.1f s apart at first, %.1f s at the end" % [demo, slow, fast])
		for wave: Array in rush:
			var apart: float = (wave[1][0] as Vector2).distance_to(wave[1][1])
			check(apart >= Tuning.LAUNCH_PAIR_GAP_M - 0.01, "pair leaves room (%.1f m)" % apart)


## Fair under the command delay: a rock is seen in time to answer it.
func test_every_rock_is_warned_of_in_time() -> void:
	var warning := Tuning.LAUNCH_SPAWN_Z / Tuning.LAUNCH_ROCK_SPEED_BLIND
	check(warning >= Tuning.LAUNCH_DELAY_FIELD + 2.0, "%.1f s of warning" % warning)


# Timothy: ~15 s more at the end, telemetry off, harder and faster still.
func test_the_last_stretch_rises_past_the_rush_in_rate_count_and_speed() -> void:
	for demo: bool in [false, true]:
		GameState.demo_mode = demo
		var ramp: Vector2 = Tuning.pick(Tuning.LAUNCH_RAMP_S, Tuning.LAUNCH_RAMP_DEMO_S)
		var waves := _field_waves(0.0 if demo else LaunchTeach.new(false).calm_s())
		var rush := waves.filter(func(w: Array) -> bool: return w[0] >= ramp.y and w[0] < _blind_at())
		var blind := waves.filter(func(w: Array) -> bool: return w[0] >= _blind_at())
		check(blind.size() >= (4 if demo else 6), "demo=%s: %d waves in the stretch" % [demo, blind.size()])
		if blind.size() < 3:
			continue
		var rush_gap: float = rush[1][0] - rush[0][0]
		var last_gap: float = blind[-1][0] - blind[-2][0]
		check(last_gap < rush_gap - (0.1 if demo else 0.15),   # demo: less time to close up
			 "demo=%s: %.2f s apart, then %.2f s" % [demo, rush_gap, last_gap])
		check_eq(blind[-1][1].size(), 3, "demo=%s: three at a time by the end" % demo)
		check(blind[-1][2] > Tuning.LAUNCH_ROCK_SPEED + 1.5, "demo=%s: faster (%.1f m/s)" % [demo, blind[-1][2]])
		check(rush[-1][2] == Tuning.LAUNCH_ROCK_SPEED, "demo=%s: speed unchanged before" % demo)
		for i in range(1, blind.size()):
			check(blind[i][2] >= blind[i - 1][2], "never slows")
		for wave: Array in blind:
			var at: Array = wave[1]
			for i in at.size():
				for j in i:
					check((at[i] as Vector2).distance_to(at[j]) >= Tuning.LAUNCH_PAIR_GAP_M - 0.01,
						"room between the rocks of a wave")


func test_houston_warns_then_the_crosshair_flickers_off() -> void:
	for demo: bool in [false, true]:
		GameState.demo_mode = demo
		_start()
		var heard: Array[String] = []
		var note := func(id: String, _late: float) -> void: heard.append(id)
		Link.radio_arrived.connect(note)
		launch.start_tutorial()
		_jump_to(_blind_at() - 0.5)
		_tick(0.3)
		check(launch._reticle.visible, "demo=%s: crosshair still on" % demo)
		check(not heard.has("launch_targeting_off"), "not warned yet")
		_tick(0.3)
		check(heard.has("launch_targeting_off"), "demo=%s: Houston warns" % demo)
		var on := 0
		var off := 0
		for i in roundi(Tuning.LAUNCH_RETICLE_FLICKER_S / DT) - 8:
			_tick(DT)
			if launch._reticle.visible:
				on += 1
			else:
				off += 1
		check(on > 5 and off > 5, "demo=%s: flickers (%d on, %d off)" % [demo, on, off])
		_tick(0.5)
		for i in 120:
			_keep_hull()
			_tick(DT)
			check(not launch._reticle.visible, "demo=%s: off for good" % demo)
		check_eq(heard.count("launch_targeting_off"), 1, "said once")
		launch.start_tutorial()   # the checkpoint
		_tick(0.2)
		check(launch._reticle.visible, "demo=%s: back after a restart" % demo)
		Link.radio_arrived.disconnect(note)
		launch.free()
		launch = null
		Link.reset(0.0)
	check(RadioLines.text("launch_targeting_off") != "launch_targeting_off", "the line is written")


func test_crosshair_and_glitch_guard_use_a_rocks_own_speed() -> void:
	var rock := {"pos": Vector3(0.0, 0.0, -32.0), "radius": 0.6, "crossed": false, "speed": 16.0}
	var field := LaunchField.new()
	field.rocks.append(rock)
	check_near(field.next_arrival_in(Vector2.ZERO), 2.0, 0.001, "2 s away")
	var path := PackedVector2Array()
	for i in 130:   # the ship sits at the rock's line for a little over 2 s, then leaves
		path.append(Vector2.ZERO)
	for i in 120:
		path.append(Vector2(5.0, 0.0))
	check(LaunchReticle._blocked(path, [rock] as Array[Dictionary]), "met at 2.0 s, not at 2.46 s")
	field.rocks.clear()
	field.free()


func test_the_delay_is_already_full_when_the_crosshair_goes() -> void:
	_start()
	launch.start_tutorial()
	launch._field.hold_s = 999.0
	_tick(_blind_at() - 1.0)
	check_near(Link.delay, Tuning.LAUNCH_DELAY_FIELD, 0.01, "no new delay to learn while blind")


## Every rock can be dodged, wherever the ship is: each wave of the stretch has
## a clear spot close enough to reach before the next wave, and is seen in time.
func test_every_wave_of_the_last_stretch_can_be_dodged_from_anywhere() -> void:
	const REACH_M := 4.5   # under 0.75 s of steering; waves are over 1.3 s apart
	var box := Tuning.LAUNCH_BOX
	var spots: Array[Vector2] = []
	for ix in 25:
		for iy in 15:
			spots.append(Vector2(lerpf(-box.x, box.x, ix / 24.0), lerpf(-box.y, box.y, iy / 14.0)))
	for seed_i in 40:
		GameState.demo_mode = seed_i % 2 == 1
		var field := _stretch_field(500 + seed_i)
		var rocket := LaunchRocket.new()
		rocket.launched = true
		var seen := {}
		while field._t < float(Tuning.pick(Tuning.LAUNCH_FIELD_S, Tuning.LAUNCH_FIELD_DEMO_S)):
			rocket.hull = Tuning.HULL_MAX
			rocket.pos = spots[(seed_i * 37 + int(field._t)) % spots.size()]   # aim moves about
			field.step(DT, rocket)
			var wave: Array = field.rocks.filter(func(r: Dictionary) -> bool:
				return not seen.has(r["node"].get_instance_id()))
			if wave.is_empty():
				continue
			for r: Dictionary in wave:
				seen[r["node"].get_instance_id()] = true
			var clear := spots.filter(func(c: Vector2) -> bool:
				return wave.all(func(r: Dictionary) -> bool:
					return c.distance_to(Vector2(r["pos"].x, r["pos"].y)) \
						> float(r["radius"]) + Tuning.LAUNCH_ROCKET_RADIUS + 0.3))
			for from in spots:
				if not clear.any(func(c: Vector2) -> bool: return c.distance_to(from) <= REACH_M):
					check(false, "seed %d at %.1f s: no way out from %s" % [seed_i, field._t, from])
					field.free()
					return
		field.free()


## The stretch swept by the autoplay pilot, and by a person with no crosshair
## (late, slow-fingered, under the delay). Neither pilot plans past the next
## spot, so a few hits are theirs; at most one run in 24 may lose the whole hull.
func test_the_last_stretch_is_fair_to_both_pilots() -> void:
	const SEEDS := 24
	for demo: bool in [false, true]:
		for who: String in ["autoplay", "no crosshair"]:
			var total := 0
			var breaches := 0
			for seed_i in SEEDS:
				var hits := _fly_stretch(demo, who, 300 + seed_i)
				total += hits
				breaches += int(hits >= Tuning.HULL_MAX)
			check(breaches <= (0 if who == "autoplay" else 1), "demo=%s %s: %d restarts"
				% [demo, who, breaches])
			var allowed := 2 if who == "autoplay" else 10
			check(total <= allowed, "demo=%s %s: %d hits over %d seeds, at most %d"
				% [demo, who, total, SEEDS, allowed])


## A field just before its blind stretch, rocks still to come.
func _stretch_field(seed_value: int) -> LaunchField:
	var field := LaunchField.new()
	tree.root.add_child(field)
	field.mode = "asteroids"
	field.rng.seed = seed_value
	field._t = _blind_at()
	return field


## Hits taken from the start of the blind stretch to Mars.
func _fly_stretch(demo: bool, who: String, seed_value: int) -> int:
	GameState.demo_mode = demo
	_start()
	launch._field.rng.seed = seed_value
	launch.start_tutorial()
	_jump_to(_blind_at() - 6.0)   # the rush's last rocks are already on the way
	var pilot: Node = null
	if who == "autoplay":
		pilot = preload("res://scenes/DemoPilot.gd").new()
		pilot.mission = launch
		pilot.kind = "launch"
	_human_seen.clear()
	_human_next_key = 0.0
	_now = 0.0   # the same key timing however many runs came before
	var hits := 0
	for i in roundi(30.0 / DT):
		if done:
			break
		if pilot != null:
			pilot._physics_process(DT)
		else:
			_human_step()
		var hull: int = launch._rocket.hull
		_tick(DT)
		if launch._phase_t >= _blind_at():
			hits += maxi(hull - launch._rocket.hull, 0)
		_keep_hull()   # count every hit; a breach would restart the field
	check(done, "%s reached Mars" % who)
	if pilot != null:
		pilot.free()
	launch.free()
	launch = null
	Link.reset(0.0)
	return hits


## Puts the started field `field_t` seconds in, the delay as it is by then.
func _jump_to(field_t: float) -> void:
	while not launch._teach.finished():
		launch._teach.update(999.0, launch._field, launch._rocket)
		HUD.clear()
	launch._field.clear()
	launch._field._t = field_t
	launch._phase_t = field_t
	Link.ramp_delay(Tuning.LAUNCH_DELAY_FIELD, 0.0)


func _keep_hull() -> void:
	launch._rocket.hull = Tuning.HULL_MAX


func _blind_at() -> float:
	return Tuning.pick(Tuning.LAUNCH_FIELD_S, Tuning.LAUNCH_FIELD_DEMO_S) \
		- float(Tuning.pick(Tuning.LAUNCH_BLIND_S, Tuning.LAUNCH_BLIND_DEMO_S))


## The whole field as [[seconds, [Vector2 aim of each new rock], their speed]].
func _field_waves(hold: float) -> Array:
	var field := LaunchField.new()
	tree.root.add_child(field)
	var rocket := LaunchRocket.new()
	rocket.launched = true
	field.mode = "asteroids"
	field.hold_s = hold
	var seen := {}
	var out := []
	for i in roundi(Tuning.pick(Tuning.LAUNCH_FIELD_S, Tuning.LAUNCH_FIELD_DEMO_S) / DT):
		rocket.hull = Tuning.HULL_MAX
		field.step(DT, rocket)
		var new := []
		var speed := 0.0
		for rock in field.rocks:
			if not seen.has(rock["node"].get_instance_id()):
				seen[rock["node"].get_instance_id()] = true
				new.append(Vector2(rock["pos"].x, rock["pos"].y))
				speed = LaunchField.speed_of(rock)
		if not new.is_empty():
			out.append([i * DT, new, speed])
	field.free()
	return out


func _step_field(field: LaunchField, rocket: LaunchRocket, seconds: float) -> void:
	for i in roundi(seconds / DT):
		rocket.hull = Tuning.HULL_MAX
		field.step(DT, rocket)
		field.update_view()


func _climb_s() -> float:
	return Tuning.pick(Tuning.LAUNCH_CLIMB_S, Tuning.LAUNCH_CLIMB_DEMO_S)


func _start() -> void:
	done = false
	result = {}
	launch = load(SCENE).instantiate()
	launch.earth = false   # these test the field and the old liftoff (test_earth_launch.gd has the rest)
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
		_now += DT
		if HUD.is_teaching():
			HUD.clear()  # dismiss the beat, as Space would
		if bot and launch._launch_t >= 0.0:
			_bot_step()
		if human and launch._launch_t >= 0.0:
			_human_step()
		Link.advance(DT)
		launch._physics_process(DT)
		launch._process(DT)


## Steers to the nearby spot that is clearest of rocks arriving soon (it reads
## the TRUE rocket; tests only).
func _bot_step() -> void:
	var rocket: LaunchRocket = launch._rocket
	var box := Tuning.LAUNCH_BOX
	var best := rocket.pos
	var best_score := INF
	for ix in 7:
		for iy in 5:
			var c := Vector2(lerpf(-box.x, box.x, ix / 6.0), lerpf(-box.y, box.y, iy / 4.0))
			var score := 0.08 * c.distance_to(rocket.pos)
			for rock: Dictionary in launch._field.rocks:
				var t: float = -rock["pos"].z / LaunchField.speed_of(rock)
				if rock["crossed"] or t > 3.0:
					continue
				var clear: float = rock["radius"] + Tuning.LAUNCH_ROCKET_RADIUS + 1.2
				var d := c.distance_to(Vector2(rock["pos"].x, rock["pos"].y))
				score += maxf(clear - d, 0.0) * 10.0
			if score < best_score:
				best_score = score
				best = c
	var diff := best - rocket.pos
	var axis := Vector2(signf(diff.x) if absf(diff.x) > 0.4 else 0.0,
		signf(diff.y) if absf(diff.y) > 0.4 else 0.0)
	launch.send_axis(axis)


## A person (deliberately pessimistic for a tutorial): sees only the DISPLAYED rocket, reacts HUMAN_REACTION_S late and
## presses keys at most every HUMAN_KEY_S. Picks the clearest nearby spot.
const HUMAN_REACTION_S := 0.5
const HUMAN_KEY_S := 0.3


func _human_step() -> void:
	var shown: Vector3 = Link.displayed_state().get("position", Vector3.ZERO)
	var rocks: Array = []
	for rock: Dictionary in launch._field.rocks:
		if not rock["crossed"]:
			rocks.append([rock["pos"], rock["radius"], LaunchField.speed_of(rock)])
	_human_seen.append([_now, Vector2(shown.x, shown.y), rocks])
	while _human_seen.size() > 1 and _human_seen[1][0] <= _now - HUMAN_REACTION_S:
		_human_seen.pop_front()
	if _now < _human_next_key or _human_seen[0][0] > _now - HUMAN_REACTION_S:
		return
	_human_next_key = _now + HUMAN_KEY_S
	var seen: Array = _human_seen[0]
	var me: Vector2 = seen[1]
	var box := Tuning.LAUNCH_BOX
	var best := me
	var best_score := INF
	for ix in 7:
		for iy in 5:
			var c := Vector2(lerpf(-box.x, box.x, ix / 6.0), lerpf(-box.y, box.y, iy / 4.0))
			var score := 0.15 * c.distance_to(me)
			var travel := c.distance_to(me) / Tuning.LAUNCH_STEER_SPEED + Link.delay
			for r: Array in seen[2]:
				var pos: Vector3 = r[0]
				var t: float = -pos.z / float(r[2]) - HUMAN_REACTION_S
				if t > 3.0 or t < 0.0:
					continue
				var rock := Vector2(pos.x, pos.y)
				var clear: float = r[1] + Tuning.LAUNCH_ROCKET_RADIUS + 1.0
				# where the rocket will be when this rock arrives: on the way, or there
				var k := clampf((t - Link.delay) / maxf(travel - Link.delay, 0.01), 0.0, 1.0)
				var at := me.lerp(c, k) if t < travel else c
				score += maxf(clear - at.distance_to(rock), 0.0) * 10.0
			if score < best_score:
				best_score = score
				best = c
	var diff := best - me
	launch.send_axis(Vector2(signf(diff.x) if absf(diff.x) > 0.5 else 0.0,
		signf(diff.y) if absf(diff.y) > 0.5 else 0.0))
