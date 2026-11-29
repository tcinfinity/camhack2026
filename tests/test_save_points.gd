extends "res://tests/TestCase.gd"
## When the game saves (the hub and the loadout, never mid-mission), and what the
## splash says and asks about the save.

var _main: Node
var _snap := {}
var _demo := false


func before() -> void:
	_snap = SaveGame.snapshot()
	_demo = GameState.demo_mode
	GameState.demo_mode = false
	SaveGame.new_game()
	_remove()


func after() -> void:
	if _main != null:
		_main.queue_free()
		await tree.process_frame
	if RunState.active:
		RunState.finish("returned")
	RunState.kind = ""
	_remove()
	GameState.demo_mode = _demo
	SaveGame.restore(_snap)
	Link.reset(0.0)
	HUD.clear()
	HUD.set_mode("")


func _remove() -> void:
	for suffix: String in ["", ".tmp", ".bak", ".unreadable"]:
		var p: String = SaveGame.path(SaveGame.AUTO_SLOT) + suffix
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func _frames(n := 3) -> void:
	for i in n:
		await tree.process_frame


func _saved(key: String) -> Variant:
	if not FileAccess.file_exists(SaveGame.path(SaveGame.AUTO_SLOT)):
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(SaveGame.path(SaveGame.AUTO_SLOT))).get(key)


func _hub() -> void:
	_main = load("res://Main.tscn").instantiate()
	tree.root.add_child(_main)
	await _frames()
	_main._go("globe")
	await _frames()


func test_what_is_done_at_the_hub_is_saved_at_once() -> void:
	await _hub()
	Economy.earn({"iron": 200, "ice": 50})
	await _frames()
	check_eq(int(_saved("economy")["iron"]), 200, "resources")
	Buildings.build("workshop")
	await _frames()
	check(_saved("buildings").has("workshop"), "a build")
	Loadout.set_chassis("prospector")
	await _frames()
	check_eq(_saved("loadout")["chassis"], "prospector", "the loadout")


func test_launching_saves_and_nothing_saves_mid_mission() -> void:
	await _hub()
	_main._screen.select("deep_canyon")
	_main._screen.confirm("run")
	await _frames()
	GameState.story["at_the_loadout"] = true  # nothing signals this
	_main._screen.confirm()
	await _frames()
	check_eq(_main.step, "run", "launched")
	check(_saved("story").has("at_the_loadout"), "saved on the way out")
	Economy.earn({"iron": 99})
	Loadout.on_craft_lost()
	await _frames()
	check_eq(int(_saved("economy").get("iron", 0)), 0, "not mid-mission")


func test_new_game_asks_before_replacing_a_save() -> void:
	Economy.earn({"iron": 4})
	SaveGame.autosave()
	var splash := _splash()
	var got := []
	splash.new_game.connect(func() -> void: got.append("new"))
	splash._buttons["new"].pressed.emit()
	splash._buttons["slot_1"].pressed.emit()
	check(got.is_empty() and splash.asking(), "asks first")
	check_eq(Economy.amount("iron"), 4, "nothing reset yet")
	splash._buttons["keep"].pressed.emit()
	check(got.is_empty() and not splash.asking(), "keep: back to the slots")
	splash._buttons["slot_1"].pressed.emit()
	splash._buttons["replace"].pressed.emit()
	check_eq(got, ["new"], "replace: starts")
	check_eq(int(_saved("economy")["iron"]), 4, "the old save stays until the new game reaches the hub")
	splash.free()


func test_new_game_does_not_ask_without_a_save_or_in_the_demo() -> void:
	for demo: bool in [false, true]:
		_remove()
		if demo:
			SaveGame.autosave()  # a rehearsal earlier in the same process
		GameState.demo_mode = demo
		var splash := _splash()
		var got := []
		splash.new_game.connect(func() -> void: got.append("new"))
		splash._buttons["new"].pressed.emit()
		check_eq(got, ["new"], "demo=%s starts at once" % demo)
		splash.free()


func test_the_splash_says_what_is_wrong_with_a_save() -> void:
	Economy.earn({"iron": 4})
	SaveGame.autosave()
	SaveGame.autosave()
	_write("garbage", "")
	var splash := _splash()
	check_eq(splash.note(), StoryText.text("titles", "save_backup"), "the save before")
	check(not splash._buttons["load"].disabled, "can continue")
	splash.free()
	_write("garbage", ".bak")
	splash = _splash()
	check_eq(splash.note(), StoryText.text("titles", "save_damaged"), "damaged")
	check(splash._buttons["load"].disabled, "cannot continue")
	await _frames()
	check(splash._buttons["new"].has_focus(), "New game focused")
	splash.free()
	_write(JSON.stringify({"version": 99}), "")
	splash = _splash()
	check_eq(splash.note(), StoryText.text("titles", "save_newer"), "newer")
	splash.free()
	for id: String in ["save_backup", "save_damaged", "save_newer", "new_game_ask"]:
		check(StoryText.text("titles", id) != id, id + " is written")


func _splash() -> Splash:
	var splash: Splash = load("res://scenes/Splash.tscn").instantiate()
	tree.root.add_child(splash)
	return splash


func _write(text: String, suffix: String) -> void:
	var f := FileAccess.open(SaveGame.path(SaveGame.AUTO_SLOT) + suffix, FileAccess.WRITE)
	f.store_string(text)
	f.close()
