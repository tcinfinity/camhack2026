extends "res://tests/TestCase.gd"
## The mining mission end to end, headless: upload each level's solution through Link
## and step the clock by hand.

const SCENE := "res://missions/mining/Mining.tscn"
const DT := 1.0 / 60.0

var mission: Node
var results: Array = []


func before() -> void:
	Link.auto_step = false
	GameState.reset()
	results = []
	mission = load(SCENE).instantiate()
	mission.finished.connect(func(r: Dictionary) -> void: results.append(r))
	tree.root.add_child(mission)


func after() -> void:
	mission.free()
	HUD.clear()
	HUD.set_mode("")
	Link.reset(0.0)
	Link.auto_step = true
	GameState.reset()
	GameState.demo_mode = false


func _run(seconds: float) -> void:
	for i in int(seconds / DT):
		Link.advance(DT)
		mission._physics_process(DT)
		mission._process(DT)


func test_program_does_nothing_until_the_upload_arrives() -> void:
	var start: Vector3 = mission.get_true_state()["position"]
	mission.upload(MiningWorld.load_level("4a")["solution"], "TEST")
	check_eq(Link.in_flight_commands().size(), 1, "one packet in flight")
	check(Link.in_flight_commands()[0]["remaining"] > Tuning.MINING_DELAY, "size adds transit time")
	_run(Tuning.MINING_DELAY)
	check_eq(mission.get_true_state()["position"], start, "still parked while the upload is in flight")
	check_eq(mission.get_true_state()["program_state"], "idle", "program state")
	_run(2.0)
	check_eq(mission.get_true_state()["program_state"], "running", "running after arrival")
	check(mission.get_true_state()["position"] != start, "moving")


func test_live_commands_drive_the_rover_after_the_delay() -> void:
	var start: Vector3 = mission.get_true_state()["position"]
	Link.send({"type": "forward"})
	_run(Tuning.MINING_DELAY - 0.2)
	check_eq(mission.get_true_state()["position"], start, "not yet")
	_run(0.2 + 2.0 * Tuning.MINING_STEP_S)
	check_eq(mission.get_true_state()["position"], start + Vector3(1, 0, 0), "one tile east")


func test_solutions_carry_the_mission_from_4a_to_the_end() -> void:
	for id: String in Tuning.MINING_LEVELS:
		check_eq(mission.level_id(), id, "level")
		mission.upload(MiningWorld.load_level(id)["solution"], "TEST")
		_run(60.0)
	check_eq(results.size(), 1, "finished once")
	if results.size() == 1:
		check_eq(results[0]["ore"], 5, "ore in the result")
		check_eq(results[0]["hits"], 0, "no crashes")
	check_eq(GameState.ore, 5, "ore banked")
	_run(5.0)
	check_eq(GameState.ore, 5, "nothing more happens after the finish")


func test_crash_drops_queued_live_commands() -> void:
	# From the 4a base (2, 6) turn to face west; the third forward hits the map edge.
	for type: String in ["turn_left", "turn_left", "forward", "forward", "forward", "forward"]:
		Link.send({"type": type})
	_run(Tuning.MINING_DELAY + 5.0)
	check_eq(mission.get_true_state()["hull"], Tuning.HULL_MAX - 1, "one crash, not two")


func test_empty_hull_restarts_the_level() -> void:
	Link.send({"type": "turn_left"})
	Link.send({"type": "turn_left"})
	Link.send({"type": "forward"})
	Link.send({"type": "forward"})
	for i in Tuning.HULL_MAX:
		Link.send({"type": "forward"})
		_run(Tuning.MINING_DELAY + 2.0)
	check_eq(mission.get_true_state()["hull"], 0, "hull gone after hitting the edge three times")
	_run(Tuning.MINING_DELAY + Tuning.MINING_RESULT_HOLD_S)
	check_eq(mission.level_id(), "4a", "same level")
	check_eq(mission.get_true_state()["hull"], Tuning.HULL_MAX, "hull restored by the restart")


# --- 4c: solar conjunction and rockfall --------------------------------------
# 4c: base at the west end of row 6, ore at the east end, an ice vein along row 3.
# The blind starter drives east until it is on a deposit. The fixed program wraps the
# move in `if rock_ahead {turn_left} else {forward 1}`, so at the planted rock it turns
# north and drills the vein instead.

func _4c(key: String) -> Array:
	return MiningWorld.load_level("4c")[key]


