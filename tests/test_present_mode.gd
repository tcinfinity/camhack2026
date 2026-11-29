extends "res://tests/TestCase.gd"
## --present, the live pitch: New Game, five sections and an end card, Tab skips from
## anywhere, Shift+Tab goes back, nothing dead-ends and no save is touched.

const PresentMode := preload("res://scenes/PresentMode.gd")

var _mode: Node
var _demo := false
var _saved := {}
var _seen: Array[String] = []


func before() -> void:
	_demo = GameState.demo_mode
	_saved = SaveGame.snapshot()
	GameState.demo_mode = true
	_seen = []
	_mode = PresentMode.new()
	_mode.section_changed.connect(func(id: String) -> void: _seen.append(id))
	tree.root.add_child(_mode)


func after() -> void:
	_mode.free()
	tree.paused = false
	SaveGame.restore(_saved)
	GameState.reset()
	GameState.demo_mode = _demo
	Link.reset(0.0)
	HUD.clear()
	HUD.set_mode("")


func _frames(n := 6) -> void:
	for i in n:
		await tree.process_frame


func _tab(shift := false) -> void:
	var key := InputEventKey.new()
	key.keycode = KEY_TAB
	key.physical_keycode = KEY_TAB
	key.shift_pressed = shift
	key.pressed = true
	tree.root.push_input(key)
	await _frames()


## SPACE on the splash's New Game, which leads to the launch pad.
func _new_game() -> void:
	await _frames()
	var key := InputEventKey.new()
	key.keycode = KEY_SPACE
	key.physical_keycode = KEY_SPACE
	for down: bool in [true, false]:
		key = key.duplicate()
		key.pressed = down
		tree.root.push_input(key)
	await _frames()


## Past the section's title card, if it has one.
func _into() -> void:
	if _mode.on_title():
		await _tab()


func test_present_is_a_demo_that_never_touches_the_players_saves() -> void:
	check(SaveGame.uses_scratch(false, PackedStringArray(["--present"])), "scratch saves")


func test_it_opens_on_new_game_and_then_the_rocket_on_the_pad() -> void:
	await _frames()
	check_eq(_mode.section(), "splash", "the title screen first")
	check(_mode.screen() is Splash and _mode.mission() == null, "New Game waits for the presenter")
	await _new_game()
	check_eq(_mode.section(), "launch")
	check_eq(_mode.mission().scene_file_path, "res://missions/launch/Launch.tscn")
	check(not _mode.mission().has_meta("demo_cut"), "the whole launch, from the pad")


func test_every_section_is_reached_and_tab_skips_mid_mission() -> void:
	await _frames(20)
	await _tab()
	check_eq(_mode.section(), "launch", "Tab skips the splash too")
	await _tab()   # the pad -> the asteroid field
	for id: String in ["run", "dig", "chase", "home", "hub", "silence", "tbc", "end"]:
		await _into()
		await _frames(20)  # mid-mission
		var mission: Mission = _mode.mission()
		var results: Array[Dictionary] = []
		if mission != null:
			mission.finished.connect(func(r: Dictionary) -> void: results.append(r))
		await _tab()
		check_eq(_mode.section(), id, "next section")
		if mission != null:
			check_eq(results, [{"skipped": true}] as Array[Dictionary], "ended cleanly before " + id)
		check(not tree.paused, "not left paused at " + id)
	check_eq(_seen, ["splash", "launch", "run", "dig", "chase", "home", "hub", "silence", "tbc", "end"] as Array[String])
	await _tab()
	check_eq(_mode.section(), "end", "the end card stays")


func test_title_cards_lead_into_their_missions() -> void:
	await _new_game()
	await _tab()   # the pad -> the asteroid field
	await _tab()
	check(_mode.on_title() and _mode.mission() == null, "a card first")
	await _tab()
	check_eq(_mode.mission().scene_file_path, "res://missions/run/Run.tscn")


func test_shift_tab_goes_back_one_section() -> void:
	await _new_game()
	await _tab()   # the pad -> the asteroid field
	await _tab()
	await _into()
	await _tab()
	check_eq(_mode.section(), "dig")
	await _tab(true)
	check_eq(_mode.section(), "run")
	await _tab(true)
	check_eq(_mode.section(), "launch")
	await _tab(true)
	check_eq(_mode.section(), "splash")
	await _tab(true)
	check_eq(_mode.section(), "splash", "the first section restarts")


