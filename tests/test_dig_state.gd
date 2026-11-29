extends "res://tests/TestCase.gd"
## DigState and Sonar (CB-005, CONTRACTS §15): the layered dig's model, pure logic.

const DT := 1.0 / 60.0

## 7 x 5, shaft at (1, 1).
const L1 := [
	"rrrrrrr",
	"rO...rr",
	"r.rBGUr",
	"rrr#rrr",
	"rrrrrrr",
]


func before() -> void:
	RunState.begin("dig", "ash_ridge", 12)


func after() -> void:
	if RunState.active:
		RunState.finish("returned")


func _site(extra := {}) -> Dictionary:
	var d := {"id": "test", "shaft": [1, 1], "layers": [
		{"id": 1, "depth_m": [0, 18], "rock": "regolith", "rows": L1,
			"ore": [{"at": [2, 2], "res": "lumenite", "units": 3}]},
		{"id": 2, "depth_m": [18, 40], "rock": "sandstone", "rows": ["sssss", "sOsss", "sssss"]},
	]}
	d.merge(extra, true)
	return d


func _dig(opts := {}) -> DigState:
	var d := DigState.new(_site(), opts)
	d.run_state = RunState
	return d


## Runs the state until its current action is done; returns the events.
func _finish(d: DigState, limit := 30.0) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var t := 0.0
	events.append_array(d.advance(0.0))
	while d.busy() and t < limit:
		events.append_array(d.advance(DT))
		t += DT
	return events


func _do(d: DigState, op: Variant) -> Array[Dictionary]:
	d.act(op)
	return _finish(d)


func _types(events: Array[Dictionary]) -> Array:
	return events.map(func(e: Dictionary) -> String: return e["type"])


func test_a_dig_starts_at_the_shaft_on_layer_one() -> void:
	var d := _dig()
	check_eq(d.layer, 1)
	check_eq(d.rover_cell, Vector2i(1, 1))
	check(d.at_shaft())
	check_eq(d.tile(1, Vector2i(1, 1))["kind"], "shaft")
	check_eq(d.depth_m(), 0.0)


func test_only_mapped_tiles_are_ever_revealed() -> void:
	var d := _dig()
	check_eq(d.tile(1, Vector2i(2, 1))["kind"], "open", "beside the shaft")
	check_eq(d.tile(1, Vector2i(6, 4)), {}, "far corner")
	check_eq(d.tile(2, Vector2i(1, 1)), {}, "a layer not visited")
	check_eq(d.tile(1, Vector2i(-1, 0)), {}, "off the grid")
	check_eq(d.tile(9, Vector2i.ZERO), {}, "no such layer")
	check(d.mapped(1).get_bit(2, 1))
	check(not d.mapped(1).get_bit(6, 4))


func test_driving_through_a_cave_is_quick_and_rock_takes_its_drill_time() -> void:
	var d := _dig()
	d.act("east")
	check_near(d.advance(Tuning.DIG_MOVE_S).size(), 1, 0.0, "one event")
	check_eq(d.rover_cell, Vector2i(2, 1), "moved")
	d.act("north")
	d.advance(Tuning.DIG_TIME_S["regolith"] * 0.5)
	check_near(d.progress(), 0.5, 0.02)
	check_eq(d.rover_cell, Vector2i(2, 1), "still drilling")
	_finish(d)
	check_eq(d.rover_cell, Vector2i(2, 0))
	check_eq(d.heading, DigState.NORTH)
	check_eq(d.tile(1, Vector2i(2, 0))["kind"], "open")
	check(d.tile(1, Vector2i(2, 0))["dug"], "a tunnel, not a cave")
	check(d.drill_wear > 0.0)
	check(d.battery < 1.0)


func test_hard_rock_needs_the_second_drill_and_bedrock_never_yields() -> void:
	var d := _dig()
	d.rover_cell = Vector2i(3, 1)  # basalt to the south
	d.heading = DigState.SOUTH
	check(d.check("hard_rock_ahead"))
	d.act("drill")
	check(d.last_blocked, "Mk I cannot cut basalt")
	check(not d.busy())
	var mk2 := _dig({"drill_tier": 2})
	mk2.rover_cell = Vector2i(3, 1)
	_do(mk2, "south")
	check_eq(mk2.rover_cell, Vector2i(3, 2))
	_do(mk2, "south")  # bedrock
	check(mk2.last_blocked)
	check_eq(mk2.rover_cell, Vector2i(3, 2))


func test_the_layer_edge_blocks() -> void:
	var d := _dig()
	d.rover_cell = Vector2i(0, 0)
	d.act("west")
	check(d.last_blocked)
	check_eq(d.rover_cell, Vector2i(0, 0))


