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


# --- Live hazards (CB-001 §5.3) ----------------------------------------------

func _tiles(cells: Array) -> Array:
	var out: Array = []
	for c: Array in cells:
		out.append(Vector2i(c[0], c[1]))
	return out


func _area(centre: Vector2i) -> Array:
	var out: Array = []
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			out.append(centre + Vector2i(dx, dy))
	return out


## A 12x12 open map with the base at (0, 0) and the rover moved to `at`.
func _open_world(at: Vector2i) -> MiningWorld:
	var w := World.new(_level("B"))
	w.pos = at
	return w


func test_lava_blocks_like_rock_and_hurts() -> void:
	var w := _open_world(Vector2i(2, 2))
	w.set_tile(Vector2i(3, 2), World.LAVA)
	check(w.check("rock_ahead"), "lava ahead counts as blocked")
	check(not w.act("forward"), "driving into lava crashes")
	check_eq(w.pos, Vector2i(2, 2), "did not move")
	check_eq(w.hull, Tuning.HULL_MAX - 1, "hull")


func test_quake_drops_rocks_but_not_on_the_rover_and_stuns_it() -> void:
	var w := _open_world(Vector2i(5, 5))
	var changes := w.strike({"type": "quake", "tiles": _area(Vector2i(5, 5)),
		"rocks": _tiles([[4, 4], [6, 6], [5, 5]])})
	check_eq(w.tile(Vector2i(4, 4)), World.ROCK, "rock")
	check_eq(w.tile(Vector2i(6, 6)), World.ROCK, "rock")
	check(w.tile(Vector2i(5, 5)) != World.ROCK, "never on the rover")
	check_eq(changes.size(), 2, "two tiles changed")
	check_eq(w.stunned, Tuning.MINING_QUAKE_STUN_STEPS, "rover in the area is stunned")
	check_eq(w.hull, Tuning.HULL_MAX, "a quake does not damage")


func test_quake_without_listed_rocks_picks_some_and_spares_base_and_rover() -> void:
	var w := _open_world(Vector2i(1, 1))
	var area := _area(Vector2i(1, 1))  # includes the base at (0, 0)
	var changes := w.strike({"type": "quake", "tiles": area, "id": 3})
	check(changes.size() >= 2, "some rocks appear")
	check_eq(w.tile(Vector2i(0, 0)), World.BASE, "base spared")
	check(w.tile(Vector2i(1, 1)) != World.ROCK, "rover spared")


func test_quake_outside_the_area_does_not_stun() -> void:
	var w := _open_world(Vector2i(9, 9))
	w.strike({"type": "quake", "tiles": _area(Vector2i(3, 3)), "rocks": _tiles([[3, 3]])})
	check_eq(w.stunned, 0, "not stunned")


func test_debris_destroys_tiles_and_damages_a_rover_on_them() -> void:
	var w := World.new(_level("B.o.."))
	w.pos = Vector2i(3, 0)
	w.strike({"type": "debris", "tiles": _tiles([[2, 0], [3, 0]])})
	check_eq(w.tile(Vector2i(2, 0)), World.ROCK, "the deposit is now rubble")
	check(w.tile(Vector2i(3, 0)) != World.ROCK, "no rubble under the rover")
	check_eq(w.hull, Tuning.HULL_MAX - 1, "hit")


func test_eruption_turns_tiles_to_lava_except_the_base() -> void:
	var w := _open_world(Vector2i(1, 0))
	w.strike({"type": "eruption", "tiles": _tiles([[0, 0], [1, 0], [2, 0]])})
	check_eq(w.tile(Vector2i(0, 0)), World.BASE, "base spared")
	check_eq(w.tile(Vector2i(1, 0)), World.LAVA, "lava under the rover")
	check_eq(w.tile(Vector2i(2, 0)), World.LAVA, "lava")
	check_eq(w.hull, Tuning.HULL_MAX - 1, "the rover on a lava tile is hurt")


func test_eruption_leaves_existing_rock_alone() -> void:
	var w := World.new(_level("B.#.."))
	w.pos = Vector2i(4, 4)
	var changes := w.strike({"type": "eruption", "tiles": _tiles([[1, 0], [2, 0]])})
	check_eq(w.tile(Vector2i(2, 0)), World.ROCK, "rock stays rock")
	check_eq(changes.size(), 1, "only the open tile changed")


# --- Retreat routing ----------------------------------------------------------

## Follows route_step to `target`; returns the steps taken, or -1 if it gave up.
func _follow(w: MiningWorld, target: Vector2i, limit := 60) -> int:
	for i in limit:
		var op := w.route_step(target)
		if op == "":
			return i if w.pos == target else -1
		w.act(op)
	return -1


func test_route_step_drives_straight_home() -> void:
	var w := World.new(_level("B...."))
	w.pos = Vector2i(4, 0)
	w.dir = World.WEST
	check_eq(w.route_step(Vector2i(0, 0)), "forward", "home is straight ahead")
	check_eq(_follow(w, Vector2i(0, 0)), 4, "four steps")