func test_tab_works_through_a_teach_pause_and_f1_skips_too() -> void:
	await _new_game()
	await _tab()   # the pad -> the asteroid field
	await _frames(20)
	HUD.teach("", "held")
	check(tree.paused, "paused by the beat")
	await _tab()
	check_eq(_mode.section(), "run")
	check(not tree.paused and not HUD.is_teaching(), "the beat is gone")
	Debug.skip()  # what F1 and Shift+Enter send
	await _frames()
	check(_mode.mission() != null, "past the card")


func test_a_lost_mission_moves_on_and_the_haul_is_still_sieved() -> void:
	await _new_game()
	await _tab()   # the pad -> the asteroid field
	await _tab()
	await _into()
	_mode.mission().finish({"kind": "prospect", "reason": "destroyed", "banked": 0, "site_id": "deep_canyon"})
	await _frames()
	check_eq(_mode.section(), "dig", "no retry screen, no dead end")
	await _into()
	_mode.mission().finish({"kind": "dig", "reason": "destroyed", "ore": 0})
	await _frames()
	check_eq(_mode.section(), "chase", "a lost rover moves on too")
	await _into()
	_mode.mission().finish({"kind": "chase", "reason": "caught"})
	await _frames()
	check_eq(_mode.section(), "home")
	var iron := Economy.amount("iron")
	await _into()
	check(_mode.screen() is ResultsScreen, "the Back safe page")
	check(Economy.amount("iron") > iron, "ore counted into the store")


## Straight to The Silence's fight.
func _to_the_fight() -> void:
	await _new_game()
	for i in 20:
		if _mode.section() == "silence" and not _mode.on_title():
			return
		await _tab()


func test_the_final_fight_plays_itself_in_full_and_ignores_the_presenters_keys() -> void:
	await _to_the_fight()
	var arena: Mission = _mode.mission()
	check(arena.autoplay, "the autopilot flies")
	check(arena.get_node_or_null("DemoCut") == null, "the whole fight: no cut, no time limit")
	check(not arena.is_processing_unhandled_input(), "stray keys do nothing")
	check_eq(arena.fight.missiles, 8, "pre-equipped")
	check(arena.fight.lance, "with the lance")


func test_a_lost_fight_starts_again_and_a_won_one_is_to_be_continued() -> void:
	await _to_the_fight()
	var first: Mission = _mode.mission()
	first.finish({"kind": "silence", "won": false, "reason": "wrecked"})
	await _frames()
	check_eq(_mode.section(), "silence", "no dead end")
	check(not _mode.on_title() and _mode.mission() != null and _mode.mission() != first,
			"straight back into a new fight")
	_mode.mission().finish({"kind": "silence", "won": true, "reason": "core_destroyed", "time": 90.0})
	await _frames()
	check_eq(_mode.section(), "tbc")
	var text := ""
	for l: Label in _mode.screen().find_children("*", "Label", true, false):
		text += l.text
	check_eq(text, StoryText.text("titles", "to_be_continued"))
	_mode._process(Tuning.SILENCE_DEMO_CARD_S + 0.1)
	await _frames()
	check_eq(_mode.section(), "end", "then the end card")


func _to(section: String) -> void:
	await _new_game()
	for i in 20:
		if _mode.section() == section and not _mode.on_title():
			return
		await _tab()


func test_the_run_is_a_real_prospecting_run_with_a_weapon_and_lessons() -> void:
	await _to("run")
	var run: Mission = _mode.mission()
	check(not run.is_tutorial() and RunState.kind == "prospect", "the endless kind")
	check("rover_cannon" in Loadout.fitted_weapons(), "F fires")
	run.get("_endless").update(0.0, 1000.0, 0.0)   # the road as far as the run goes
	var level: RunLevel = run.true_rover().level
	var types: Array = level.hazards.map(func(h: Dictionary) -> String: return h["type"])
	check("rock" in types and "lava" in types, "rocks and the ridge to jump")
	check(not level.pads.is_empty() and level.pads[0] > 300.0, "an uplink pad, after a drive")
	var coach: Node = run.get_node("PresentCoach")
	var taught: Array[String] = []
	for d in range(0, 900, 4):
		var id: String = coach.due(float(d))
		if id != "":
			taught.append(id)
	for id: String in ["run_soil", "run_lanes", "run_speed", "run_ridge", "run_fire", "run_pad", "run_falling"]:
		check(taught.count(id) == 1, "%s taught once, got %s" % [id, taught])
	check(run.get_meta("return_after_m") >= 800.0, "about 75-90 s before home")


