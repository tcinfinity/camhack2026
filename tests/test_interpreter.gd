extends "res://tests/TestCase.gd"
## Block interpreter tests (CONTRACTS §5). The interpreter is pure logic, so these
## run against a tiny text-grid world instead of the mining scene.

const Interp := preload("res://blocks/Interpreter.gd")

const DIRS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]


## Rows of characters: '.' ground, '#' rock, 'o' ore, 'B' base pad. Outside the map is rock.
class GridWorld:
	var rows: Array[String] = []
	var pos := Vector2i.ZERO
	var dir := 1  # index into DIRS; 1 = east
	var charge := 1.0
	var cost := 0.0  # battery used per action
	var ore := 0
	var log: Array[String] = []

	func _init(map: Array[String], start := Vector2i.ZERO, facing := 1) -> void:
		rows = map.duplicate()
		pos = start
		dir = facing

	func tile(p: Vector2i) -> String:
		if p.y < 0 or p.y >= rows.size() or p.x < 0 or p.x >= rows[p.y].length():
			return "#"
		return rows[p.y][p.x]

	func put(p: Vector2i, ch: String) -> void:
		rows[p.y] = rows[p.y].substr(0, p.x) + ch + rows[p.y].substr(p.x + 1)

	func battery() -> float:
		return charge

	func check(cond: String) -> bool:
		match cond:
			"rock_ahead":
				return tile(pos + DIRS[dir]) == "#"
			"ore_here":
				return tile(pos) == "o"
			"battery_low":
				return charge < 0.25
			"at_base":
				return tile(pos) == "B"
		return false

	func act(op: String) -> bool:
		log.append(op)
		charge -= cost
		match op:
			"forward":
				if check("rock_ahead"):
					return false
				pos += DIRS[dir]
			"turn_left":
				dir = (dir + 3) % 4
			"turn_right":
				dir = (dir + 1) % 4
			"drill":
				if tile(pos) == "o":
					ore += 1
					put(pos, ".")
		return true


func _world(map: Array[String], start := Vector2i.ZERO, facing := 1) -> GridWorld:
	return GridWorld.new(map, start, facing)


## Steps until the program stops; returns the number of step() calls that did an action.
func _run(it: Interp, max_steps := 200) -> int:
	var actions := 0
	for i in max_steps:
		if it.state != "running":
			break
		if it.step() != "":
			actions += 1
	return actions


func test_runs_one_action_per_step() -> void:
	var w := _world(["...."])
	var it := Interp.new()
	check_eq(it.state, "idle", "state before load")
	it.load_program([{"op": "forward", "n": 2}, {"op": "turn_right"}, {"op": "drill"}], w)
	check_eq(it.state, "running", "state after load")
	check_eq(it.step(), "forward", "step 1")
	check_eq(w.pos, Vector2i(1, 0), "one tile per step")
	check_eq(it.step(), "forward", "step 2")
	check_eq(it.step(), "turn_right", "step 3")
	check_eq(it.step(), "drill", "step 4")
	check_eq(it.state, "running", "last action is still in progress")
	check_eq(it.step(), "", "step 5 finds the end")
	check_eq(it.state, "done", "state at end")
	check_eq(it.stop_reason, "end", "stop reason")
	check_eq(w.log, ["forward", "forward", "turn_right", "drill"] as Array[String], "log")


func test_empty_program_is_done_after_one_step() -> void:
	var it := Interp.new()
	it.load_program([], _world(["."]))
	check_eq(it.step(), "", "no action")
	check_eq(it.state, "done", "state")


func test_wait_takes_n_steps_without_moving() -> void:
	var w := _world(["..."])
	var it := Interp.new()
	it.load_program([{"op": "wait", "n": 3}, {"op": "forward", "n": 1}], w)
	check_eq(_run(it), 4, "actions")
	check_eq(w.log, ["wait", "wait", "wait", "forward"] as Array[String], "log")
	check_eq(w.pos, Vector2i(1, 0), "pos")


func test_accepts_float_n_after_json_round_trip() -> void:
	var program := [{"op": "repeat", "n": 3, "body": [{"op": "forward", "n": 2}]}]
	var parsed: Array = JSON.parse_string(JSON.stringify(program))
	check(parsed[0]["n"] is float, "JSON turned n into a float")
	var w := _world(["........"])
	var it := Interp.new()
	it.load_program(parsed, w)
	check_eq(_run(it), 6, "actions")
	check_eq(w.pos, Vector2i(6, 0), "pos")
	check_eq(it.state, "done", "state")