func _decorative_cells() -> Array:
	var out: Array = []
	for c: Array in _4c("rockfall"):
		out.append(Vector2i(c[0], c[1]))
	return out


## Seconds from an upload until the rockfall has landed on Mars.
func _until_rockfall() -> float:
	return Tuning.MINING_BLACKOUT_WARN + Tuning.MINING_ROCKFALL_AFTER + 0.2


func test_4c_starter_is_the_blind_program() -> void:
	mission.start_level("4c")
	check_eq(mission.editor().program, _4c("starter"), "editor loaded with the starter")


func test_4c_upload_starts_the_conjunction_countdown() -> void:
	mission.start_level("4c")
	_run(2.0)
	check(not Link.is_blackout(), "no blackout before any upload")
	mission.upload(_4c("starter"), "TEST")
	_run(Tuning.MINING_BLACKOUT_WARN - 0.2)
	check(not Link.is_blackout(), "still counting down")
	_run(0.4)
	check(Link.is_blackout(), "blackout after the countdown")
	check_near(Link.blackout_remaining(), Tuning.MINING_BLACKOUT_DURATION, 0.5, "duration")


func test_4c_countdown_also_starts_on_its_own() -> void:
	mission.start_level("4c")
	_run(Tuning.MINING_BLACKOUT_AT + 0.2)
	check(Link.is_blackout(), "blackout at the scheduled time without an upload")


func test_4c_rock_is_placed_ahead_of_the_rover() -> void:
	mission.start_level("4c")
	mission.upload(_4c("starter"), "TEST")
	var w: MiningWorld = mission.world()
	for i in int(_until_rockfall() / DT):
		_run(DT)
		if not mission.get_true_state()["fallen"].is_empty():
			break
	var planted: int = mission.get_true_state()["fallen"][0]
	var ahead := int(MiningWorld.load_level("4c")["rockfall_ahead"])
	check_eq(planted, (w.pos + MiningWorld.DIRS[w.dir] * ahead).x
		+ (w.pos + MiningWorld.DIRS[w.dir] * ahead).y * MiningWorld.SIZE,
		"the first rock lands %d tiles ahead of the rover" % ahead)
	check(w.pos.x > 0, "the rover was already driving")


func test_4c_rockfall_is_seen_only_once_telemetry_is_back() -> void:
	mission.start_level("4c")
	mission.upload(_4c("starter"), "TEST")
	_run(_until_rockfall())
	check(Link.is_blackout(), "still dark")
	var fallen: Array = mission.get_true_state()["fallen"]
	check(fallen.size() >= 2, "rocks have fallen on Mars")
	for cell: int in fallen:
		var p := Vector2i(cell % MiningWorld.SIZE, cell / MiningWorld.SIZE)
		check(not mission.view().is_rock_shown(p), "Earth can't see %s yet" % p)
	_run(Link.blackout_remaining() + Tuning.MINING_DELAY + 0.5)
	for cell: int in fallen:
		var p := Vector2i(cell % MiningWorld.SIZE, cell / MiningWorld.SIZE)
		check(mission.view().is_rock_shown(p), "%s shown once telemetry is back" % p)


func test_4c_rockfall_never_lands_on_the_rover() -> void:
	mission.start_level("4c")
	var cell: Vector2i = _decorative_cells()[0]
	mission.world().pos = cell
	mission.upload([{"op": "wait", "n": 1}], "TEST")
	_run(_until_rockfall())
	check(mission.world().tile(cell) != MiningWorld.ROCK, "the rover's tile stays clear")


func test_4c_blind_program_crashes_into_the_rockfall() -> void:
	mission.start_level("4c")
	mission.upload(_4c("starter"), "BLIND")
	_run(Tuning.MINING_BLACKOUT_WARN + Tuning.MINING_BLACKOUT_DURATION + 15.0)
	check(mission.world().hull < Tuning.HULL_MAX, "crashed")
	check(results.is_empty(), "did not finish the mission")


func test_4c_if_rock_ahead_program_survives_the_rockfall() -> void:
	var finished_in_blackout: Array = []
	mission.finished.connect(func(_r: Dictionary) -> void: finished_in_blackout.append(Link.is_blackout()))
	mission.start_level("4c")
	mission.upload(_4c("solution"), "IF ROCK AHEAD")
	_run(Tuning.MINING_BLACKOUT_WARN + Tuning.MINING_BLACKOUT_DURATION + 15.0)
	check(not mission.get_true_state()["fallen"].is_empty(), "the rockfall happened")
	check_eq(results.size(), 1, "mission finished")
	if results.size() == 1:
		check_eq(results[0]["hits"], 0, "no crashes")
		check_eq(finished_in_blackout, [false], "the win was shown after the link returned")


