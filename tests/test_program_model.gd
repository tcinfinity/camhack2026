extends "res://tests/TestCase.gd"
## Program editing operations used by the block editor (blocks/ProgramModel.gd).
## Paths follow CONTRACTS §5: a block path alternates index and child-list name; a list
## path is a block path plus the child-list name ([] is the top level).

const Model := preload("res://blocks/ProgramModel.gd")


func _sample() -> Array:
	return [
		{"op": "forward", "n": 2},
		{"op": "repeat", "n": 3, "body": [
			{"op": "drill"},
			{"op": "if", "cond": "rock_ahead", "then": [{"op": "turn_left"}], "else": []},
		]},
		{"op": "turn_right"},
	]


func _ops(list: Array) -> Array:
	return list.map(func(b: Dictionary) -> String: return b["op"])


func test_new_blocks_have_editable_defaults() -> void:
	check_eq(Model.new_block("forward"), {"op": "forward", "n": 1}, "forward")
	check_eq(Model.new_block("wait"), {"op": "wait", "n": 1}, "wait")
	check_eq(Model.new_block("drill"), {"op": "drill"}, "drill")
	check_eq(Model.new_block("repeat"), {"op": "repeat", "n": 2, "body": []}, "repeat")
	check_eq(Model.new_block("repeat_until"),
		{"op": "repeat_until", "cond": "at_base", "body": []}, "repeat_until")
	check_eq(Model.new_block("if"),
		{"op": "if", "cond": "rock_ahead", "then": [], "else": []}, "if")


func test_get_block_and_list_follow_paths() -> void:
	var p := _sample()
	check_eq(Model.get_block(p, [1, "body", 1])["op"], "if", "nested block")
	check_eq(Model.get_block(p, [1, "body", 1, "then", 0])["op"], "turn_left", "deeper")
	check_eq(_ops(Model.get_list(p, [1, "body"])), ["drill", "if"], "child list")
	check_eq(Model.get_list(p, []).size(), 3, "top level")


func test_insert_into_nested_list() -> void:
	var p := _sample()
	Model.insert(p, [1, "body", 1, "else"], 0, Model.new_block("drill"))
	check_eq(_ops(Model.get_list(p, [1, "body", 1, "else"])), ["drill"], "else list")
	Model.insert(p, [], 99, Model.new_block("wait"))
	check_eq(_ops(p).back(), "wait", "index past the end appends")


func test_remove_returns_the_block() -> void:
	var p := _sample()
	var removed := Model.remove(p, [1, "body", 0])
	check_eq(removed["op"], "drill", "removed")
	check_eq(_ops(Model.get_list(p, [1, "body"])), ["if"], "left behind")


func test_move_down_within_one_list() -> void:
	var p := _sample()
	# Drop block 0 at index 3 (after the last block): the removal shifts the target.
	check(Model.move(p, [0], [], 3), "moved")
	check_eq(_ops(p), ["repeat", "turn_right", "forward"], "order")


func test_move_up_within_one_list() -> void:
	var p := _sample()
	check(Model.move(p, [2], [], 0), "moved")
	check_eq(_ops(p), ["turn_right", "forward", "repeat"], "order")


func test_move_into_another_list() -> void:
	var p := _sample()
	check(Model.move(p, [2], [1, "body", 1, "then"], 1), "moved")
	check_eq(_ops(p), ["forward", "repeat"], "top level")
	check_eq(_ops(Model.get_list(p, [1, "body", 1, "then"])), ["turn_left", "turn_right"], "then list")


func test_move_out_of_a_nested_list_before_its_parent() -> void:
	var p := _sample()
	check(Model.move(p, [1, "body", 1, "then", 0], [], 1), "moved")
	check_eq(_ops(p), ["forward", "turn_left", "repeat", "turn_right"], "top level")
	check(Model.get_list(p, [2, "body", 1, "then"]).is_empty(), "then list emptied")


func test_cannot_move_a_block_into_itself() -> void:
	var p := _sample()
	var before := JSON.stringify(p)
	check(not Model.move(p, [1], [1, "body"], 0), "into its own body")
	check(not Model.move(p, [1], [1, "body", 1, "then"], 0), "into a grandchild list")
	check_eq(JSON.stringify(p), before, "program unchanged")


func test_move_to_the_same_place_is_harmless() -> void:
	var p := _sample()
	var before := JSON.stringify(p)
	check(Model.move(p, [1], [], 1), "before itself")
	check(Model.move(p, [1], [], 2), "after itself")
	check_eq(JSON.stringify(p), before, "program unchanged")


func test_path_key_matches_telemetry_paths() -> void:
	# Telemetry may carry floats once it has been through JSON; keys must still match.
	check_eq(Model.path_key([1, "body", 0]), Model.path_key([1.0, "body", 0.0]), "int vs float")
	check(Model.path_key([1]) != Model.path_key([1, "body", 0]), "distinct paths differ")