func test_else_branch_runs_when_condition_is_false() -> void:
	var program := [{"op": "if", "cond": "rock_ahead",
		"then": [{"op": "turn_left"}], "else": [{"op": "forward", "n": 1}]}]
	var open := _world([".."])
	var it := Interp.new()
	it.load_program(program, open)
	_run(it)
	check_eq(open.log, ["forward"] as Array[String], "open tile takes else")
	var blocked := _world([".#"])
	it.load_program(program, blocked)
	_run(it)
	check_eq(blocked.log, ["turn_left"] as Array[String], "rock takes then")


func test_if_with_empty_else_does_nothing() -> void:
	var w := _world([".."])
	var it := Interp.new()
	it.load_program([{"op": "if", "cond": "rock_ahead", "then": [{"op": "drill"}], "else": []},
		{"op": "forward", "n": 1}], w)
	_run(it)
	check_eq(w.log, ["forward"] as Array[String], "log")


func test_not_inverts_a_condition() -> void:
	var w := _world([".."])
	var it := Interp.new()
	it.load_program([{"op": "if", "cond": "rock_ahead", "not": true,
		"then": [{"op": "forward", "n": 1}], "else": []}], w)
	_run(it)
	check_eq(w.pos, Vector2i(1, 0), "pos")


func test_if_inside_repeat_checks_the_condition_every_pass() -> void:
	# Drive east, drilling only on the ore tiles.
	var w := _world([".o.o."])
	var it := Interp.new()
	it.load_program([{"op": "repeat", "n": 4, "body": [
		{"op": "forward", "n": 1},
		{"op": "if", "cond": "ore_here", "then": [{"op": "drill"}], "else": []},
	]}], w)
	_run(it)
	check_eq(w.ore, 2, "ore")
	check_eq(w.log, ["forward", "drill", "forward", "forward", "drill", "forward"] as Array[String], "log")
	check_eq(it.state, "done", "state")


func test_repeat_inside_if_runs_the_whole_loop() -> void:
	var program := [
		{"op": "if", "cond": "rock_ahead",
			"then": [{"op": "repeat", "n": 2, "body": [{"op": "turn_right"}]}],
			"else": [{"op": "repeat", "n": 3, "body": [{"op": "forward", "n": 1}]}]},
		{"op": "drill"},
	]
	var open := _world(["...."])
	var it := Interp.new()
	it.load_program(program, open)
	_run(it)
	check_eq(open.log, ["forward", "forward", "forward", "drill"] as Array[String], "else loop")
	var blocked := _world([".#"])
	it.load_program(program, blocked)
	_run(it)
	check_eq(blocked.log, ["turn_right", "turn_right", "drill"] as Array[String], "then loop")


func test_repeat_until_stops_when_the_condition_becomes_true() -> void:
	var w := _world(["....#"])
	var it := Interp.new()
	it.load_program([{"op": "repeat_until", "cond": "rock_ahead",
		"body": [{"op": "forward", "n": 1}]}, {"op": "turn_left"}], w)
	_run(it)
	check_eq(w.pos, Vector2i(3, 0), "stopped in front of the rock")
	check_eq(w.log.back(), "turn_left", "continues after the loop")
	check_eq(it.state, "done", "state")


func test_repeat_until_skips_the_body_when_already_true() -> void:
	var w := _world(["B.."])
	var it := Interp.new()
	it.load_program([{"op": "repeat_until", "cond": "at_base",
		"body": [{"op": "forward", "n": 1}]}], w)
	check_eq(_run(it), 0, "actions")
	check_eq(it.state, "done", "state")


func test_crash_on_rock_stops_the_program() -> void:
	var w := _world(["..#."])
	var it := Interp.new()
	it.load_program([{"op": "forward", "n": 3}, {"op": "drill"}], w)
	check_eq(it.step(), "forward", "step 1")
	check_eq(it.step(), "forward", "step 2 hits the rock")
	check_eq(it.state, "crashed", "state")
	check_eq(it.stop_reason, "crash", "stop reason")
	check_eq(w.pos, Vector2i(1, 0), "did not enter the rock")
	check_eq(it.active_path, [0], "the crashed block stays highlighted")
	check_eq(it.step(), "", "no more actions")
	check_eq(w.log.size(), 2, "drill never ran")


func test_empty_battery_stops_the_program() -> void:
	var w := _world(["........"])
	w.cost = 0.4  # empty after three actions
	var it := Interp.new()
	it.load_program([{"op": "forward", "n": 6}], w)
	check_eq(_run(it), 3, "actions")
	check_eq(it.state, "done", "state")
	check_eq(it.stop_reason, "battery", "stop reason")
	check_eq(w.pos, Vector2i(3, 0), "pos")