func test_4c_fits_the_demo_budget() -> void:
	# Demo: presenter edits for ~10 s, uploads, and the level must end within ~50 s.
	GameState.demo_mode = true
	mission.start_level("4c")
	_run(10.0)
	mission.upload(_4c("solution"), "DEMO")
	_run(40.0)
	check_eq(results.size(), 1, "finished within 50 s of the level starting")


func test_f1_mid_blackout_leaves_no_radio_line_for_the_next_step() -> void:
	mission.start_level("4c")
	mission.upload(_4c("solution"), "TEST")
	_run(_until_rockfall())
	check(Link.is_blackout(), "dark, with the rockfall down")
	mission.finish({"skipped": true})  # F1
	Link.reset(0.0)                    # Main._reset_between_missions, same frame
	var radio := Link.packets_in_flight().filter(
		func(p: Dictionary) -> bool: return p["what"] == "radio")
	check(radio.is_empty(), "no stale mining_restored line queued into the next card")


func test_mining_starts_its_music() -> void:
	check_eq(Audio._music_track, "mining", "music track")


# --- Live hazards (CB-001 §5.3) ----------------------------------------------

func _around(centre: Vector2i) -> Array:
	var out: Array = []
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			out.append(centre + Vector2i(dx, dy))
	return out


func test_hazard_warning_is_fair_marked_and_counted_down() -> void:
	mission.start_level("4a")
	var area := _around(Vector2i(6, 3))
	var h: Dictionary = mission.hazards().schedule({"type": "quake", "tiles": area, "lead": 1.0})
	check_near(h["strike_at"] - h["warned_at"], Tuning.MINING_DELAY + Tuning.FEED_DELAY + 2.0, 0.001,
		"lead raised to d + f + 2 s")
	_run(0.1)
	check(mission.view().is_area_marked(Vector2i(6, 3)), "the area is marked on the grid")
	check(HUD._banner.is_active(), "a warning banner is up")
	check(mission.hazard_track(h["id"]) >= 0, "the area is tracked")


func test_quake_strikes_on_mars_at_strike_time_and_earth_sees_it_late() -> void:
	mission.start_level("4a")
	var rock := Vector2i(6, 3)
	var h: Dictionary = mission.hazards().schedule({"type": "quake", "tiles": _around(rock),
		"rocks": [rock]})
	_run(float(h["lead"]) - 0.2)
	check(mission.world().tile(rock) != MiningWorld.ROCK, "not yet")
	_run(0.4)
	check_eq(mission.world().tile(rock), MiningWorld.ROCK, "struck on Mars")
	check(not mission.view().is_area_marked(rock), "the warning marker goes at the strike")
	check(not mission.view().is_rock_shown(rock), "Earth has not seen it yet")
	_run(Tuning.MINING_DELAY + 0.5)
	check(mission.view().is_rock_shown(rock), "Earth sees the new rock one delay later")


func test_quake_stuns_a_rover_in_the_area_then_the_program_carries_on() -> void:
	mission.start_level("4a")
	var w: MiningWorld = mission.world()
	var home := w.pos
	# Waits on the base for 30 steps (15 s), then drives one tile.
	mission.upload([{"op": "wait", "n": 30}, {"op": "forward", "n": 1}], "TEST")
	var h: Dictionary = mission.hazards().schedule({"type": "quake", "tiles": _around(home),
		"rocks": []})  # strikes at 12 s, while the rover waits
	_run(float(h["lead"]) + 0.1)
	check(w.stunned >= Tuning.MINING_QUAKE_STUN_STEPS - 1, "stunned at the strike")
	var unstunned_move_at := Tuning.MINING_DELAY + 0.2 + 30 * Tuning.MINING_STEP_S
	_run(unstunned_move_at + 0.6 - Link.now)
	check_eq(w.pos, home, "the stun cost steps: the rover has not moved yet")
	_run(Tuning.MINING_QUAKE_STUN_STEPS * Tuning.MINING_STEP_S + 0.6)
	check_eq(w.pos, home + Vector2i(1, 0), "then the program carries on")
	check_eq(w.stunned, 0, "stun worn off")


