extends "res://tests/TestCase.gd"
## The dev panel's "Add resources" row (Timothy's playtest request).

var panel: DevPanel


func before() -> void:
	SaveGame.new_game()
	panel = DevPanel.new()
	tree.root.add_child(panel)
	panel.visible = true


func after() -> void:
	SaveGame.watch(false)
	panel.free()
	SaveGame.new_game()


## What the player owns of `id`, wherever the game keeps it.
func _owned(id: String) -> int:
	return int(GameState.get(id)) if id in ["echo_shards", "water", "propellant"] else Economy.amount(id)


func _pick(id: String) -> void:
	for i in panel._res_picker.item_count:
		if panel._res_picker.get_item_metadata(i) == id:
			panel._res_picker.select(i)
			return
	check(false, "the picker lists %s" % id)


func test_the_picker_lists_every_resource() -> void:
	var listed: Array = range(panel._res_picker.item_count).map(
			func(i: int) -> String: return panel._res_picker.get_item_metadata(i))
	for id: String in Economy.RESOURCES + ["echo_shards", "water", "propellant"]:
		check(id in listed, "lists %s (%s)" % [id, listed])
	check_eq(listed.size(), Economy.RESOURCES.size() + 3, "and nothing else")


func test_add_pays_the_typed_amount_of_the_picked_resource() -> void:
	_pick("lumenite")
	panel._res_amount.text = "100"
	panel._res_add.pressed.emit()
	check_eq(Economy.amount("lumenite"), 100, "lumenite")
	check_eq(Economy.amount("iron"), 0, "nothing else")
	check_eq(panel._res_note.text, "+100 lumenite", "confirmation")


func test_add_pays_the_stores_kept_outside_economy() -> void:
	for id: String in ["echo_shards", "water", "propellant"]:
		var heard := [0]
		var listen := func() -> void: heard[0] += 1
		Economy.changed.connect(listen)
		_pick(id)
		panel._res_amount.text = "7"
		panel._res_add.pressed.emit()
		Economy.changed.disconnect(listen)
		check_eq(_owned(id), 7, id)
		check_eq(heard[0], 1, "%s: the hub is told" % id)
	check_eq(panel._res_note.text, "+7 propellant", "confirmation")


func test_add_to_all_pays_every_resource_once() -> void:
	panel._res_amount.text = "50"
	panel._res_add_all.pressed.emit()
	for id: String in Economy.RESOURCES + ["echo_shards", "water", "propellant"]:
		check_eq(_owned(id), 50, id)
	check_eq(panel._res_note.text, "+50 of everything", "confirmation")


func test_quick_choices_fill_the_amount() -> void:
	var texts: Array = []
	for b: Button in panel._res_quick:
		b.pressed.emit()
		texts.append(panel._res_amount.text)
	check_eq(texts, ["10", "50", "100", "500"], "quick amounts")


func test_a_bad_amount_pays_nothing() -> void:
	for bad: String in ["", "0", "-5", "lots", "1.5"]:
		panel._res_amount.text = bad
		panel._res_add.pressed.emit()
		panel._res_add_all.pressed.emit()
		check_eq(Economy.amount("iron"), 0, "'%s'" % bad)
		check(panel._res_note.text.contains("whole number"), "'%s' says why (%s)" % [bad, panel._res_note.text])


func test_at_the_hub_what_is_added_is_saved() -> void:
	SaveGame.watch(true)
	panel._res_amount.text = "10"
	panel._res_add_all.pressed.emit()
	await tree.process_frame
	await tree.process_frame
	Economy.reset()
	GameState.reset_base()
	SaveGame.watch(false)  # saves the emptied stores over the slot; the .bak holds the add
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(
			SaveGame.path(SaveGame.AUTO_SLOT) + ".bak"))
	check_eq(int(saved["economy"]["iron"]), 10, "iron")
	check_eq(int(saved["echo_shards"]), 10, "echo shards")


func test_soaks_get_no_resource_row() -> void:
	check(not DevPanel.resources_allowed(PackedStringArray(["--demo", "--autoplay", "--soak"])), "demo soak")
	check(not DevPanel.resources_allowed(PackedStringArray(["--full", "--autoplay"])), "full soak")
	check(DevPanel.resources_allowed(PackedStringArray([])), "play")
	check(DevPanel.resources_allowed(PackedStringArray(["--dev-panel", "--capture=x.png"])), "captures")


func _key(code: Key, ctrl := false) -> void:
	var k := InputEventKey.new()
	k.keycode = code
	k.physical_keycode = code
	k.unicode = code if code < 128 else 0
	k.pressed = true
	k.ctrl_pressed = ctrl
	tree.root.push_input(k)


func test_the_keyboard_alone_can_add() -> void:
	_key(KEY_TAB)
	check(panel._res_amount.has_focus(), "Tab goes to the amount")
	_key(KEY_DOWN)
	_key(KEY_DOWN)
	_key(KEY_UP)
	check_eq(panel._res_picker.get_item_metadata(panel._res_picker.selected), Economy.RESOURCES[1], "Up/Down pick")
	_key(KEY_2)  # typed over the selected default
	_key(KEY_5)
	_key(KEY_ENTER)
	check_eq(Economy.amount(Economy.RESOURCES[1]), 25, "Enter adds")
	check(not panel._res_amount.has_focus(), "and hands the keys back to the game")
	_key(KEY_TAB)
	_key(KEY_ENTER, true)
	check_eq(Economy.amount("iron"), 25, "Ctrl+Enter adds to all")
	_key(KEY_TAB)
	_key(KEY_ESCAPE)
	check(not panel._res_amount.has_focus(), "Esc leaves the field")


## Digits strike lanes and answer choices in some missions.
class Listener:
	extends Node
	var keys := 0
	func _input(_event: InputEvent) -> void:
		keys += 1


func test_typing_an_amount_does_not_reach_the_game() -> void:
	var listener := Listener.new()
	tree.root.add_child(listener)
	tree.root.move_child(listener, 0)  # hears _input after the panel
	_key(KEY_TAB)
	_key(KEY_3)
	check_eq(listener.keys, 0, "Tab and digits stop at the panel")
	check_eq(panel._res_amount.text, "3", "typed")
	listener.free()


func test_closing_the_panel_drops_the_keyboard() -> void:
	_key(KEY_TAB)
	panel.toggle()
	check(not panel._res_amount.has_focus(), "focus released")
	_key(KEY_TAB)
	check(not panel._res_amount.has_focus(), "Tab does nothing while closed")