func test_route_step_turns_round_and_goes_around_rock_and_lava() -> void:
	var w := World.new(_level("B.#.."))
	w.set_tile(Vector2i(2, 1), World.LAVA)
	w.pos = Vector2i(4, 0)
	w.dir = World.EAST  # facing away from home
	var steps := _follow(w, Vector2i(0, 0))
	check(steps > 0, "got home")
	check_eq(w.pos, Vector2i(0, 0), "at the base")
	check_eq(w.hull, Tuning.HULL_MAX, "never drove into rock or lava")


func test_route_step_is_empty_at_home_or_when_cut_off() -> void:
	var w := World.new(_level("B#"))
	check_eq(w.route_step(Vector2i(0, 0)), "", "already home")
	w.set_tile(Vector2i(0, 1), World.ROCK)
	w.pos = Vector2i(5, 5)
	check_eq(w.route_step(Vector2i(0, 0)), "", "the base is walled in")


# --- Hazard sensors (CB-001 §5.3) ---------------------------------------------

func test_sensors_read_the_warned_hazards() -> void:
	var w := _open_world(Vector2i(5, 5))
	check(not w.check("in_danger_zone") and not w.check("quake_warning"), "quiet")
	w.warnings = [{"type": "quake", "tiles": _area(Vector2i(5, 5))},
		{"type": "debris", "tiles": [Vector2i(9, 9)]}]
	check(w.check("quake_warning"), "quake warning")
	check(not w.check("eruption_warning"), "no eruption warning")
	check(w.check("in_danger_zone"), "in the quake area")
	check(not w.check("debris_overhead"), "debris is aimed elsewhere")
	w.pos = Vector2i(9, 9)
	check(w.check("debris_overhead"), "debris overhead")


func test_move_to_safe_tile_leaves_the_area_by_the_shortest_open_way() -> void:
	var w := _open_world(Vector2i(5, 5))
	w.dir = World.EAST
	w.warnings = [{"type": "quake", "tiles": _area(Vector2i(5, 5))}]
	w.set_tile(Vector2i(7, 5), World.ROCK)  # the way east is blocked one tile out
	var steps := 0
	while w.check("in_danger_zone") and steps < 20:
		w.act("move_to_safe_tile")
		steps += 1
	check(not w.check("in_danger_zone"), "safe")
	check_eq(w.hull, Tuning.HULL_MAX, "no crash on the way")
	check(steps <= 4, "a short way out (%d steps)" % steps)


func test_move_to_safe_tile_waits_when_there_is_no_way_out() -> void:
	var w := _open_world(Vector2i(5, 5))
	for p: Vector2i in [Vector2i(4, 5), Vector2i(6, 5), Vector2i(5, 4), Vector2i(5, 6)]:
		w.set_tile(p, World.ROCK)
	w.warnings = [{"type": "quake", "tiles": [Vector2i(5, 5)]}]
	check(w.act("move_to_safe_tile"), "not a crash")
	check_eq(w.pos, Vector2i(5, 5), "stays put")


func test_move_to_safe_tile_hands_the_rover_back_facing_the_same_way() -> void:
	var w := _open_world(Vector2i(5, 5))
	w.dir = World.EAST
	w.warnings = [{"type": "quake", "tiles": [Vector2i(5, 5), Vector2i(6, 5), Vector2i(7, 5),
		Vector2i(5, 4), Vector2i(5, 6)]}]  # the only short way out is west
	var steps := 0
	while not w.safe_move_done() and steps < 20:
		w.act("move_to_safe_tile")
		steps += 1
	check(not w.check("in_danger_zone"), "safe")
	check_eq(w.dir, World.EAST, "facing east again, ready to carry on")


# --- Deposit art (PR #74 finding 11) --------------------------------------------

func _materials(node: Node) -> Array:
	var out: Array = []
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var m: Variant = mi.material_override if mi.material_override != null else mi.mesh.surface_get_material(0)
		if m is StandardMaterial3D:
			out.append(m)
	return out


func test_ice_reads_as_frosted_blue_ice_not_as_glowing_ore() -> void:
	var view: Node3D = preload("res://missions/mining/MiningView.gd").new()
	var ice: Node3D = view._make_deposit(true, 0)
	var ore: Node3D = view._make_deposit(false, 0)
	var slab := false
	for mi: MeshInstance3D in ice.find_children("*", "MeshInstance3D", true, false):
		var box := mi.mesh as BoxMesh
		if box != null and box.size.x >= 0.8 and box.size.z >= 0.8 and box.size.y <= 0.08:
			slab = true
	check(slab, "ice has a frosted slab over most of the tile")
	for m: StandardMaterial3D in _materials(ice):
		check(m.albedo_color.b > m.albedo_color.r, "ice is blue, not white (%s)" % m.albedo_color)
		check(not m.emission_enabled or m.emission_energy_multiplier <= 0.3, "ice barely glows")
	for m: StandardMaterial3D in _materials(ore):
		check(m.emission_energy_multiplier <= 0.8, "ore glow low enough to stay cyan at Mk II-IV")
	ice.free()
	ore.free()
	view.free()
