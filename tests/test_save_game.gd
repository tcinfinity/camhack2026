extends "res://tests/TestCase.gd"
## SaveGame and the splash (CB-002 §1.1). Saves go to the scratch folder here.

var _snap := {}


func before() -> void:
	_snap = SaveGame.snapshot()
	_remove()


func after() -> void:
	_remove()
	SaveGame.restore(_snap)


func _remove() -> void:
	for p: String in [SaveGame.path(SaveGame.AUTO_SLOT), SaveGame.path(SaveGame.AUTO_SLOT) + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func test_tests_and_autoplay_never_write_the_players_save() -> void:
	# One folder per process: every worktree shares user://, so a fixed folder let
	# one test run delete or overwrite another's slot.
	check_eq(SaveGame.dir, "user://saves_test_%d" % OS.get_process_id(), "this process's folder")
	check(not SaveGame.path(1).begins_with(SaveGame.DIR + "/"), "not the player's folder")


func test_a_scratch_folder_starts_empty_and_is_removed_on_exit() -> void:
	SaveGame.autosave()  # stands in for a killed process whose id is reused
	var other: Node = load("res://autoload/SaveGame.gd").new()
	tree.root.add_child(other)
	check(not other.has_slot(SaveGame.AUTO_SLOT), "leftover slot cleared at start")
	other.autosave()
	other.free()
	check(not DirAccess.dir_exists_absolute(SaveGame.dir), "folder removed on exit")


func test_save_and_load_round_trip_everything() -> void:
	SaveGame.new_game()
	Economy.earn({"iron": 7, "areite": 2})
	Loadout.set_chassis("prospector")
	GameState.set_site_state("ash_ridge", "available")
	GameState.set_site_explored("deep_canyon", 0.5)
	GameState.story = {"landed": true, "story_run_done": true}
	GameState.solkin_trust = 2
	GameState.camera_tier = 3
	SiteRegistry.from_dict({"polar_rim": {"found": true, "progress_m": 120.0, "target_m": 500.0}})
	check(SaveGame.autosave(), "saved")
	check(SaveGame.has_slot(SaveGame.AUTO_SLOT), "slot exists")
	check(not FileAccess.file_exists(SaveGame.path(SaveGame.AUTO_SLOT) + ".tmp"), "no temp file left")
	SaveGame.new_game()
	check_eq(Economy.amount("iron"), 0, "new game empties the inventory")
	check_eq(GameState.site_state("ash_ridge"), "locked", "and resets sites")
	check(GameState.story.is_empty(), "and story")
	check(SaveGame.load_slot(SaveGame.AUTO_SLOT), "loaded")
	check_eq(Economy.amount("iron"), 7, "inventory")
	check_eq(Economy.amount("areite"), 2, "areite")
	check_eq(Loadout.chassis, "prospector", "loadout")
	check_eq(GameState.site_state("ash_ridge"), "available", "site state")
	check_near(GameState.site_explored("deep_canyon"), 0.5, 0.001, "explored")
	check_eq(GameState.story.get("landed"), true, "story flags")
	check_eq(GameState.solkin_trust, 2, "trust")
	check_eq(GameState.camera_tier, 3, "camera tier")
	check(SiteRegistry.is_found("polar_rim"), "prospects")


func test_slot_info_summarises_the_save() -> void:
	check(SaveGame.slot_info(SaveGame.AUTO_SLOT).is_empty(), "empty slot")
	SaveGame.new_game()
	Economy.earn({"ice": 4})
	SaveGame.autosave()
	var info := SaveGame.slot_info(SaveGame.AUTO_SLOT)
	check(info["saved_at"] > 1.0e9, "time")
	check_eq(int(info["economy"]["ice"]), 4, "resources")


func test_a_broken_save_does_not_load_or_change_anything() -> void:
	Economy.reset()
	Economy.earn({"iron": 3})
	DirAccess.make_dir_recursive_absolute(SaveGame.dir)
	var f := FileAccess.open(SaveGame.path(SaveGame.AUTO_SLOT), FileAccess.WRITE)
	f.store_string("{ not json")
	f.close()
	check(not SaveGame.load_slot(SaveGame.AUTO_SLOT), "refused")
	check_eq(Economy.amount("iron"), 3, "untouched")


func test_splash_new_game_and_load() -> void:
	var splash: Splash = load("res://scenes/Splash.tscn").instantiate()
	tree.root.add_child(splash)
	var got := []
	splash.new_game.connect(func() -> void: got.append("new"))
	check(splash._buttons["load"].disabled, "Load disabled with no save")
	Economy.earn({"iron": 9})
	splash.start_new_game()
	splash.start_new_game()
	check_eq(got, ["new"], "New Game once")
	check_eq(Economy.amount("iron"), 0, "fresh state")
	splash.free()

	Economy.earn({"lumenite": 5})
	SaveGame.autosave()
	Economy.reset()
	var again: Splash = load("res://scenes/Splash.tscn").instantiate()
	tree.root.add_child(again)
	again.continue_game.connect(func() -> void: got.append("continue"))
	check(not again._buttons["load"].disabled, "Load enabled with a save")
	check(again.start_load(), "loads")
	check_eq(got, ["new", "continue"], "continue_game")
	check_eq(Economy.amount("lumenite"), 5, "restored")
	again.free()


func test_splash_settings_and_back() -> void:
	var splash: Splash = load("res://scenes/Splash.tscn").instantiate()
	tree.root.add_child(splash)
	splash.show_settings(true)
	check(splash._settings.visible and not splash._menu.visible, "settings shown")
	splash.show_settings(false)
	check(splash._menu.visible and not splash._settings.visible, "back to the menu")
	splash.free()


func test_demo_mode_focuses_new_game_even_with_a_save() -> void:
	SaveGame.autosave()
	var was := GameState.demo_mode
	for demo: bool in [true, false]:
		GameState.demo_mode = demo
		var splash: Splash = load("res://scenes/Splash.tscn").instantiate()
		tree.root.add_child(splash)
		await tree.process_frame
		await tree.process_frame
		var want: Button = splash._buttons["new" if demo else "load"]
		check(want.has_focus(), "demo=%s focuses %s" % [demo, want.text])
		splash.free()
	GameState.demo_mode = was
