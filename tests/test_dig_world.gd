extends "res://tests/TestCase.gd"
## DigWorld (CB-002 §5, CONTRACTS §13): the deep dig's Mars side, pure logic.

const DT := 1.0 / 60.0


func before() -> void:
	RunState.begin("dig", "ash_ridge", 12)


func after() -> void:
	if RunState.active:
		RunState.finish("returned")


## 10 x 18 tiles: regolith to 16 m, sandstone to 48 m, basalt to 96 m, crust to 120 m,
## magma below. The shaft is column 2.
func _def(extra := {}) -> Dictionary:
	var d := {
		"width": 10, "height": 18, "shaft_x": 2,
		"strata": [
			{"kind": "regolith", "to_m": 16}, {"kind": "sandstone", "to_m": 48},
			{"kind": "basalt", "to_m": 96}, {"kind": "crust", "to_m": 120}, {"kind": "magma", "to_m": 144},
		],
		"deposits": [], "cargo_max": 12, "drill_tier": 1,
	}
	d.merge(extra, true)
	return d


func _world(extra := {}) -> DigWorld:
	var w := DigWorld.new(_def(extra))
	w.run_state = RunState
	return w


## Runs the world until its current action is done (or a time limit).
func _finish(w: DigWorld, limit := 30.0) -> float:
	var t := 0.0
	while w.busy() and t < limit:
		w.advance(DT)
		t += DT
	return t


func test_strata_bands_by_depth_with_magma_at_the_bottom() -> void:
	var w := _world()
	check_eq(w.tile(Vector2i(5, 0))["kind"], "regolith", "0 m")
	check_eq(w.tile(Vector2i(5, 1))["kind"], "regolith", "8 m")
	check_eq(w.tile(Vector2i(5, 2))["kind"], "sandstone", "16 m")
	check_eq(w.tile(Vector2i(5, 6))["kind"], "basalt", "48 m")
	check_eq(w.tile(Vector2i(5, 12))["kind"], "crust", "96 m")
	check_eq(w.tile(Vector2i(5, 15))["kind"], "magma", "120 m")
	check_eq(w.tile(Vector2i(-1, 3))["kind"], "bedrock", "outside the grid")


func test_the_bot_starts_at_the_shaft_heading_down() -> void:
	var w := _world()
	check_eq(w.pos, Vector2i(2, 0), "at the shaft")
	check_eq(w.heading, DigWorld.DOWN, "heading down")
	check(w.tile(w.pos)["dug"], "the shaft tile is open")
	check(w.at_shaft(), "at the shaft")


func test_digging_takes_the_hardness_time_then_the_bot_moves_in() -> void:
	var w := _world()
	check(w.act("forward"), "starts digging")
	check(w.busy(), "busy")
	w.advance(Tuning.DIG_TIME_S["regolith"] * 0.5)
	check_near(w.progress(), 0.5, 0.02, "half dug")
	check_eq(w.pos, Vector2i(2, 0), "not moved yet")
	var t := _finish(w)
	check_eq(w.pos, Vector2i(2, 1), "moved into the dug tile")
	check_near(Tuning.DIG_TIME_S["regolith"] * 0.5 + t, Tuning.DIG_TIME_S["regolith"], 0.05, "2 s in regolith")
	check(w.tile(Vector2i(2, 1))["dug"], "tunnel")


func test_harder_rock_takes_longer_and_a_better_drill_is_faster() -> void:
	var slow := _world()
	slow.pos = Vector2i(5, 7)  # basalt below
	slow.act("drill")  # forward cannot dig hard rock
	var t_basalt := _finish(slow)
	check_near(t_basalt, Tuning.DIG_TIME_S["basalt"], 0.05, "basalt")
	var fast := _world({"drill_tier": 2})
	fast.pos = Vector2i(5, 7)
	fast.act("drill")
	check(_finish(fast) < t_basalt - 1.0, "tier 2 drill is faster")


func test_driving_through_an_open_tunnel_is_quick() -> void:
	var w := _world()
	w.act("forward")
	_finish(w)
	w.act("turn_up")
	w.act("turn_up")  # down -> horizontal -> up
	check_eq(w.heading, DigWorld.UP, "facing up")
	w.act("forward")
	check_near(_finish(w), Tuning.DIG_MOVE_S, 0.05, "move, no dig")
	check_eq(w.pos, Vector2i(2, 0), "back at the shaft")


