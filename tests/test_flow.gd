extends "res://tests/TestCase.gd"
## Main flow (M6): every step in order, each mission really loads and runs a
## few frames, and the flow loops back to the title. Uses Main.skip() (= F1).

const MainScript := preload("res://Main.gd")

var _main: Node
var _steps: Array[String] = []


var _demo := false


func before() -> void:
	_demo = GameState.demo_mode
	GameState.demo_mode = false
	SaveGame.new_game()
	_main = load("res://Main.tscn").instantiate()
	_main.step_changed.connect(func(s: String) -> void: _steps.append(s))
	tree.root.add_child(_main)


func after() -> void:
	_main.queue_free()
	await tree.process_frame
	GameState.demo_mode = _demo
	SaveGame.new_game()
	Link.reset(0.0)
	HUD.clear()
	HUD.set_mode("")


func _frames(n: int) -> void:
	for i in n:
		await tree.process_frame


## Skips (F1) through `count` steps, letting each one run a few frames.
func _skip(count: int) -> void:
	for i in count:
		await _frames(20)  # missions run their _ready and a few frames
		_main.skip()
		await _frames(2)
	await _frames(3)


func _skip_to(step: String) -> void:
	await _frames(3)
	for i in MainScript.STEPS.size() * 2:  # normal play loops back through the hub
		if _main.step == step:
			return
		await _skip(1)
	check(false, "never reached %s (at %s)" % [step, _main.step])


func test_demo_flow_in_order_and_back_to_the_splash() -> void:
	GameState.demo_mode = true
	await _skip_to("end")
	for id: String in MainScript.MISSIONS:
		check_eq(GameState.results.get(id, {}).get("skipped", false), true, "%s result" % id)
	await _skip(1)
	var want: Array[String] = ["splash", "launch", "landing", "arrival", "run", "chase",
			"cliffhanger", "end", "splash"]
	check_eq(_steps, want, "steps")
	# The end card read every mission's result before the splash reset them.
	check(GameState.results.is_empty(), "splash resets results for the next run")
	check_eq(HUD.visible, false, "HUD hidden on the splash")


func test_outside_the_demo_a_dig_returns_to_the_hub() -> void:
	await _skip_to("results:dig")
	await _skip(1)
	check_eq(_main.step, "globe", "back to the hub")


func test_the_hub_choice_goes_through_the_loadout_to_that_mission() -> void:
	await _skip_to("globe")
	GameState.story["deposits"] = ["deep_canyon"]
	_main._screen.select("deep_canyon")
	_main._screen.confirm("dig")
	await _frames(3)
	check_eq(_main.step, "loadout", "the loadout first")
	check_eq(_main._screen.kind, "dig", "for a dig")
	check_eq(_main._screen.site_id, "deep_canyon", "at the chosen site")
	_main._screen.back.emit()
	await _frames(3)
	check_eq(_main.step, "globe", "back to the hub")
	_main._screen.select("deep_canyon")
	_main._screen.confirm("run")
	await _frames(3)
	_main._screen.confirm()
	await _frames(3)
	check_eq(_main.step, "run", "launched")
	check(RunState.active and RunState.kind == "prospect", "an endless prospecting run")
	check_eq(RunState.site_id, "deep_canyon", "site")
	check_eq(RunState.cargo_max, int(Loadout.stats()["cargo"]), "the craft's hold")
	await _skip(1)
	check(not RunState.active, "the run is closed")
	check(Globe.has_deposit("deep_canyon"), "the run found a deposit to dig")


func test_results_sieve_what_the_run_banked_and_save_it() -> void:
	await _skip_to("globe")
	_main._screen.select("deep_canyon")
	_main._screen.confirm("run")
	await _frames(3)
	_main._screen.confirm()
	await _frames(3)
	RunState.scoop(8)
	_main._mission.finish(RunState.finish("returned"))
	await _frames(3)
	check_eq(_main.step, "results:run", "the results screen")
	check(Economy.amount("iron") > 0, "sieved into the store")
	var iron := Economy.amount("iron")
	Economy.reset()
	SaveGame.load_slot(SaveGame.current_slot)  # New game took the first empty slot
	check_eq(Economy.amount("iron"), iron, "and saved")
	await _skip(1)
	check_eq(_main.step, "globe", "then the hub")


