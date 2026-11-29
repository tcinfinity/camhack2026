extends "res://tests/TestCase.gd"
## The block editor UI, headless: rows, drag-and-drop through the same calls Godot makes,
## upload and the late highlight.

var editor: BlockEditor
var uploads: Array = []


func before() -> void:
	uploads = []
	editor = BlockEditor.new()
	editor.upload_requested.connect(func(p: Array, n: String) -> void: uploads.append([p, n]))
	tree.root.add_child(editor)
	editor.set_program([
		{"op": "forward", "n": 2},
		{"op": "repeat", "n": 3, "body": [{"op": "drill"}]},
		{"op": "if", "cond": "rock_ahead", "then": [], "else": [{"op": "turn_left"}]},
	])


func after() -> void:
	editor.free()


func _settle() -> void:
	await tree.process_frame


func _ops(list: Array) -> Array:
	return list.map(func(b: Dictionary) -> String: return b["op"])


func test_builds_a_row_for_every_block_including_nested_ones() -> void:
	for path: Array in [[0], [1], [1, "body", 0], [2], [2, "else", 0]]:
		check(editor.row(path) != null, "row for %s" % [path])
	check(editor.row([2, "then", 0]) == null, "no row in the empty then list")


func test_dropping_a_palette_block_inserts_it() -> void:
	var data := {"kind": "new", "op": "turn_right"}
	var target := editor.row([1, "body", 0])
	check(target._can_drop_data(Vector2(5, 2), data), "accepted on the top half")
	target._drop_data(Vector2(5, 2), data)
	await _settle()
	check_eq(_ops(editor.program[1]["body"]), ["turn_right", "drill"], "inserted before")
	check(editor.row([1, "body", 1]) != null, "rows rebuilt")


func test_dropping_on_the_bottom_half_inserts_after() -> void:
	await _settle()  # containers lay out on the next frame
	var target := editor.row([0])
	check(target.size.y > 10.0, "row has a height")
	target._drop_data(Vector2(5, target.size.y - 2), {"kind": "new", "op": "drill"})
	await _settle()
	check_eq(_ops(editor.program), ["forward", "drill", "repeat", "if"], "inserted after")


func test_drop_slot_fills_an_empty_body() -> void:
	var slot := editor.slot([2, "then"])
	check(slot != null, "slot exists")
	slot._drop_data(Vector2.ZERO, {"kind": "new", "op": "turn_left"})
	await _settle()
	check_eq(_ops(editor.program[2]["then"]), ["turn_left"], "then list")


func test_dragging_a_row_moves_the_block() -> void:
	var data: Variant = editor.row([0])._get_drag_data(Vector2.ZERO)
	check_eq(data, {"kind": "move", "path": [0]}, "drag data")
	editor.slot([1, "body"])._drop_data(Vector2.ZERO, data)
	await _settle()
	check_eq(_ops(editor.program), ["repeat", "if"], "top level")
	check_eq(_ops(editor.program[0]["body"]), ["drill", "forward"], "moved into the loop")


func test_a_block_cannot_be_dropped_inside_itself() -> void:
	var data: Variant = editor.row([1])._get_drag_data(Vector2.ZERO)
	check(not editor.row([1, "body", 0])._can_drop_data(Vector2(5, 2), data), "into own body")
	check(not editor.slot([1, "body"])._can_drop_data(Vector2.ZERO, data), "own body slot")


func test_dropping_a_row_on_the_palette_deletes_it() -> void:
	var data: Variant = editor.row([1, "body", 0])._get_drag_data(Vector2.ZERO)
	check(editor.palette._can_drop_data(Vector2.ZERO, data), "palette accepts program blocks")
	check(not editor.palette._can_drop_data(Vector2.ZERO, {"kind": "new", "op": "drill"}),
		"palette ignores its own blocks")
	editor.palette._drop_data(Vector2.ZERO, data)
	await _settle()
	check(editor.program[1]["body"].is_empty(), "deleted")


func test_delete_button_removes_a_block() -> void:
	editor.delete_block([0])
	await _settle()
	check_eq(_ops(editor.program), ["repeat", "if"], "deleted")


func test_upload_sends_a_copy_and_names_programs() -> void:
	editor.upload()
	editor.upload()
	check_eq(uploads.size(), 2, "two uploads")
	check_eq(uploads[0][0], editor.program, "same content")
	check(not is_same(uploads[0][0], editor.program), "a copy, so later edits don't leak")
	check(uploads[0][1] != uploads[1][1], "each upload gets its own name")


func test_highlight_follows_telemetry_paths() -> void:
	editor.upload()
	editor.show_telemetry([1.0, "body", 0.0], "running")
	check_eq(editor.row([1, "body", 0]).active, "run", "active row")
	editor.show_telemetry([2, "else", 0], "running")
	check_eq(editor.row([1, "body", 0]).active, "", "old row cleared")
	check_eq(editor.row([2, "else", 0]).active, "run", "new row")
	editor.show_telemetry([2, "else", 0], "crashed")
	check_eq(editor.row([2, "else", 0]).active, "crash", "crash")
	editor.show_telemetry([], "done")
	check_eq(editor.row([2, "else", 0]).active, "", "cleared when done")


func test_no_highlight_once_the_program_is_edited_after_upload() -> void:
	editor.upload()
	editor.row([0]).block["n"] = 5
	editor.edited()
	editor.show_telemetry([0], "running")
	check_eq(editor.row([0]).active, "", "paths may not match the edited program")