func test_turns_go_between_horizontal_and_vertical() -> void:
	var w := _world()
	w.act("turn_up")
	check_eq(w.heading, DigWorld.RIGHT, "down -> turn up -> horizontal (right by default)")
	w.act("turn_down")
	check_eq(w.heading, DigWorld.DOWN, "horizontal -> turn down -> down")
	w.horizontal = DigWorld.LEFT
	w.act("turn_up")
	check_eq(w.heading, DigWorld.LEFT, "back to the remembered horizontal")
	w.act("turn_up")
	check_eq(w.heading, DigWorld.UP, "horizontal -> turn up -> up")
	w.act("turn_up")
	check_eq(w.heading, DigWorld.UP, "already up")


func test_the_grid_edge_and_the_surface_cannot_be_dug() -> void:
	var w := _world()
	w.act("turn_up")
	w.act("turn_up")  # up, from the surface row
	check(w.act("forward"), "not a crash")
	check(w.last_blocked, "blocked: cannot dig into the sky")
	check(not w.busy(), "nothing to wait for")
	check_eq(w.pos, Vector2i(2, 0), "did not move")


func test_sonar_maps_a_disc_around_the_bot_and_the_tunnel_edges() -> void:
	var w := _world()
	w.pos = Vector2i(5, 6)
	w.dig_open(Vector2i(5, 6))
	check(w.tile(Vector2i(5, 7))["mapped"], "a tunnel's neighbours are mapped")
	check(not w.tile(Vector2i(5, 9))["mapped"], "not yet")
	var n := w.ping()
	check(n > 0, "a ping maps new tiles")
	var r := Tuning.DIG_SONAR_RADIUS
	check(w.tile(Vector2i(5, 6 + r))["mapped"], "edge of the disc")
	check(not w.tile(Vector2i(5, 6 + r + 1))["mapped"], "never beyond the radius")
	check_eq(w.ping(), 0, "nothing new the second time")


func test_pings_come_by_themselves_every_period() -> void:
	var w := _world()
	w.pos = Vector2i(6, 8)
	var pings := 0
	for i in roundi((Tuning.DIG_SONAR_PERIOD_S * 2.0 + 0.1) / DT):
		for e: Dictionary in w.advance(DT):
			if e["type"] == "ping":
				pings += 1
	check_eq(pings, 2, "two pings in two periods")


func test_radio_shadow_starts_at_80_m() -> void:
	var w := _world()
	w.pos = Vector2i(5, 9)
	check_near(w.depth_m(), 72.0, 0.01, "row 9 is 72 m")
	check(not w.in_shadow(), "72 m: linked")
	w.pos = Vector2i(5, 10)
	check(w.in_shadow(), "80 m: blind")
	w.shadow_m = 96.0  # cable relay or signal buoy
	check(not w.in_shadow(), "a deeper shadow")


func test_extracting_fills_the_cargo_and_counts_as_unbanked() -> void:
	var w := _world({"deposits": [{"x": 2, "y": 1, "res": "iron", "n": 3}]})
	w.act("forward")
	_finish(w)
	check(w.check("ore_here"), "on the iron")
	w.act("extract")
	check_near(_finish(w), Tuning.DIG_EXTRACT_S, 0.05, "extract time")
	check_eq(w.cargo, {"iron": 3}, "cargo by resource")
	check_eq(RunState.unbanked, 3, "unbanked in RunState")
	check(not w.check("ore_here"), "the tile is spent")


func test_cargo_is_capped() -> void:
	var w := _world({"deposits": [{"x": 2, "y": 1, "res": "lumenite", "n": 20}], "cargo_max": 12})
	w.act("forward")
	_finish(w)
	w.act("extract")
	_finish(w)
	check_eq(w.cargo_total(), 12, "full")
	check(w.check("cargo_full"), "cargo_full")
	check_eq(w.tile(Vector2i(2, 1))["n"], 8, "the rest stays in the rock")


func test_ore_is_banked_when_the_bot_is_back_at_the_shaft() -> void:
	var w := _world({"deposits": [{"x": 2, "y": 1, "res": "ice", "n": 2}]})
	w.act("forward")
	_finish(w)
	w.act("extract")
	_finish(w)
	check_eq(RunState.banked, 0, "not banked down there")
	w.act("turn_up")
	w.act("turn_up")
	w.act("forward")
	var events := []
	while w.busy():
		events.append_array(w.advance(DT))
	check(events.any(func(e: Dictionary) -> bool: return e["type"] == "banked"), "a banked event")
	check_eq(RunState.banked, 2, "banked")
	check_eq(RunState.unbanked, 0, "nothing at risk")
	check_eq(w.banked, {"ice": 2}, "banked by resource")
	check(w.cargo.is_empty(), "the bot's hold is empty")