func test_the_hub_is_alive_browsable_and_saves_nothing() -> void:
	var slot := FileAccess.get_file_as_string(SaveGame.path(SaveGame.AUTO_SLOT))
	await _to("hub")
	var hub: Globe = _mode.screen() as Globe
	check(hub != null and hub.page == "base", "opens on the base")
	check(GameState.buildings.size() >= 4 and Economy.amount("iron") > 0, "built and stocked")
	check(not GameState.demo_mode, "the real hub, goal card and all")
	for tab: String in ["globe", "upgrades", "base"]:
		hub.tabs.button(tab).pressed.emit()
		await _frames()
		check_eq(hub.page, tab)
	check(not hub.tabs.button("loadout").visible, "no way to a mission by tab")
	hub.show_page("globe")
	hub.proceed()   # a site's Surface run
	await _frames()
	check_eq(_mode.section(), "hub", "a launch goes nowhere")
	check_eq(FileAccess.get_file_as_string(SaveGame.path(SaveGame.AUTO_SLOT)), slot, "no slot written")
	await _tab()
	check(_mode.section() == "silence" and GameState.demo_mode, "Tab on, the demo back")
	await _tab(true)
	check_eq(_mode.section(), "hub", "Shift+Tab back")


func test_under_autoplay_the_hub_turns_its_own_pages() -> void:
	await _to("hub")
	_mode._autoplay = true
	var pages: Array[String] = [_mode.screen().page]
	for i in 3:
		_mode._process(5.1)
		await _frames()
		if _mode.section() == "hub":
			pages.append(_mode.screen().page)
	check_eq(pages, ["base", "globe", "upgrades"] as Array[String])
	check_eq(_mode.section(), "silence")


func test_tab_on_the_pad_jumps_to_the_asteroid_field_and_again_to_the_run() -> void:
	await _new_game()
	await _frames(20)
	var launch: Mission = _mode.mission()
	check(launch.in_prologue(), "on the pad")
	await _tab()
	check_eq(_mode.section(), "launch", "still the launch")
	check(_mode.mission() == launch and not launch.in_prologue(), "in the field")
	check_eq(launch._phase, "field")
	check(launch.find_child("EarthLaunch", false, false) == null, "the pad and its rumble are gone")
	check_near(Link.delay, Tuning.LAUNCH_DELAY_CLIMB, 0.1, "the delay ramp starts as normal")
	await _tab(true)
	check(_mode.mission() != launch and _mode.mission().in_prologue(), "Shift+Tab: the pad again")
	await _tab()
	await _tab()
	check_eq(_mode.section(), "run", "the second Tab")


func test_the_hub_is_stocked_so_nothing_is_locked_or_unaffordable() -> void:
	await _to("hub")
	for r: String in Economy.RESOURCES:
		check_eq(Economy.amount(r), 999, r)
	check_eq([GameState.echo_shards, GameState.water, GameState.propellant], [999, 999, 999])
	for flag: String in ["precision_optics", "relay_satellite", "unlocked_armoury", "unlocked_greenhouse",
			"unlocked_sensor_mast_t2"]:
		check(StoryDirector.flag(flag), flag)
	check_eq([Buildings.tier("optics_lab"), Buildings.tier("return_launcher"),
			Buildings.tier("comms_array"), Buildings.tier("defence_grid")], [0, 0, 1, 0])
	for id: String in ["optics_lab", "return_launcher", "comms_array", "defence_grid"]:
		check(Buildings.can_build(id)["ok"], "%s: %s" % [id, Buildings.can_build(id)["reason"]])
	check_eq(GameState.camera_tier, 1, "Mk I to start")


## The text of the hub's camera notes.
func _notes() -> String:
	var out := ""
	for l: Label in _mode.find_children("*", "Label", true, false):
		out += l.text + "\n"
	return out