func test_stepper_and_condition_edit_the_block() -> void:
	var plus: Button = editor.row([0]).find_children("*", "Button", true, false) \
		.filter(func(b: Button) -> bool: return b.text == "+")[0]
	plus.pressed.emit()
	check_eq(editor.program[0]["n"], 3, "n incremented")
	var pick: OptionButton = editor.row([2]).find_children("*", "OptionButton", true, false)[0]
	pick.select(1)
	pick.item_selected.emit(1)
	check_eq(editor.program[2]["cond"], "rock_ahead", "cond")
	check_eq(editor.program[2].get("not", false), true, "negated")
	check_eq(JSON.parse_string(JSON.stringify(editor.program))[2]["not"], true, "survives JSON")


func test_abort_and_retreat_buttons_ask_the_mission() -> void:
	var asked: Array = []
	editor.interrupt_requested.connect(func(type: String) -> void: asked.append(type))
	editor.interrupt_button("abort").pressed.emit()
	editor.interrupt_button("retreat").pressed.emit()
	check_eq(asked, ["abort", "retreat"], "both interrupts")


func test_editor_names_a_retreat_and_an_abort() -> void:
	editor.upload()
	editor.show_telemetry([], "running", "RETREAT")
	check(editor._state_label.text.begins_with("ROVER RETREATING"), "retreat shown")
	editor.show_telemetry([], "done", "ABORTED")
	check_eq(editor._state_label.text, "PROGRAM ABORTED", "abort shown")


func test_new_sensor_blocks_are_in_the_palette_and_dropdown() -> void:
	check("move_to_safe_tile" in BlockPalette.OPS, "move to safe tile block")
	var conds: Array = BlockRow.COND_ITEMS.map(func(i: Array) -> String: return i[1])
	for c: String in ["quake_warning", "eruption_warning", "debris_overhead", "in_danger_zone"]:
		check(c in conds, c)


func test_a_dig_editor_offers_dig_blocks_and_shows_dig_programs() -> void:
	var dig := BlockEditor.new("dig")
	tree.root.add_child(dig)
	for op: String in ["turn_up", "turn_down", "extract", "return_to_shaft", "use"]:
		check(op in dig.palette.ops, "palette has %s" % op)
	check(not "move_to_safe_tile" in dig.palette.ops, "no mining-only blocks")
	var program := [
		{"op": "if", "cond": {"cond": "depth_gt", "n": 75}, "then": [{"op": "use", "item": "echo_probe"}], "else": []},
		{"op": "repeat_until", "cond": {"any": ["cargo_full", {"cond": "battery_lt", "n": 20}]}, "body": []},
		{"op": "if", "cond": "gas_ahead", "then": [{"op": "turn_down"}], "else": []},
	]
	dig.set_program(program)
	check_eq(dig.program, program, "conditions are kept as written")
	check_eq(BlockRow.cond_text(program[0]["cond"]), "depth > 75 m")
	check_eq(BlockRow.cond_text(program[1]["cond"]), "cargo full or battery < 20%")
	dig.drop({"kind": "new", "op": "drill"}, [], 0)
	check_eq(dig.program[0], {"op": "drill", "n": 1}, "dig drills count tiles")
	dig.drop({"kind": "new", "op": "if"}, [], 0)
	check_eq(dig.program[0]["cond"], "gas_ahead", "a dig if starts on a dig condition")
	var sent: Array = []
	dig.upload_requested.connect(func(_p: Array, n: String) -> void: sent.append(n))
	dig.upload()
	check_eq(sent, ["DIG_DEEP v1"], "dig upload name")
	dig.free()


func test_a_layered_dig_editor_offers_flat_moves_the_shaft_and_the_lift() -> void:
	var dig := BlockEditor.new("dig_layers")
	tree.root.add_child(dig)
	for op: String in ["forward", "turn_left", "turn_right", "go_to_shaft", "lift_to", "extract", "use"]:
		check(op in dig.palette.ops, "palette has %s" % op)
	for op: String in ["turn_up", "turn_down", "return_to_shaft", "move_to_safe_tile"]:
		check(not op in dig.palette.ops, "palette lacks %s" % op)
	dig.drop({"kind": "new", "op": "lift_to"}, [], 0)
	check_eq(dig.program[0], {"op": "lift_to", "n": 2})
	dig.drop({"kind": "new", "op": "use"}, [], 1)
	check_eq(dig.program[1], {"op": "use", "item": "deep_sonar"})
	dig.drop({"kind": "new", "op": "if"}, [], 2)
	await tree.process_frame  # the rows are rebuilt after a drop
	var offered: Array = []
	for pick: OptionButton in dig.row([2]).find_children("*", "OptionButton", true, false):
		for i in pick.item_count:
			offered.append(pick.get_item_text(i))
	for text: String in ["unmapped ahead", "on layer 2", "gas ahead", "hard rock ahead"]:
		check(text in offered, "offers %s" % text)
	# A layer condition loaded from JSON keeps its dropdown and its meaning.
	var program: Array = JSON.parse_string('[{"op":"if","cond":{"cond":"on_layer","n":4},"then":[],"else":[]}]')
	dig.set_program(program)
	var picks := dig.row([0]).find_children("*", "OptionButton", true, false)
	check_eq(picks.size(), 1)
	check_eq((picks[0] as OptionButton).text, "on layer 4")
	check_eq(BlockRow.cond_text(program[0]["cond"]), "on layer 4")
	var sent: Array = []
	dig.upload_requested.connect(func(_p: Array, n: String) -> void: sent.append(n))
	dig.upload()
	check_eq(sent, ["DIG_DEEP v1"])
	dig.free()