func test_level_hazards_are_warned_at_their_time() -> void:
	var level := MiningWorld.load_level("4a")
	level["hazards"] = [{"type": "eruption", "at": 3.0, "tiles": [[9, 9], [10, 9]]}]
	mission.start_level_data(level)
	_run(2.8)
	check(mission.hazards().pending().is_empty(), "not warned yet")
	_run(0.4)
	check_eq(mission.hazards().pending().size(), 1, "warned at 3 s")


func test_a_level_restart_drops_pending_hazards() -> void:
	mission.start_level("4a")
	mission.hazards().schedule({"type": "debris", "tiles": [Vector2i(5, 5)]})
	mission.start_level("4a")
	check(mission.hazards().pending().is_empty(), "nothing carried over")
	check(not mission.view().is_area_marked(Vector2i(5, 5)), "no marker left")


# --- Abort and retreat (CB-001 §5.3) -----------------------------------------

func test_abort_travels_with_the_delay_then_stops_the_program() -> void:
	mission.start_level("4a")
	mission.upload([{"op": "forward", "n": 8}], "TEST")
	_run(Tuning.MINING_DELAY + 1.0)  # driving
	mission.send_interrupt("abort")
	var w: MiningWorld = mission.world()
	var at_send := w.pos
	_run(Tuning.MINING_DELAY - 0.6)
	check(w.pos != at_send, "still driving while the abort is in flight")
	_run(1.0)
	var stopped_at := w.pos
	_run(2.0)
	check_eq(w.pos, stopped_at, "stopped once it arrived")
	check_eq(mission.get_true_state()["program_state"], "done", "program state")
	check_eq(mission.get_true_state()["program_name"], "ABORTED", "telemetry says why")


func test_retreat_drives_home_and_preempts_the_program() -> void:
	mission.start_level("4a")
	var w: MiningWorld = mission.world()
	var home := w.pos
	mission.upload([{"op": "forward", "n": 5}, {"op": "wait", "n": 40}], "TEST")
	_run(Tuning.MINING_DELAY + 4.0)  # out and waiting
	check(w.pos != home, "away from the base")
	mission.send_interrupt("retreat")
	_run(Tuning.MINING_DELAY + 0.2)
	check_eq(mission.get_true_state()["program_name"], "RETREAT", "retreating")
	_run(8.0)
	check_eq(w.pos, home, "back on the base pad")
	check_eq(mission.get_true_state()["program_state"], "done", "retreat finished")


func test_retreat_sent_at_the_warning_gets_out_before_the_quake() -> void:
	mission.start_level("4a")
	var w: MiningWorld = mission.world()
	var home := w.pos
	mission.upload([{"op": "forward", "n": 6}, {"op": "wait", "n": 60}], "TEST")
	_run(Tuning.MINING_DELAY + 4.0)
	var zone: Array = []
	for x in range(home.x + 2, home.x + 8):
		for y in [home.y - 1, home.y, home.y + 1]:
			zone.append(Vector2i(x, y))
	check(w.pos in zone, "the rover is in the warned area")
	# An authored lead (as in 4c): the d + f + 2 minimum is too short to drive out of this.
	var h: Dictionary = mission.hazards().schedule({"type": "quake", "tiles": zone, "rocks": [], "lead": 12.0})
	mission.send_interrupt("retreat")  # Earth reacts the moment the warning lands
	_run(float(h["lead"]) + 0.2)
	check(w.pos not in zone, "out of the area at the strike")
	check_eq(w.stunned, 0, "not caught")


func _track_label(handle: int) -> String:
	return HUD._tracker._tracks.get(handle, {}).get("label", "")


func test_hazard_countdown_has_one_clock_the_strike_time() -> void:
	mission.start_level("4a")
	var h: Dictionary = mission.hazards().schedule({"type": "quake", "tiles": _around(Vector2i(6, 3)),
		"rocks": []})
	_run(5.3)  # Link and the mission step; the HUD's own frame timers do not (like --warp)
	var left := float(h["strike_at"]) - Link.now
	check(HUD._banner.is_active(), "the warning banner is up")
	check(HUD._banner.remaining < 0.0, "the banner carries no second countdown of its own")
	check(_track_label(mission.hazard_track(h["id"])).ends_with("%d s" % ceili(left)),
		"the area chip shows the time until the strike: %s" % _track_label(mission.hazard_track(h["id"])))
	_run(left + 0.1)
	check(not HUD._banner.is_active(), "the banner goes at the strike")


