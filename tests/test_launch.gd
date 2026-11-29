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


func test_demo_launch_is_under_45_s() -> void:
	GameState.demo_mode = true
	bot = true
	_start()
	_liftoff()
	_tick(60.0)
	check(done, "finished")
	check(result.get("time", 0.0) < 45.0, "time %.1f s" % result.get("time", 0.0))
	check(result.get("hits", 99) < Tuning.HULL_MAX, "completable without a breach (%d hits)"
		% result.get("hits", 99))
	check_eq(result.get("next", ""), "Next stop: Mars. Delay: 2 seconds.", "end card line")


## Hits a person takes: the whole --demo and normal launch with the human model
## and four seeds. It is the tutorial: no hit in the demo, at most one normally.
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
			_tick(120.0)
			var hits: int = result.get("hits", 99)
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

func test_field_is_75_s_and_30_s_in_demo() -> void:
	check_eq(Tuning.LAUNCH_FIELD_S, 75.0, "full game")
	check_eq(Tuning.LAUNCH_FIELD_DEMO_S, 30.0, "--demo")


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
		var length := 30.0 if demo else 75.0
		var approach := 8.0 if demo else 15.0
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
		var rush := waves.filter(func(w: Array) -> bool: return w[0] >= ramp.y)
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
	var warning := Tuning.LAUNCH_SPAWN_Z / Tuning.LAUNCH_ROCK_SPEED
	check(warning >= Tuning.LAUNCH_DELAY_FIELD + 2.0, "%.1f s of warning" % warning)


## The whole field as [[seconds, [Vector2 aim of each new rock]]].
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
		for rock in field.rocks:
			if not seen.has(rock["node"].get_instance_id()):
				seen[rock["node"].get_instance_id()] = true
				new.append(Vector2(rock["pos"].x, rock["pos"].y))
		if not new.is_empty():
			out.append([i * DT, new])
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
				var t: float = -rock["pos"].z / Tuning.LAUNCH_ROCK_SPEED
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
			rocks.append([rock["pos"], rock["radius"]])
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
				var t := -pos.z / Tuning.LAUNCH_ROCK_SPEED - HUMAN_REACTION_S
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
