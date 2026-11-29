extends "res://tests/TestCase.gd"
## The Esc menu's "Save and return to main menu": from the hub it saves to the
## slot in play; out of a mission it asks first and writes nothing, so the cargo
## of the run is gone.

var _main: Node
var _snap := {}
var _demo := false
var _slot := 1


func before() -> void:
	_snap = SaveGame.snapshot()
	_slot = SaveGame.current_slot
	_demo = GameState.demo_mode
	GameState.demo_mode = false
	_remove()
	SaveGame.new_game()
	SaveGame.current_slot = 3


## Not a coroutine: the runner does not wait for after(), so anything put back
## behind an await lands in the next test (#329 left the shield fitted and
## --demo on for the run tests).
func after() -> void:
	Controls.settings_menu.close()
	if is_instance_valid(_main):
		_main.free()  # its _exit_tree runs now, before the restore below
	_main = null
	tree.paused = false
	if RunState.active:
		RunState.finish("returned")
	RunState.kind = ""
	_remove()
	GameState.demo_mode = _demo
	SaveGame.restore(_snap)
	SaveGame.current_slot = _slot
	Link.reset(0.0)
	HUD.clear()
	HUD.set_mode("")


func _remove() -> void:
	for n in range(1, SaveGame.SLOTS + 1):
		SaveGame.delete_slot(n)


func _frames(n := 4) -> void:
	for i in n:
		await tree.process_frame


func _start(step: String) -> void:
	_main = load("res://Main.tscn").instantiate()
	tree.root.add_child(_main)
	await _frames()
	if step != "splash":
		_main._go(step)
		await _frames()


func _launch(kind: String) -> void:
	await _start("globe")
	Economy.earn({"iron": 30})
	GameState.story["deposits"] = ["deep_canyon"]
	_main._screen.select("deep_canyon")
	_main._screen.confirm(kind)
	await _frames()
	_main._screen.confirm()
	await _frames(20)


func _menu() -> SettingsMenu:
	Controls.settings_menu.open()
	return Controls.settings_menu


func _saved_iron(slot: int) -> int:
	return int(SaveGame.slot_info(slot).get("economy", {}).get("iron", -1))


func test_the_button_is_not_on_the_splash_or_without_the_game() -> void:
	var menu := _menu()
	check(not menu.title_button.visible, "no game running")
	menu.close()
	await _start("splash")
	menu = _menu()
	check(not menu.title_button.visible, "on the splash")


func test_from_the_hub_it_saves_the_slot_in_play_and_lands_on_the_splash() -> void:
	await _start("globe")
	Economy.reset()
	Economy.earn({"iron": 12})
	GameState.story["only_in_memory"] = true  # nothing signals this
	var menu := _menu()
	check(menu.title_button.visible, "offered at the hub")
	menu.title_button.pressed.emit()
	await _frames()
	check_eq(_main.step, "splash", "no confirm: on the splash")
	check(not menu.is_open() and not tree.paused, "menu closed, not paused")
	check_eq(_saved_iron(3), 12, "slot 3 saved")
	check(SaveGame.slot_info(3)["story"].has("only_in_memory"), "as it was at the press")
	check(not SaveGame.has_slot(1), "no other slot")
	_main._screen.show_list("load")
	check(_main._screen.row_text("auto").begins_with("slot 3"), "Load shows it")
	check(_main._screen.start_load(3), "and it loads")
	await _frames()
	check_eq([_main.step, Economy.amount("iron")], ["globe", 12], "back at the hub")


func test_mid_run_it_asks_and_stay_goes_on_playing() -> void:
	await _launch("run")
	var menu := _menu()
	menu.title_button.pressed.emit()
	check_eq(menu.confirm_text(), "Leave the mission? Unbanked cargo is lost.", "one line")
	check_eq(_main.step, "run", "still there")
	menu.stay_button.pressed.emit()
	check(menu.is_open() and menu.confirm_text() == "", "back to the settings")
	menu.close()
	check(_main.mission() != null and not tree.paused, "playing on")