func test_digging_into_magma_loses_the_bot_and_its_cargo() -> void:
	var w := _world({"deposits": [{"x": 2, "y": 1, "res": "rare", "n": 1}]})
	w.act("forward")
	_finish(w)
	w.act("extract")
	_finish(w)
	w.pos = Vector2i(2, 14)  # crust; magma below
	check(not w.act("forward"), "into the magma")
	check(w.lost, "lost")
	check_eq(w.lost_reason, "magma", "why")
	var result := RunState.finish("destroyed")
	check_eq(result["lost"], 1, "its unbanked cargo is lost")


func test_digging_drains_the_battery_and_an_empty_battery_loses_the_bot() -> void:
	var w := _world()
	w.act("forward")
	_finish(w)
	check(w.battery() < 1.0, "digging costs battery")
	w.charge = 0.0005
	w.act("forward")
	_finish(w)
	check(w.lost, "lost when the battery runs out")
	check_eq(w.lost_reason, "battery", "why")


func test_heat_rises_with_depth() -> void:
	var w := _world()
	w.pos = Vector2i(5, 3)
	var shallow := w.heat()
	w.pos = Vector2i(5, 14)
	check(w.heat() > shallow, "hotter deeper")
	check(w.heat() <= 1.0 and shallow >= 0.0, "0..1")


func test_forward_stops_at_hard_rock_but_drill_digs_through() -> void:
	var w := _world()
	w.pos = Vector2i(5, 5)  # sandstone, basalt below
	check(w.check("hard_rock_ahead"), "basalt ahead")
	w.act("forward")
	check(w.last_blocked and not w.busy(), "forward cannot dig basalt")
	check(w.act("drill"), "drill can")
	_finish(w)
	check_eq(w.pos, Vector2i(5, 6), "dug through")


func test_turn_left_and_right_pick_the_horizontal_direction() -> void:
	var w := _world()
	w.act("turn_left")
	check_eq(w.heading, DigWorld.LEFT, "face left")
	w.act("turn_down")
	w.act("turn_up")
	check_eq(w.heading, DigWorld.LEFT, "remembers left after looking down")


func test_return_to_shaft_follows_the_tunnel_home() -> void:
	var w := _world()
	for op: String in ["forward", "forward", "turn_right", "forward", "forward"]:
		w.act(op)
		_finish(w)
	check_eq(w.pos, Vector2i(4, 2), "out along the tunnel")
	var steps := 0
	while not w.at_shaft() and steps < 20:
		w.act("return_to_shaft")
		_finish(w)
		steps += 1
	check_eq(steps, 4, "the way it came: two left, two up")
	check(w.at_shaft(), "home")


func test_drilling_gas_explodes_and_gas_ahead_senses_it() -> void:
	var w := _world({"gas": [[2, 1]], "hull": 2})
	check(w.check("gas_ahead"), "sensed")
	w.act("drill")
	_finish(w)
	check_eq(w.hull, 1, "the pocket exploded")
	check(not w.lost, "survived once")


func test_a_dense_echo_hides_its_contents_until_probed_or_dug() -> void:
	var w := _world({"echoes": [{"x": 2, "y": 3, "contents": "gas"}, {"x": 5, "y": 3, "contents": "rare"}]})
	check_eq(w.tile(Vector2i(2, 3))["echo"], "unknown", "a dense echo, contents unknown")
	w.pos = Vector2i(2, 2)
	check(not w.check("gas_ahead"), "sensors cannot see into a dense echo")
	var found := w.probe_echo()
	check_eq(found, "gas", "the probe tells")
	check_eq(w.tile(Vector2i(2, 3))["echo"], "gas", "now known")
	check(w.check("gas_ahead"), "and sensed")
	w.pos = Vector2i(5, 2)
	w.act("drill")
	_finish(w)
	check_eq(w.tile(Vector2i(5, 3))["echo"], "rare", "digging in reveals it")
	check(w.check("ore_here"), "rare ore inside")
