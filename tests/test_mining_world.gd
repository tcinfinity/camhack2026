extends "res://tests/TestCase.gd"
## Mining grid rules (missions/mining/MiningWorld.gd) and the level files.

const World := preload("res://missions/mining/MiningWorld.gd")
const Interp := preload("res://blocks/Interpreter.gd")

const LEVELS: Array[String] = ["4a", "4b", "4c"]


## A 12x12 level whose row 0 is `top`; the rest is open ground. The base 'B' is the start.
func _level(top: String, facing := "E", goal := 1) -> Dictionary:
	var rows: Array = [top.rpad(World.SIZE, ".")]
	for i in World.SIZE - 1:
		rows.append(".".repeat(World.SIZE))
	return {"rows": rows, "facing": facing, "goal": goal, "battery": 1.0}


func test_starts_on_the_base_pad_facing_the_level_direction() -> void:
	var w := World.new(_level("..B."))
	check_eq(w.pos, Vector2i(2, 0), "pos")
	check_eq(w.dir, World.EAST, "dir")
	check(w.check("at_base"), "at base")
	check_eq(w.hull, Tuning.HULL_MAX, "hull")
	check_near(w.battery(), 1.0, 0.001, "battery")


func test_forward_moves_one_tile() -> void:
	var w := World.new(_level("B..."))
	check(w.act("forward"), "forward ok")
	check_eq(w.pos, Vector2i(1, 0), "pos")
	check(not w.check("at_base"), "left the base")


func test_turns_change_the_heading() -> void:
	var w := World.new(_level("B..."))
	w.act("turn_right")
	check_eq(w.dir, World.SOUTH, "right of east is south")
	w.act("forward")
	check_eq(w.pos, Vector2i(0, 1), "south is +y")
	w.act("turn_left")
	w.act("turn_left")
	check_eq(w.dir, World.NORTH, "two lefts from south... is north")


func test_driving_into_rock_crashes_and_costs_hull() -> void:
	var w := World.new(_level("B#.."))
	check(w.check("rock_ahead"), "rock ahead")
	check(not w.act("forward"), "forward fails")
	check_eq(w.pos, Vector2i(0, 0), "did not move")
	check_eq(w.hull, Tuning.HULL_MAX - 1, "hull")


func test_the_map_edge_counts_as_rock() -> void:
	var w := World.new(_level("B...", "N"))
	check(w.check("rock_ahead"), "edge ahead")
	check(not w.act("forward"), "forward fails")
	check_eq(w.hull, Tuning.HULL_MAX - 1, "hull")


func test_drill_collects_ore_and_ice_once() -> void:
	var w := World.new(_level("Boi.", "E", 2))
	check(not w.check("ore_here"), "no ore on the base")
	w.act("drill")
	check_eq(w.ore, 0, "drilling bare ground gives nothing")
	w.act("forward")
	check(w.check("ore_here"), "ore here")
	w.act("drill")
	check_eq(w.ore, 1, "ore collected")
	check(not w.check("ore_here"), "the deposit is gone")
	w.act("drill")
	check_eq(w.ore, 1, "not collected twice")
	w.act("forward")
	check(w.check("ore_here"), "ice counts as ore_here")
	w.act("drill")
	check_eq(w.ore, 2, "ice collected")
	check_eq(w.drilled, [1, 2], "drilled cells, as x + y * SIZE")


func test_actions_drain_the_battery() -> void:
	var w := World.new(_level("B..."))
	w.act("forward")
	check_near(w.battery(), 1.0 - Tuning.MINING_COST_MOVE, 0.0001, "after a move")
	w.act("turn_left")
	w.act("drill")
	w.act("wait")
	var want := 1.0 - Tuning.MINING_COST_MOVE - Tuning.MINING_COST_TURN \
		- Tuning.MINING_COST_DRILL - Tuning.MINING_COST_WAIT
	check_near(w.battery(), want, 0.0001, "after all four")


func test_battery_low_and_never_negative() -> void:
	var w := World.new(_level("B..."))
	check(not w.check("battery_low"), "full battery is not low")
	w.charge = Tuning.MINING_BATTERY_LOW - 0.01
	check(w.check("battery_low"), "low")
	w.charge = 0.001
	w.act("drill")
	check_near(w.battery(), 0.0, 0.0001, "clamped at zero")


func test_won_needs_the_goal_and_the_base() -> void:
	var w := World.new(_level("Bo.."))
	check(not w.is_won(), "nothing collected yet")
	w.act("forward")
	w.act("drill")
	check(not w.is_won(), "ore collected but away from base")
	w.act("turn_left")
	w.act("turn_left")
	w.act("forward")
	check(w.is_won(), "back at base with the goal met")


func test_set_rock_blocks_a_tile() -> void:
	var w := World.new(_level("B..."))
	w.set_rock(Vector2i(1, 0))
	check(w.check("rock_ahead"), "rock ahead after the rockfall")
	check_eq(w.tile(Vector2i(1, 0)), World.ROCK, "tile")


func test_level_files_are_well_formed() -> void:
	for id in LEVELS:
		var level := World.load_level(id)
		check(not level.is_empty(), "%s loads" % id)
		var rows: Array = level.get("rows", [])
		check_eq(rows.size(), World.SIZE, "%s row count" % id)
		var bases := 0
		var deposits := 0
		for row: String in rows:
			check_eq(row.length(), World.SIZE, "%s row length" % id)
			bases += row.count("B")
			deposits += row.count("o") + row.count("i")
		check_eq(bases, 1, "%s has one base pad" % id)
		check(int(level["goal"]) >= 1 and int(level["goal"]) <= deposits, "%s goal is reachable" % id)
		check(level.get("solution", []).size() > 0, "%s has a solution program" % id)


func test_level_solutions_win() -> void:
	for id in LEVELS:
		var level := World.load_level(id)
		var w := World.new(level)
		var it := Interp.new()
		it.load_program(level["solution"], w)
		for i in 400:
			if it.state != "running":
				break
			it.step()
		check_eq(it.state, "done", "%s solution finishes" % id)
		check(w.is_won(), "%s solution wins" % id)
		check(w.battery() > 0.3, "%s solution leaves battery to spare" % id)