func test_turns_are_relative_and_forward_follows_the_heading() -> void:
	var d := _dig()
	d.heading = DigState.EAST
	d.act("turn_left")
	check_eq(d.heading, DigState.NORTH)
	d.act("turn_right")
	d.act("turn_right")
	check_eq(d.heading, DigState.SOUTH)
	_do(d, "forward")
	check_eq(d.rover_cell, Vector2i(1, 2))


func test_drilling_gas_explodes() -> void:
	var d := _dig({"hull": 2})
	d.rover_cell = Vector2i(4, 1)
	d.heading = DigState.SOUTH
	check(d.check("gas_ahead"))
	var events := _do(d, "south")
	check(_types(events).has("explosion"))
	check_eq(d.hull, 1)
	check(not d.lost)
	check(not d.check("gas_ahead"), "spent")


func test_unstable_rock_caves_in_unless_braced() -> void:
	var d := _dig({"hull": 3})
	d.rover_cell = Vector2i(5, 1)
	var events := _do(d, "south")
	check(_types(events).has("cave_in"))
	check_eq(d.hull, 2)
	check_eq(d.rover_cell, Vector2i(5, 1), "thrown back")
	check_eq(d.tile(1, Vector2i(5, 2))["kind"], "regolith", "rubble")
	var safe := _dig({"hull": 3})
	safe.rover_cell = Vector2i(5, 1)
	safe.heading = DigState.SOUTH
	_do(safe, "brace")
	_do(safe, "south")
	check_eq(safe.rover_cell, Vector2i(5, 2))
	check_eq(safe.hull, 3)


func test_losing_the_last_hull_loses_the_rover_and_its_cargo() -> void:
	var d := _dig({"hull": 1})
	d.rover_cell = Vector2i(4, 1)
	var events := _do(d, "south")
	check(d.lost)
	check_eq(d.lost_reason, "gas")
	check(_types(events).has("lost"))
	check(not d.act("north"), "nothing more happens")


func test_ore_is_drilled_to_then_extracted_and_banked_at_the_shaft() -> void:
	var d := _dig()
	_do(d, "south")  # (1, 2), a cave
	_do(d, "east")   # the lumenite seam
	check(d.check("ore_here"))
	check_eq(d.tile(1, Vector2i(2, 2))["ore"], {"res": "lumenite", "units": 3})
	var events := _do(d, "extract")
	check(_types(events).has("extracted"))
	check_eq(d.cargo, {"lumenite": 3})
	check_eq(d.cargo_total(), 3)
	check(not d.check("ore_here"), "taken")
	_do(d, "go_to_shaft")
	_do(d, "go_to_shaft")
	check(d.at_shaft())
	check_eq(d.cargo, {})
	check_eq(d.banked, {"lumenite": 3})


func test_an_empty_battery_loses_the_rover() -> void:
	var d := _dig()
	d.battery = 0.001
	_do(d, "east")
	check(d.lost)
	check_eq(d.lost_reason, "battery")


func test_the_shaft_is_the_only_way_between_layers() -> void:
	var d := _dig()
	_do(d, "east")
	d.act({"op": "lift", "to": 2})
	check(d.last_blocked, "away from the shaft")
	_do(d, "west")
	var events := _do(d, {"op": "lift_to", "n": 2})
	check(_types(events).has("lift"))
	check_eq(d.layer, 2)
	check_eq(d.rover_cell, Vector2i(1, 1))
	check_eq(d.depth_m(), 18.0)
	check_eq(d.tile(2, Vector2i(1, 1))["kind"], "shaft")
	_do(d, {"op": "lift", "to": 0})
	check_eq(d.layer, 0, "at the surface")
	d.act("east")
	check(d.last_blocked, "no driving off the pad")
	d.act({"op": "lift", "to": 9})
	check(d.last_blocked, "no such layer")


func test_a_locked_layer_is_refused_by_the_gate() -> void:
	var d := _dig({"can_enter": func(n: int) -> Dictionary: return {"ok": n < 2, "reason": "no"}})
	d.act({"op": "lift", "to": 2})
	check(d.last_blocked)
	check_eq(d.layer, 1)


func test_conditions_read_the_rover() -> void:
	var d := _dig()
	check(d.check("at_base"))
	check(not d.check("signal_lost"))
	check(d.check({"cond": "on_layer", "n": 1}))
	check(not d.check({"cond": "on_layer", "n": 2}))
	d.battery = Tuning.MINING_BATTERY_LOW - 0.01
	check(d.check("battery_low"))