func test_a_surviving_dig_uses_up_only_what_it_used() -> void:
	await _skip_to("globe")
	Economy.earn({"iron": 30})
	Loadout.set_consumable("echo_probe", 2)
	GameState.story["deposits"] = ["deep_canyon"]
	_main._screen.select("deep_canyon")
	_main._screen.confirm("dig")
	await _frames(3)
	_main._screen.confirm()
	await _frames(3)
	check_eq(_main.step, "dig", "digging")
	check(RunState.active and RunState.kind == "dig", "a dig run")
	_main._mission.world().consumables["echo_probe"] = 1
	await _skip(1)
	check_eq(Loadout.consumables, {"echo_probe": 1}, "one left")
	check_eq(Economy.amount("iron"), 18, "two probes bought, once")


func test_the_tutorial_card_leads_to_the_landing_and_then_the_hub() -> void:
	await _skip_to("card:after_launch")
	await _skip(1)
	check_eq(_main.step, "landing", "the landing after the card")
	check_eq(_main._mission.scene_file_path, MainScript.SCENES["landing"], "the landing mission")
	await _skip(1)
	check_eq(_main.step, "arrival", "then the base")
	await _skip(1)
	check_eq(_main.step, "globe", "then the hub")


func test_a_hard_landing_costs_one_hull_once() -> void:
	await _skip_to("landing")
	_main._mission._take_control()   # past the entry cutscene
	# Dropped from just above the ground, fast enough to be hard but not a crash.
	var sim: LandingSim = _main._mission._sim
	sim.gusts = false
	sim.engines = false
	sim.vel = Vector2.ZERO
	sim.tilt = Vector2.ZERO
	sim.alt = 0.01
	sim.vy = -(Tuning.LANDING_SOFT.x + Tuning.LANDING_HARD.x) * 0.5
	var limit := Time.get_ticks_msec() + 15000
	while _main.step == "landing" and Time.get_ticks_msec() < limit:
		await tree.process_frame
	check_eq(_main.step, "arrival", "on to the base")
	check_eq(GameState.results.get("landing", {}).get("outcome"), "hard", "outcome")
	check_eq(GameState.hull, Tuning.HULL_MAX - Tuning.LANDING_HARD_DAMAGE, "one hit, not two")


func test_cards_have_story_lines() -> void:
	for id: String in ["after_launch", "after_run", "after_mining", "end"]:
		check(StoryCards.lines(id).size() >= 1, "%s has lines" % id)
		check(StoryCards.lines(id).size() <= 3, "%s has at most 3 lines" % id)


func test_stats_text() -> void:
	check_eq(StoryCard.stats_text({"time": 62.25, "hits": 1, "ore": 3}), "TIME 1:02.2 · HITS 1 · ORE 3", "full")
	check_eq(StoryCard.stats_text({"skipped": true}), "SKIPPED", "skipped")
	check_eq(StoryCard.stats_text({}), "", "empty")
	check_eq(StoryCard.stats_text({"time": 1.0, "banked": 6, "lost": 2}), "TIME 0:01.0 · BANKED 6 · LOST 2", "cargo")


func test_new_game_goes_to_the_pad_and_load_goes_to_the_hub() -> void:
	await _frames(3)
	check_eq(_main.step, "splash", "starts on the splash")
	_main._screen.start_new_game()
	await _frames(3)
	check_eq(_main.step, "launch", "New Game goes straight to the launch pad")
	_main.queue_free()
	await tree.process_frame
	Economy.earn({"iron": 5})
	SaveGame.autosave()
	Economy.reset()
	_main = load("res://Main.tscn").instantiate()
	tree.root.add_child(_main)
	await _frames(3)
	check(_main._screen.start_load(), "Load works with a save")
	await _frames(3)
	check_eq(_main.step, "globe", "Load goes to the hub")
	check_eq(Economy.amount("iron"), 5, "with the saved inventory")
	DirAccess.remove_absolute(SaveGame.path(SaveGame.AUTO_SLOT))