func test_hazard_strike_does_not_clear_the_conjunction_banner() -> void:
	mission.start_level("4c")
	var h: Dictionary = mission.hazards().schedule({"type": "debris", "tiles": [Vector2i(9, 9)],
		"lead": 30.0})
	mission.upload(_4c("starter"), "TEST")  # conjunction countdown banner (critical)
	_run(0.2)
	check_eq(HUD._banner.text, "SOLAR CONJUNCTION IN", "conjunction banner up")
	HUD._banner.remaining = 100.0  # keep it up past the strike for this test
	mission.hazards().clear()
	mission._on_hazard_struck(h)
	check(HUD._banner.is_active() and HUD._banner.text == "SOLAR CONJUNCTION IN", "still up")


# --- Sensor programs: the acceptance case (CB-001 §5.3) ----------------------

## Drives east to the 4a ore; outside a warned area it waits out a quake warning.
const SENSOR_PROGRAM := [
	{"op": "repeat_until", "cond": "ore_here", "body": [
		{"op": "if", "cond": "in_danger_zone",
			"then": [{"op": "move_to_safe_tile"}],
			"else": [{"op": "if", "cond": "quake_warning",
				"then": [{"op": "wait", "n": 1}],
				"else": [{"op": "forward", "n": 1}]}]},
	]},
	{"op": "drill"},
]
const BLIND_PROGRAM := [
	{"op": "repeat_until", "cond": "ore_here", "body": [{"op": "forward", "n": 1}]},
	{"op": "drill"},
]


## 4a, with a quake warned 3 s after the program starts over the tiles just ahead
## of the rover. No player input after the upload. Returns the world after the strike.
func _quake_on_route(program: Array) -> MiningWorld:
	mission.start_level("4a")
	var w: MiningWorld = mission.world()
	mission.upload(program, "AUTO")
	_run(Tuning.MINING_DELAY + 3.0)
	var zone: Array = []
	for x in range(w.pos.x, w.pos.x + 4):
		for y in [w.pos.y - 1, w.pos.y, w.pos.y + 1]:
			zone.append(Vector2i(x, y))
	var rocks: Array = [Vector2i(w.pos.x + 1, w.pos.y - 1), Vector2i(w.pos.x + 2, w.pos.y + 1)]
	var h: Dictionary = mission.hazards().schedule({"type": "quake", "tiles": zone, "rocks": rocks})
	_run(float(h["lead"]) + 0.1)
	return w


func test_sensor_program_survives_a_quake_with_no_player_input() -> void:
	var w := _quake_on_route(SENSOR_PROGRAM)
	check_eq(w.stunned, 0, "out of the area when the quake struck")
	check_eq(w.hull, Tuning.HULL_MAX, "no damage")
	_run(20.0)
	check_eq(w.ore, 1, "and it carried on to the ore")


func test_blind_program_is_caught_by_the_same_quake() -> void:
	var w := _quake_on_route(BLIND_PROGRAM)
	check(w.stunned > 0, "stunned")


func test_rover_sensors_know_a_warning_at_once() -> void:
	mission.start_level("4a")
	mission.hazards().schedule({"type": "eruption", "tiles": [mission.world().pos]})
	check(mission.world().check("eruption_warning"), "the rover knows")
	check(mission.world().check("in_danger_zone"), "and that it is in the area")
	_run(2.0 * Tuning.MINING_DELAY + 2.5)
	check(not mission.world().check("eruption_warning"), "gone once it has struck")


# --- Sites (CB-001 §5.2) ---------------------------------------------------------

func test_finishing_4c_marks_deep_canyon_explored() -> void:
	# GameState.reset() leaves sites alone (see the PR), so start from the new-game state.
	GameState.set_site_state("deep_canyon", "available")
	GameState.set_site_explored("deep_canyon", 0.0)
	mission.start_level("4c")
	mission.upload(_4c("solution"), "TEST")
	_run(Tuning.MINING_BLACKOUT_WARN + Tuning.MINING_BLACKOUT_DURATION + 15.0)
	check_eq(results.size(), 1, "mission finished")
	check_eq(GameState.site_state("deep_canyon"), "explored", "explored")
	check_near(GameState.site_explored("deep_canyon"), 1.0, 0.001, "fully")
	check_eq(GameState.site_state("ash_ridge"), "locked", "other sites untouched")
	GameState.set_site_state("deep_canyon", "available")
	GameState.set_site_explored("deep_canyon", 0.0)