func test_battery_low_condition_is_usable() -> void:
	var w := _world(["........"])
	w.cost = 0.2
	var it := Interp.new()
	it.load_program([{"op": "repeat_until", "cond": "battery_low",
		"body": [{"op": "forward", "n": 1}]}], w)
	_run(it)
	check_eq(w.pos, Vector2i(4, 0), "stopped when the battery got low")
	check_eq(it.stop_reason, "end", "stopped by the condition, not by an empty battery")


func test_reports_the_path_of_the_active_block() -> void:
	var w := _world(["..", ".#"], Vector2i(0, 1))
	var it := Interp.new()
	it.load_program([{"op": "repeat", "n": 2, "body": [
		{"op": "drill"},
		{"op": "if", "cond": "rock_ahead",
			"then": [{"op": "turn_left"}], "else": [{"op": "wait", "n": 1}]},
	]}, {"op": "drill"}], w)
	check_eq(it.active_path, [], "nothing active before the first step")
	var paths: Array = []
	while it.state == "running":
		if it.step() != "":
			paths.append(it.active_path.duplicate())
	check_eq(paths, [
		[0, "body", 0], [0, "body", 1, "then", 0],  # facing the rock
		[0, "body", 0], [0, "body", 1, "else", 0],  # turned away
		[1],
	], "paths")
	check_eq(it.active_path, [], "nothing active when done")


func test_action_free_loop_waits_instead_of_hanging() -> void:
	var w := _world(["..."])
	w.cost = 0.3
	var it := Interp.new()
	it.load_program([{"op": "repeat_until", "cond": "at_base", "body": []}], w)
	check_eq(it.step(), "wait", "an action-free loop costs a wait step")
	check_eq(it.active_path, [0], "the looping block is highlighted")
	_run(it)
	check_eq(it.stop_reason, "battery", "the battery ends it")


func test_load_program_restarts() -> void:
	var w := _world(["..#"])
	var it := Interp.new()
	it.load_program([{"op": "forward", "n": 5}], w)
	_run(it)
	check_eq(it.state, "crashed", "first program crashed")
	it.load_program([{"op": "turn_left"}], w)
	check_eq(it.state, "running", "running again")
	check_eq(it.active_path, [], "path reset")
	_run(it)
	check_eq(it.state, "done", "second program finished")


## Level 4c in miniature: the rover drives east to the ore at x=5. After two steps a
## rockfall blocks x=3. The blind program crashes; the one that looks ahead drives round.
func _run_4c(program: Array) -> Dictionary:
	var w := _world(["....o.", "......"])
	var it := Interp.new()
	it.load_program(program, w)
	for i in 100:
		if it.state != "running":
			break
		if i == 2:
			w.put(Vector2i(3, 0), "#")
		it.step()
	return {"state": it.state, "ore": w.ore, "pos": w.pos}


func test_4c_blind_program_crashes_into_the_rockfall() -> void:
	var r := _run_4c([{"op": "forward", "n": 4}, {"op": "drill"}])
	check_eq(r["state"], "crashed", "state")
	check_eq(r["ore"], 0, "ore")
	check_eq(r["pos"], Vector2i(2, 0), "stopped in front of the rockfall")


func test_4c_if_rock_ahead_program_survives_the_rockfall() -> void:
	var detour := [
		{"op": "turn_right"}, {"op": "forward", "n": 1}, {"op": "turn_left"},
		{"op": "forward", "n": 2}, {"op": "turn_left"}, {"op": "forward", "n": 1},
		{"op": "turn_right"},
	]
	var r := _run_4c([
		{"op": "repeat_until", "cond": "ore_here", "body": [
			{"op": "if", "cond": "rock_ahead", "then": detour,
				"else": [{"op": "forward", "n": 1}]},
		]},
		{"op": "drill"},
	])
	check_eq(r["state"], "done", "state")
	check_eq(r["ore"], 1, "ore")
	check_eq(r["pos"], Vector2i(4, 0), "pos")


# --- move_to_safe_tile (CB-001 §5.3) ------------------------------------------

## A world where tiles x < 3 are a danger zone until `clear` is set.
class ZoneWorld:
	extends GridWorld
	var zone_until_x := 3
	var clear := false

	func check(cond: String) -> bool:
		if cond == "in_danger_zone":
			return not clear and pos.x < zone_until_x
		return super.check(cond)

	func act(op: String) -> bool:
		if op == "move_to_safe_tile":
			log.append(op)
			pos += Vector2i(1, 0)  # the safe side is east
			return true
		return super.act(op)