func test_only_ground_sonar_has_not_seen_is_unmapped_ahead() -> void:
	var d := _dig()
	d.heading = DigState.WEST
	check(not d.check("wall_unmapped_ahead"), "a mapped rock wall is not unmapped")
	d.rover_cell = Vector2i(4, 3)
	d.heading = DigState.EAST
	check(d.check("wall_unmapped_ahead"), "not pinged yet")
	d.sonar.ping(d.rover_cell, 1)
	check(not d.check("wall_unmapped_ahead"), "pinged")
	d.rover_cell = Vector2i(0, 1)
	d.heading = DigState.WEST
	check(not d.check("wall_unmapped_ahead"), "the layer's edge is no tile at all")


func test_a_program_goes_down_the_shaft_and_comes_home() -> void:
	var d := _dig()
	var interp := Interpreter.new()
	interp.load_program([
		{"op": "lift_to", "n": 2},
		{"op": "if", "cond": {"cond": "on_layer", "n": 2}, "then": [{"op": "forward", "n": 2}], "else": []},
		{"op": "go_to_shaft"},
		{"op": "lift_to", "n": 0},
	], d)
	var deepest := 0
	var furthest := 0
	for i in 40:
		if not d.busy():
			interp.step()
		_finish(d)
		deepest = maxi(deepest, d.layer)
		furthest = maxi(furthest, d.rover_cell.x)
	check_eq(interp.state, "done")
	check_eq([deepest, furthest], [2, 3], "two tiles east on L2")
	check_eq(d.layer, 0, "and up to the surface")
	check(d.at_shaft())


func test_below_the_radio_shadow_the_signal_is_lost() -> void:
	var d := _dig({"shadow_m": 18.0})
	_do(d, {"op": "lift", "to": 2})
	check(d.check("signal_lost"))


func test_a_block_program_drives_the_state() -> void:
	var d := _dig()
	var interp := Interpreter.new()
	interp.load_program([{"op": "forward", "n": 2}, {"op": "turn_right"}], d)
	for i in 6:
		if not d.busy():
			interp.step()
		_finish(d)
	check_eq(interp.state, "done")
	check_eq(d.rover_cell, Vector2i(3, 1))
	check_eq(d.heading, DigState.SOUTH)


func test_sonar_pings_around_the_rover_on_a_timer_and_says_what_is_new() -> void:
	var d := _dig()
	var seen: Array = []
	d.sonar.cells_mapped.connect(func(layer: int, cells: Array[Vector2i]) -> void: seen.append([layer, cells.size()]))
	var events := d.advance(Tuning.SONAR_PING_INTERVAL)
	check_eq(_types(events), ["ping"])
	check(events[0]["new"] > 0)
	check_eq(seen, [[1, events[0]["new"]]])
	check(d.mapped(1).get_bit(4, 1), "within the radius")
	check(not d.mapped(1).get_bit(6, 4), "beyond it")
	check_eq(d.sonar.ping(d.rover_cell, Tuning.DIG_SONAR_RADIUS).size(), 0, "nothing new twice")


func test_the_fog_image_counts_steps_to_unmapped_ground() -> void:
	var d := _dig()
	d.sonar.ping(Vector2i(0, 0), 3)
	var img: Image = d.sonar.distance_to_unmapped(1)
	check_eq(img.get_format(), Image.FORMAT_R8)
	check_eq(img.get_size(), Vector2i(7, 5))
	check_eq(img.get_pixel(6, 4).r8, 0, "unmapped")
	check_eq(img.get_pixel(3, 0).r8, 1, "next to unmapped")
	check_eq(img.get_pixel(0, 0).r8, 3, "capped")


func test_consumables_map_further_and_brace() -> void:
	var d := _dig({"consumables": {"deep_sonar": 1, "brace_kit": 1}})
	check(d.use("deep_sonar"))
	check(d.mapped(1).get_bit(6, 1))
	check(not d.use("deep_sonar"), "used up")
	d.rover_cell = Vector2i(5, 1)
	d.heading = DigState.SOUTH
	check(d.use("brace_kit"))
	check(d.tile(1, Vector2i(5, 2))["braced"])


func test_what_was_mapped_dug_and_taken_survives_a_save() -> void:
	var d := _dig()
	_do(d, "south")
	_do(d, "east")
	_do(d, "extract")
	_do(d, "north")
	var before := _snapshot(d)
	var json: String = JSON.stringify(d.to_save())
	var again := _dig()
	again.from_save(JSON.parse_string(json))
	check_eq(_snapshot(again), before)
	check_eq(again.rover_cell, Vector2i(1, 1), "the rover starts again at the shaft")
	check_eq(again.cargo, {})
	check_eq(again.battery, 1.0)
	again.from_save({})
	check_eq(_snapshot(again), before, "an empty save changes nothing")


func _snapshot(d: DigState) -> Array:
	var out: Array = []
	for y in 5:
		for x in 7:
			out.append(d.tile(1, Vector2i(x, y)))
	return out
