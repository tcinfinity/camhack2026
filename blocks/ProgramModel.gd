class_name ProgramModel
extends RefCounted
## Editing operations on a program (docs/CONTRACTS.md §5), used by the block editor.
## All functions change the program in place.
##
## A block path alternates index and child-list name: [1, "body", 0].
## A list path is a block path followed by a child-list name: [1, "body"]; [] is the top level.

const ACTIONS: Array[String] = ["forward", "turn_left", "turn_right", "drill", "wait", "move_to_safe_tile",
	"turn_up", "turn_down", "extract", "brace", "return_to_shaft", "go_to_shaft", "lift_to", "use"]
const CONTROLS: Array[String] = ["repeat", "repeat_until", "if"]
const CONDITIONS: Array[String] = ["rock_ahead", "ore_here", "battery_low", "at_base",
	"quake_warning", "eruption_warning", "debris_overhead", "in_danger_zone"]
## Child lists each op owns, in display order.
const CHILD_LISTS := {"repeat": ["body"], "repeat_until": ["body"], "if": ["then", "else"]}


static func new_block(op: String) -> Dictionary:
	match op:
		"forward", "wait":
			return {"op": op, "n": 1}
		"lift_to":
			return {"op": op, "n": 2}
		"repeat":
			return {"op": op, "n": 2, "body": []}
		"repeat_until":
			return {"op": op, "cond": "at_base", "body": []}
		"if":
			return {"op": op, "cond": "rock_ahead", "then": [], "else": []}
		"use":
			return {"op": op, "item": "echo_probe"}
	return {"op": op}


static func child_lists(block: Dictionary) -> Array:
	return CHILD_LISTS.get(block.get("op", ""), [])


static func get_list(program: Array, list_path: Array) -> Array:
	var list := program
	var i := 0
	while i + 1 < list_path.size():
		var block: Dictionary = list[int(list_path[i])]
		list = block[list_path[i + 1]]
		i += 2
	return list


static func get_block(program: Array, path: Array) -> Dictionary:
	return get_list(program, path.slice(0, -1))[int(path[-1])]


static func insert(program: Array, list_path: Array, index: int, block: Dictionary) -> void:
	var list := get_list(program, list_path)
	list.insert(clampi(index, 0, list.size()), block)


static func remove(program: Array, path: Array) -> Dictionary:
	var list := get_list(program, path.slice(0, -1))
	var block: Dictionary = list[int(path[-1])]
	list.remove_at(int(path[-1]))
	return block


## Moves the block at `path` so it lands at `index` of the list at `to_list`, where `index`
## counts positions in that list as it was BEFORE the move (what the user pointed at).
## Returns false, changing nothing, if the target is inside the moved block.
static func move(program: Array, path: Array, to_list: Array, index: int) -> bool:
	if starts_with(to_list, path):
		return false
	var from_list := path.slice(0, -1)
	var from_index := int(path[-1])
	var same_list := path_key(from_list) == path_key(to_list)
	# The removal can shift the target list's own path if it sits after the block in an
	# ancestor list, so resolve the target list before removing.
	var target := get_list(program, to_list)
	var block := remove(program, path)
	if same_list and from_index < index:
		index -= 1
	target.insert(clampi(index, 0, target.size()), block)
	return true


## A string key for a path that ignores int/float differences (telemetry vs editor).
static func path_key(path: Array) -> String:
	var parts := PackedStringArray()
	for p: Variant in path:
		parts.append(str(int(p)) if p is float or p is int else str(p))
	return "/".join(parts)


static func starts_with(path: Array, prefix: Array) -> bool:
	if path.size() < prefix.size():
		return false
	return path_key(path.slice(0, prefix.size())) == path_key(prefix)