func test_4c_quake_is_fair_and_off_the_route() -> void:
	mission.start_level("4c")
	var warned: Array = []
	mission.hazards().hazard_warned.connect(func(h: Dictionary) -> void: warned.append(h))
	_run(3.0)
	check_eq(warned.size(), 1, "Deep Canyon warns a quake early in 4c")
	if warned.size() == 1:
		var h: Dictionary = warned[0]
		check_eq(h["type"], "quake", "a quake")
		check(float(h["strike_at"]) - float(h["warned_at"]) >= Link.delay + Tuning.FEED_DELAY + 2.0, "fair lead")
		for p: Vector2i in h["tiles"]:
			check(p.y > 7, "away from the route rows (%s)" % p)


func test_level_hazards_are_never_warned_during_a_blackout() -> void:
	var level := MiningWorld.load_level("4a")
	level["hazards"] = [{"type": "debris", "at": 4.0, "tiles": [[9, 9]]}]
	mission.start_level_data(level)
	Link.blackout(10.0)
	_run(6.0)
	check(mission.hazards().pending().is_empty(), "held while the link is down")
	_run(5.0)
	check_eq(mission.hazards().pending().size(), 1, "warned once the link is back")


# --- Layout (#66 finding 5) -------------------------------------------------------

func test_editor_lays_out_in_the_feed_frame_on_a_16_10_window() -> void:
	var feed: FeedView = mission.find_children("*", "FeedView", true, false)[0]
	feed.set_anchors_preset(Control.PRESET_TOP_LEFT)  # so the test can size it like a window
	for window: Vector2 in [Vector2(1600, 900), Vector2(1600, 1039)]:
		feed.size = window  # what a 1600x900 / 1512x982 window gives (canvas_items, expand)
		mission._fit_editor()
		var frame := feed._feed_rect()
		var r: Rect2 = mission.editor().get_global_rect()
		check_near(r.position.y, frame.position.y + Tuning.MINING_EDITOR_TOP, 0.5,
			"top below the link block, in the 16:9 frame (%s)" % window)
		check_near(r.end.y, frame.end.y - Tuning.MINING_EDITOR_BOTTOM, 0.5,
			"bottom above the radio line, in the frame (%s)" % window)
		check_near(r.end.x, frame.end.x - HudStyle.INSET, 0.5, "right inset (%s)" % window)


# --- Objective (CB-001 §4, HUD.set_objective) --------------------------------------

func _objective() -> Array:
	var o: Variant = HUD._objective
	return [o._title.text, o._text.text, o.progress(), o._detail.text]


func test_4c_objective_names_the_site_and_counts_down_to_the_conjunction() -> void:
	mission.start_level("4c")
	_run(0.1)
	mission._process(0.0)
	var o := _objective()
	check_eq(o[0], "MINE · DEEP CANYON", "title")
	check_eq(o[1], MiningWorld.load_level("4c")["objective"], "the level's goal sentence")
	check_near(o[2], 0.0, 0.001, "nothing drilled yet")
	var left := Tuning.MINING_BLACKOUT_AT - 0.1
	check_eq(o[3], "conjunction in %d:%02d" % [int(left) / 60, ceili(left) % 60], "conjunction countdown")
	mission.upload(_4c("solution"), "TEST")  # starts the countdown early
	_run(1.1)  # 6.9 s left: shows 0:07
	mission._process(0.0)
	check_eq(_objective()[3], "conjunction in 0:%02d" % ceili(Tuning.MINING_BLACKOUT_WARN - 1.0), "follows the countdown")


func test_objective_counts_ore_as_earth_sees_it() -> void:
	mission.start_level("4b")
	mission._process(0.0)
	check_eq(_objective()[0], "MINE · " + str(MiningWorld.load_level("4b")["title"]), "no site: the level title")
	check_eq(_objective()[3], "0 / 3 ore", "detail")
	mission.upload(MiningWorld.load_level("4b")["solution"], "TEST")
	_run(Tuning.MINING_DELAY + 5.0)  # the first deposit is drilled on Mars ...
	check(mission.world().ore >= 1, "drilled on Mars")
	mission._process(0.0)
	var seen := int(Link.displayed_state().get("ore", 0))
	check_eq(_objective()[3], "%d / 3 ore" % seen, "... and the objective shows what Earth has seen")
	check_near(_objective()[2], seen / 3.0, 0.001, "progress line")