func test_move_to_safe_tile_steps_until_out_of_the_zone() -> void:
	var w := ZoneWorld.new(["......"])
	var it := Interp.new()
	it.load_program([{"op": "move_to_safe_tile"}, {"op": "drill"}], w)
	check_eq(_run(it), 4, "three moves, then the drill")
	check_eq(w.log, ["move_to_safe_tile", "move_to_safe_tile", "move_to_safe_tile", "drill"] as Array[String], "log")
	check_eq(it.active_path, [], "done")


func test_move_to_safe_tile_takes_no_time_when_already_safe() -> void:
	var w := ZoneWorld.new(["......"], Vector2i(4, 0))
	var it := Interp.new()
	it.load_program([{"op": "move_to_safe_tile"}, {"op": "drill"}], w)
	check_eq(it.step(), "drill", "straight to the next block")


# --- Deep dig ops and conditions (CONTRACTS §13) --------------------------------

## A world that records what it is asked, for the dig conditions.
class DigStub:
	extends RefCounted
	var log: Array[String] = []
	var depth := 0.0
	var charge := 1.0
	var flags := {}
	var used: Array[String] = []
	var home_in := 3  # return_to_shaft steps until home

	func check(cond: String) -> bool:
		return flags.get(cond, false)

	func act(op: String) -> bool:
		log.append(op)
		if op == "return_to_shaft":
			home_in -= 1
		return true

	func battery() -> float:
		return charge

	func depth_m() -> float:
		return depth

	func at_shaft() -> bool:
		return home_in <= 0

	func use(item: String) -> bool:
		used.append(item)
		return true


func _steps(it: Interp, limit := 50) -> void:
	for i in limit:
		if it.state != "running":
			return
		it.step()


func test_new_dig_actions_run_and_drill_n_repeats() -> void:
	var w := DigStub.new()
	var it := Interp.new()
	it.load_program([{"op": "turn_up"}, {"op": "turn_down"}, {"op": "drill", "n": 2},
		{"op": "extract"}, {"op": "brace"}, {"op": "drill"}], w)
	_steps(it)
	check_eq(w.log, ["turn_up", "turn_down", "drill", "drill", "extract", "brace", "drill"] as Array[String], "log")
	check_eq(it.state, "done", "state")


func test_return_to_shaft_repeats_until_home() -> void:
	var w := DigStub.new()
	var it := Interp.new()
	it.load_program([{"op": "return_to_shaft"}, {"op": "extract"}], w)
	_steps(it)
	check_eq(w.log, ["return_to_shaft", "return_to_shaft", "return_to_shaft", "extract"] as Array[String], "log")
	w = DigStub.new()
	w.home_in = 0
	it.load_program([{"op": "return_to_shaft"}], w)
	check_eq(it.step(), "", "already home: no time")


func test_use_names_the_item() -> void:
	var w := DigStub.new()
	var it := Interp.new()
	it.load_program([{"op": "use", "item": "echo_probe"}], w)
	check_eq(it.step(), "use", "one step")
	check_eq(w.used, ["echo_probe"] as Array[String], "item")
	check(w.log.is_empty(), "use() not act()")


func test_numbered_conditions_and_any_of() -> void:
	var w := DigStub.new()
	var program := [{"op": "if", "cond": {"cond": "depth_gt", "n": 90}, "then": [{"op": "extract"}], "else": [{"op": "brace"}]},
		{"op": "if", "cond": {"cond": "battery_lt", "n": 20}, "then": [{"op": "extract"}], "else": [{"op": "brace"}]},
		{"op": "if", "cond": {"any": ["cargo_full", {"cond": "battery_lt", "n": 20}]},
			"then": [{"op": "extract"}], "else": [{"op": "brace"}]}]
	var parsed: Array = JSON.parse_string(JSON.stringify(program))
	w.depth = 88.0
	w.charge = 0.5
	var it := Interp.new()
	it.load_program(parsed, w)
	_steps(it)
	check_eq(w.log, ["brace", "brace", "brace"] as Array[String], "all false")
	w = DigStub.new()
	w.depth = 96.0
	w.charge = 0.1
	w.flags["cargo_full"] = false
	it.load_program(parsed, w)
	_steps(it)
	check_eq(w.log, ["extract", "extract", "extract"] as Array[String], "deep, low, and any-of true")
	w = DigStub.new()
	w.flags["cargo_full"] = true
	it.load_program([parsed[2]], w)
	_steps(it)
	check_eq(w.log, ["extract"] as Array[String], "any-of: first true")


