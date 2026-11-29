extends "res://tests/TestCase.gd"
## The deep dig mission end to end, headless (CB-002 §5): upload through Link, step
## the clock by hand, and check what Earth is shown.

const SCENE := "res://missions/dig/Dig.tscn"
const DT := 1.0 / 30.0

var mission: Node
var results: Array = []


func before() -> void:
	Link.auto_step = false
	GameState.reset()
	GameState.story.erase("digs")
	Loadout.from_dict({})
	results = []
	_open()


func after() -> void:
	mission.free()
	if RunState.active:
		RunState.finish("returned")
	HUD.clear()
	HUD.set_mode("")
	Link.reset(0.0)
	Link.auto_step = true
	Loadout.from_dict({})
	GameState.story.erase("digs")
	GameState.reset()
	GameState.demo_mode = false


func _open() -> void:
	mission = load(SCENE).instantiate()
	mission.finished.connect(func(r: Dictionary) -> void: results.append(r))
	tree.root.add_child(mission)


func _run(seconds: float) -> void:
	for i in int(seconds / DT):
		if not results.is_empty():
			return
		Link.advance(DT)
		mission._physics_process(DT)
		mission._process(DT)


## Runs until `done` returns true; returns the seconds it took (or `limit`).
func _until(done: Callable, limit: float) -> float:
	var t := 0.0
	while t < limit and not done.call():
		_run(1.0)
		t += 1.0
	return t


func _program() -> Array:
	return mission.level()["program"]


func test_the_bot_waits_for_the_upload_to_arrive() -> void:
	var start: Vector2i = mission.world().pos
	check(mission.editor().program == _program(), "the level's program is in the editor")
	mission.editor().upload()
	_run(Tuning.DIG_DELAY - 0.5)
	check_eq(mission.world().pos, start, "still parked while the upload is in flight")
	_run(3.0)
	check_eq(mission.get_true_state()["program_state"], "running", "running after arrival")
	check(mission.world().pos != start or mission.world().busy(), "digging")


func test_the_level_program_brings_areite_and_the_echo_home() -> void:
	mission.editor().upload()
	var t := _until(func() -> bool: return not results.is_empty(), 200.0)
	check_eq(results.size(), 1, "finished once (after %d s)" % t)
	if results.size() != 1:
		return
	var r: Dictionary = results[0]
	check_eq(r["reason"], "returned", "home")
	check_eq(r["resources"].get("areite", 0), 3, "areite")
	check_eq(r["resources"].get("solite", 0), 3, "the echo was the site's rarest")
	check_eq(r["ore"], 6, "units")
	check_eq(r["kind"], "dig", "kind")
	check(not RunState.active, "the run is closed")
	_run(10.0)
	check_eq(results.size(), 1, "only once")


func test_demo_mode_shows_the_blind_stretch_and_the_reveal_in_about_40_seconds() -> void:
	mission.free()
	RunState.finish("returned")
	GameState.demo_mode = true
	_open()
	_run(Tuning.DIG_AUTOPLAY_AFTER_S)
	mission.editor().upload()
	var seen_echo := -1.0
	var seen_deep := false
	var t := Tuning.DIG_AUTOPLAY_AFTER_S
	while results.is_empty() and t < 80.0:
		_run(0.5)
		t += 0.5
		var seen := Link.displayed_state()
		if seen_echo < 0.0 and "rare" in seen.get("echo_log", []):
			seen_echo = t
		seen_deep = seen_deep or float(seen.get("depth", 0.0)) >= Tuning.RADIO_SHADOW_M
	check(seen_deep, "Earth sees the bot below the shadow")
	check(seen_echo > 0.0, "Earth sees the echo reveal")
	check(t >= 25.0 and t <= 45.0, "demo dig length: %.1f s" % t)


func test_nothing_reaches_the_bot_below_the_radio_shadow() -> void:
	mission.editor().upload()
	var w: DigWorld = mission.world()
	_until(func() -> bool: return w.in_shadow(), 120.0)
	check(w.in_shadow(), "below 80 m")
	var program_before: String = mission.get_true_state()["program_name"]
	mission.upload([{"op": "turn_up"}], "TOO LATE")
	_run(Tuning.DIG_DELAY + 1.0)
	check(w.in_shadow(), "still down there when it arrived")
	check_eq(mission.get_true_state()["program_name"], program_before, "the old program keeps running")
	check_eq(mission.get_true_state()["missed"], 1, "and Earth is told it was not heard")