func test_optics_upgrades_sharpen_the_hub_from_the_base_card_and_the_tree() -> void:
	var slot := FileAccess.get_file_as_string(SaveGame.path(SaveGame.AUTO_SLOT))
	var quality: int = GraphicsSettings.current.quality
	GraphicsSettings.current.quality = 2   # High draws every feed at Mk III or better
	await _to("hub")
	var hub: Globe = _mode.screen()
	var base: Control = hub.page_node()
	var feed: FeedView = base.feed
	check_eq(GraphicsSettings.look_tier(GameState.camera_tier), 1, "the picture is Mk I too")
	var iron := Economy.amount("iron")
	base.select("optics_lab")   # the BASE plot card: build
	base.ui.open_menu()
	base.ui.confirm()
	await _frames()
	check_eq([Buildings.tier("optics_lab"), GameState.camera_tier, feed.tier], [1, 2, 2])
	check_eq(GraphicsSettings.look_tier(GameState.camera_tier), 2, "drawn sharper")
	check(Economy.amount("iron") < iron, "paid")
	check("CAM MK II" in _notes(), _notes())
	hub.show_page("upgrades")   # the UPGRADES tree: Mk III, then Mk IV
	await _frames()
	for tier: int in [2, 3]:
		iron = Economy.amount("iron")
		base.ui._upgrades.select("optics_lab:%d" % tier)
		base.ui._upgrades.buy()
		await _frames()
		check_eq([Buildings.tier("optics_lab"), GameState.camera_tier, feed.tier], [tier, tier + 1, tier + 1])
		check_eq(GraphicsSettings.look_tier(GameState.camera_tier), tier + 1)
		check(Economy.amount("iron") < iron, "paid")
	check_eq(FileAccess.get_file_as_string(SaveGame.path(SaveGame.AUTO_SLOT)), slot, "no slot written")
	await _tab()
	check_eq(GraphicsSettings.current.quality, 2, "the presenter's graphics setting is back")
	GraphicsSettings.current.quality = quality


func test_the_base_card_upgrades_the_optics_lab_too() -> void:
	await _to("hub")
	var base: Control = (_mode.screen() as Globe).page_node()
	GameState.buildings["optics_lab"] = 1
	base.refresh()
	base.select("optics_lab")
	base.ui.open_menu()
	base.ui.confirm()
	await _frames()
	check_eq([Buildings.tier("optics_lab"), GameState.camera_tier], [2, 3])


func test_the_dig_is_driven_by_hand_and_taught_on_the_l1_cave() -> void:
	await _to("dig")
	var dig: Mission = _mode.mission()
	check_eq(dig.scene_file_path, "res://missions/dig/Dig.tscn")
	check_eq(dig.level()["id"], "deep_canyon")
	check_eq(dig.world().layer, 1, "the L1 cave")
	check(dig.teach() != null, "the five beats")
	check_near(Link.delay, Tuning.DIG_TUTORIAL_DELAY, 0.01, "under the delay")


func test_back_at_the_shaft_with_ore_the_rover_is_lifted_home() -> void:
	await _to("dig")
	var dig: Mission = _mode.mission()
	_mode._process(0.1)
	check_eq(Link.in_flight_commands().size(), 0, "empty at the shaft: carry on")
	dig.world().cargo = {"lumenite": 4}
	_mode._process(0.1)
	_mode._process(0.1)
	var sent := Link.in_flight_commands()
	check_eq(sent.size(), 1, "one lift, once")
	check_eq(sent[0]["cmd"].get("op"), "lift")
	check_eq(sent[0]["cmd"].get("to"), 0)


## The arena is built and its effects drawn under the title card: the clock, the
## music and the autopilot wait for the reveal.
func test_the_final_fight_is_warmed_under_its_card_before_it_starts() -> void:
	await _to("hub")
	await _tab()
	check(_mode.section() == "silence" and _mode.on_title(), "the card")
	await _frames(2)
	var arena: Mission = _mode.mission()
	check(arena != null, "already built behind the card")
	check(_mode.screen() != null, "the card still covers it")
	check(arena.find_child("SilenceWarm", true, false) != null, "drawing one of each effect")
	var at := Link.now
	await _frames(3)
	if _mode.on_title():
		check_near(Link.now, at, 0.001, "the fight's clock waits")
		check(not arena.is_physics_processing(), "and so does the fight")
		check(Audio.music_track() != "final_boss", "and its music")
	for i in 600:
		if not _mode.on_title():
			break
		await tree.process_frame
	await _frames()
	check(_mode.mission() == arena, "the same arena is revealed")
	check(_mode.screen() == null, "card gone")
	check(arena.is_physics_processing() and Link.auto_step, "the fight runs")
	check_eq(Audio.music_track(), "final_boss")
	check(arena.find_child("SilenceWarm", true, false) == null, "the samples are gone")


func test_leaving_during_the_warm_up_leaves_the_clock_running() -> void:
	await _to("hub")
	await _tab()
	await _frames(2)
	await _tab(true)
	check_eq(_mode.section(), "hub")
	check(Link.auto_step, "not left frozen")