func test_leaving_mid_run_banks_nothing_and_keeps_the_hub_save() -> void:
	await _launch("run")
	var on_disk := _saved_iron(3)
	check(on_disk >= 0, "saved on leaving the hub")
	RunState.scoop(8)
	Economy.earn({"iron": 99})  # anything since the hub
	var banked: Array[int] = []
	var hear := func(amount: int) -> void: banked.append(amount)
	RunState.banked_cargo.connect(hear)
	var menu := _menu()
	menu.title_button.pressed.emit()
	menu.leave_button.pressed.emit()
	await _frames()
	RunState.banked_cargo.disconnect(hear)
	check_eq(_main.step, "splash", "on the splash")
	check(_main.mission() == null and not tree.paused, "the mission is gone, not paused")
	check(not RunState.active, "the run is closed")
	check_eq(banked, [] as Array[int], "nothing banked")
	check_eq(_saved_iron(3), on_disk, "the slot is the hub's")


## A dig closes its own run as "returned" when it leaves the tree, which would
## bank the hold.
func test_leaving_mid_dig_banks_nothing() -> void:
	await _launch("dig")
	check_eq(_main.step, "dig", "digging")
	RunState.scoop(4)
	var banked: Array[int] = []
	var hear := func(amount: int) -> void: banked.append(amount)
	RunState.banked_cargo.connect(hear)
	var menu := _menu()
	menu.title_button.pressed.emit()
	menu.leave_button.pressed.emit()
	await _frames()
	RunState.banked_cargo.disconnect(hear)
	check_eq([_main.step, banked], ["splash", [] as Array[int]], "nothing banked")


func test_the_keyboard_presses_it() -> void:
	await _start("globe")
	var menu := _menu()
	await _frames()
	menu.title_button.grab_focus()
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.physical_keycode = KEY_ENTER
	enter.pressed = true
	tree.root.push_input(enter)
	enter = enter.duplicate()
	enter.pressed = false
	tree.root.push_input(enter)
	await _frames()
	check_eq(_main.step, "splash", "Enter")


func test_the_demo_returns_without_writing() -> void:
	await _start("globe")
	_remove()
	GameState.demo_mode = true
	_menu().title_button.pressed.emit()
	await _frames()
	check_eq(_main.step, "splash", "on the splash")
	check(not SaveGame.has_slot(3), "nothing written")


func test_leaving_over_a_cutscene_neither_marks_it_seen_nor_moves_on() -> void:
	await _start("globe")
	Cutscene.play("first_solkin")
	await _frames()
	_menu().title_button.pressed.emit()
	await _frames(8)
	check_eq(_main.step, "splash", "on the splash")
	check(not Cutscene.is_playing() and not tree.paused, "nothing left running")
	check(not SaveGame.slot_info(3)["story"].has("seen_cutscene_first_solkin"), "still to be seen")


func test_the_pitch_goes_back_to_its_own_title() -> void:
	GameState.demo_mode = true
	await _start("splash")
	_main._screen.free()  # as under --present: Main has no flow of its own
	_main._screen = null
	_main.step = ""
	var pitch: Node = load("res://scenes/PresentMode.gd").new()
	_main.add_child(pitch)
	await _frames(8)
	var menu := _menu()
	check(not menu.title_button.visible, "not on the pitch's title")
	menu.close()
	Debug.skip()  # New game: on to the pad
	await _frames(20)
	menu = _menu()
	check(menu.title_button.visible, "offered in the pitch")
	menu.title_button.pressed.emit()
	menu.leave_button.pressed.emit()
	await _frames(8)
	check_eq(pitch.section(), "splash", "the pitch's title")
	check(pitch.mission() == null and not tree.paused, "clean")
	check(not SaveGame.has_slot(3), "nothing written")


## The runner calls after() without waiting: what a test changed is back at once.
func test_after_puts_everything_back_before_it_returns() -> void:
	var fitted := Loadout.modules.duplicate()
	await _start("globe")
	GameState.demo_mode = true
	Loadout.modules.append("shield")
	after()
	check_eq(GameState.demo_mode, _demo, "--demo as it was")
	check_eq(Loadout.modules, fitted, "nothing left fitted")
	check(_main == null, "Main gone")
	before()  # the runner's own after() follows


## Every mission is torn down part-way through, then the game is played again.
func test_any_mission_can_be_left() -> void:
	await _start("splash")
	for id: String in ["launch", "landing", "run", "chase", "dig", "mining", "silence"]:
		_main._go(id)
		await _frames(30)
		var menu := _menu()
		menu.title_button.pressed.emit()
		menu.leave_button.pressed.emit()
		await _frames(10)
		check_eq(_main.step, "splash", "left " + id)
		check(_main.mission() == null and not tree.paused, "clean after " + id)