func test_not_applies_to_a_dig_condition() -> void:
	var w := DigStub.new()
	var it := Interp.new()
	it.load_program([{"op": "if", "cond": "signal_lost", "not": true,
		"then": [{"op": "extract"}], "else": []}], w)
	_steps(it)
	check_eq(w.log, ["extract"] as Array[String], "linked")


## The program from design 10, run on a real DigWorld with its time.
func test_the_design_10_program_mines_and_comes_home() -> void:
	RunState.begin("dig", "ash_ridge", 6)
	var w := DigWorld.new({"width": 12, "height": 18, "shaft_x": 2, "cargo_max": 6,
		"deposits": [{"x": 2, "y": 2, "res": "iron", "n": 3}, {"x": 2, "y": 4, "res": "ice", "n": 3}]})
	w.run_state = RunState
	var program := [
		{"op": "repeat_until", "cond": {"any": ["cargo_full", {"cond": "battery_lt", "n": 20}]}, "body": [
			{"op": "if", "cond": "gas_ahead", "then": [{"op": "turn_down"}], "else": [
				{"op": "if", "cond": "hard_rock_ahead", "then": [{"op": "drill", "n": 2}],
					"else": [{"op": "forward", "n": 1}]}]},
			{"op": "if", "cond": "ore_here", "then": [{"op": "extract"}], "else": []},
		]},
		{"op": "return_to_shaft"},
	]
	var it := Interp.new()
	it.load_program(program, w)
	var t := 0.0
	while it.state == "running" and t < 200.0:
		if not w.busy():
			it.step()
		w.advance(0.1)
		t += 0.1
	check_eq(it.state, "done", "finished")
	check(w.at_shaft(), "home")
	check_eq(w.banked, {"iron": 3, "ice": 3}, "mined both deposits and banked them")
	check(w.battery() > 0.2, "with battery to spare")
	RunState.finish("returned")


func test_endless_blocked_loops_still_end_on_the_battery() -> void:
	var w := DigWorld.new({"width": 4, "height": 6, "shaft_x": 0, "battery": 0.2})
	w.heading = DigWorld.UP
	var it := Interp.new()
	it.load_program([{"op": "repeat_until", "cond": "cargo_full", "body": [{"op": "forward", "n": 1}]}], w)
	var t := 0.0
	while it.state == "running" and t < 600.0:
		if not w.busy():
			it.step()
		w.advance(0.5)
		t += 0.5
	check_eq(it.stop_reason, "battery", "the battery ends it")
	w.advance(0.1)
	check(w.lost and w.lost_reason == "battery", "and the bot is lost, not just stopped")


func test_the_echo_probe_is_used_from_a_block() -> void:
	var w := DigWorld.new({"width": 6, "height": 8, "shaft_x": 2, "consumables": {"echo_probe": 1},
		"echoes": [{"x": 2, "y": 3, "contents": "rare"}]})
	var it := Interp.new()
	it.load_program([{"op": "use", "item": "echo_probe"}, {"op": "use", "item": "echo_probe"}], w)
	it.step()
	var events: Array = w.advance(0.0)
	check(events.any(func(e: Dictionary) -> bool: return e["type"] == "echo" and e["contents"] == "rare"),
		"an echo event with the contents")
	check_eq(w.tile(Vector2i(2, 3))["echo"], "rare", "revealed")
	check_eq(w.consumables.get("echo_probe", 0), 0, "used up")
	it.step()
	check(w.last_blocked, "none left: blocked, not a crash")


func test_layered_dig_ops_and_conditions_reach_the_world_through_act_and_check() -> void:
	var w := LayerStub.new()
	var it := Interp.new()
	it.load_program([{"op": "lift_to", "n": 3},
		{"op": "if", "cond": {"cond": "on_layer", "n": 3}, "then": [{"op": "go_to_shaft"}], "else": []},
		{"op": "if", "cond": {"cond": "on_layer", "n": 2}, "not": true, "then": [{"op": "extract"}], "else": []}], w)
	_steps(it)
	check_eq(w.log, [{"op": "lift_to", "n": 3}, "go_to_shaft", "go_to_shaft", "extract"], "log")
	check_eq(it.state, "done")


## As DigStub, but ops and conditions may be dictionaries.
class LayerStub:
	extends RefCounted
	var log: Array = []
	var home_in := 2

	func check(cond: Variant) -> bool:
		return cond is Dictionary and cond["cond"] == "on_layer" and int(cond["n"]) == 3

	func act(op: Variant) -> bool:
		log.append(op)
		if op is String and op == "go_to_shaft":
			home_in -= 1
		return true

	func battery() -> float:
		return 1.0

	func at_shaft() -> bool:
		return home_in <= 0