func test_a_probe_by_hand_works_while_the_link_is_up() -> void:
	var w: DigWorld = mission.world()
	check(not w.in_shadow(), "starts above the shadow")
	var probes: int = w.consumables.get("echo_probe", 0)
	check(probes > 0, "carries a probe")
	mission.use_consumable("echo_probe")
	check_eq(w.consumables["echo_probe"], probes, "not before it arrives")
	_run(Tuning.DIG_DELAY + 1.0)
	# Nothing within reach from the start: the probe is kept, and Earth is told.
	check_eq(w.consumables["echo_probe"], probes, "nothing in reach, not spent")
	_run(Tuning.DIG_DELAY + 1.0)
	check_eq(Link.displayed_state().get("unused", 0), 1, "Earth hears it found nothing")
	mission.upload([{"op": "drill", "n": 3}], "CLOSER")
	_until(func() -> bool: return mission.get_true_state()["program_state"] == "done", 60.0)
	check(not w.in_shadow(), "still in touch")
	mission.use_consumable("echo_probe")
	_run(Tuning.DIG_DELAY * 2.0 + 1.0)
	check_eq(w.consumables["echo_probe"], probes - 1, "spent")
	check_eq(Link.displayed_state()["echo_log"], ["rare"], "Earth sees what is in the echo")


func test_leaving_the_dig_early_closes_the_run() -> void:
	check(RunState.active, "a dig is in progress")
	mission.free()
	check(not RunState.active, "closed")
	_open()


func test_the_picture_on_earth_is_the_sonar_one_delay_late() -> void:
	_run(1.0)
	var first: int = mission.view().survey["tiles"].size()
	var mapped_on_mars: int = mission.world().survey()["tiles"].size()
	check_eq(first, mapped_on_mars, "the starting picture is the surveyed area")
	mission.editor().upload()
	_until(func() -> bool: return mission.world().survey()["tiles"].size() > mapped_on_mars, 30.0)
	check_eq(mission.view().survey["tiles"].size(), first, "not shown yet")
	_run(Tuning.DIG_DELAY + Tuning.DIG_SONAR_PERIOD_S + 1.0)
	check(mission.view().survey["tiles"].size() > first, "the new tiles arrive later")


func test_simulate_previews_without_revealing_or_moving() -> void:
	var start: Vector2i = mission.world().pos
	var known: int = mission.view().survey["tiles"].size()
	mission.simulate()
	var path: Array = mission.view().path
	check(path.size() > 1, "a preview path")
	for step: Dictionary in path:
		var p: Vector2i = step["pos"]
		check(mission.view().survey["tiles"].has(p.x + p.y * mission.world().width), "only known tiles: %s" % p)
	check_eq(mission.view().survey["tiles"].size(), known, "nothing revealed")
	check_eq(mission.world().pos, start, "the bot did not move")
	check_eq(Link.in_flight_commands().size(), 0, "nothing sent")


func test_a_bot_with_no_program_below_the_shadow_is_lost_with_its_cargo() -> void:
	mission.upload([{"op": "drill", "n": 3}, {"op": "turn_down"}, {"op": "drill", "n": 2}], "DOWN")
	_until(func() -> bool: return not results.is_empty(), 200.0)
	check_eq(results.size(), 1, "the dig ends")
	if results.size() == 1:
		check_eq(results[0]["reason"], "destroyed", "lost")
		check_eq(results[0]["ore"], 0, "nothing came home")


func test_dig_news_sits_in_the_header_clear_of_the_rig_and_the_map() -> void:
	mission.editor().upload()
	_until(func() -> bool: return "rare" in Link.displayed_state().get("echo_log", []), 120.0)
	var view: Control = mission.view()
	check_eq(view.news_head, "ECHO PROBE · RARE ORE", "the reveal is announced")
	check(HUD._notes._notes.is_empty(), "not as a HUD chip, which lands on the derrick")
	var area: Rect2 = view.news_rect()
	var rig: Rect2 = view.rig_rect()
	var map := Rect2(view.ORIGIN, Vector2(25, 18) * view.TILE)
	check(not area.intersects(rig), "clear of the derrick: %s / %s" % [area, rig])
	check(not area.intersects(map), "clear of the map")
	check(area.end.x <= 1600.0 - HudStyle.INSET - Tuning.HUD_DIG_EDITOR_WIDTH, "left of the editor")
	view._process(10.0)
	check_eq(view.news_head, "", "and it goes away")


func test_the_first_lumenite_seen_is_a_discovery_once() -> void:
	GameState.story.erase("lumenite_found")
	mission._show_news({"minerals": {"iron": 2}})
	check(not GameState.story.get("lumenite_found", false), "iron is no news")
	mission._show_news({"minerals": {"lumenite": 2}})
	check(GameState.story.get("lumenite_found", false), "flagged for the base")
	check_eq(mission._view.discovery, "lumenite", "highlighted")
	mission._view.discovery = ""
	mission._show_news({"minerals": {"lumenite": 4}})
	check_eq(mission._view.discovery, "", "only the first time")
	GameState.story.erase("lumenite_found")


## A mined-out site can only send the bot home with nothing. That still has to
## end the dig: there is no other way out of it.
func test_a_bot_that_comes_home_empty_handed_ends_the_dig() -> void:
	mission.editor().set_program([{"op": "return_to_shaft"}])
	mission.editor().upload()
	var t := _until(func() -> bool: return not results.is_empty(), 200.0)
	check_eq(results.size(), 1, "finished (after %d s)" % t)
	if results.size() != 1:
		return
	check_eq(results[0]["reason"], "returned")
	check_eq(results[0]["ore"], 0, "nothing aboard")
