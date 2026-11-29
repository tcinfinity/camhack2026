extends "res://tests/TestCase.gd"
## DigDryRun (what Simulate and the preview path know) and DigPilot (the scripted
## player of --autoplay), CB-005.
## Named to run after the dig mission tests: naming Interpreter before Dig.tscn has
## loaded once leaks at exit (Godot 4.7), which fails tools/check.sh.

const DigPilot := preload("res://missions/dig/DigPilot.gd")
const DigSite := preload("res://missions/dig/DigSite.gd")

## 9 x 5, shaft at (1, 2): gas straight ahead of the lane, lumenite beyond it.
const ROWS := [
	"rrrrrrrrr",
	"rrrrrrrrr",
	"rO..Grrrr",
	"rrrrrrrrr",
	"rrrrrrrrr",
]


func _site() -> Dictionary:
	return {"id": "test", "shaft": [1, 2], "layers": [
		{"id": 1, "depth_m": [0, 18], "rock": "regolith", "rows": ROWS,
			"ore": [{"at": [6, 2], "res": "lumenite", "units": 3}]},
		{"id": 2, "depth_m": [18, 40], "rock": "sandstone", "rows": ROWS,
			"ore": [{"at": [1, 0], "res": "iron", "units": 2}]},
	]}


func _dig(opts := {}) -> DigState:
	var d := DigState.new(_site(), opts)
	d.sonar.ping(d.rover_cell, 2)
	return d


## Runs the pilot's ops on the real thing, to the end.
func _drive(d: DigState, ops: Array) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	for op: Variant in ops:
		d.act(op)
		check(not d.last_blocked, "blocked: %s at %s" % [op, d.rover_cell])
		events.append_array(d.advance(0.0))
		while d.busy():
			events.append_array(d.advance(60.0))
	return events


func test_a_dry_run_follows_the_program_over_known_ground_only() -> void:
	var d := _dig()
	var sim := DigDryRun.from_survey(d.survey())
	var r := sim.run_program([{"op": "forward", "n": 2}])
	check_eq(r["path"], [Vector2i(1, 2), Vector2i(2, 2), Vector2i(3, 2)] as Array[Vector2i])
	check_eq(r["end"], "end")
	check_near(r["seconds"], Tuning.DIG_MOVE_S * 2.0, 0.01)
	check_eq(d.rover_cell, Vector2i(1, 2), "nothing really moved")
	check_eq(d.mapped(1).get_true_bit_count(), sim.mapped(1).get_true_bit_count(), "nothing revealed")


func test_a_dry_run_stops_at_the_dark() -> void:
	var r := DigDryRun.from_survey(_dig().survey()).run_program([{"op": "forward", "n": 9}])
	check_eq(r["end"], "unmapped")
	check_eq(r["path"][-1], Vector2i(3, 2), "the last tile sonar has")


func test_a_dry_run_warns_of_a_hazard_it_knows() -> void:
	var d := _dig()
	d.sonar.ping(d.rover_cell, 3)
	var r := DigDryRun.from_survey(d.survey()).run_program([{"op": "forward", "n": 3}])
	check_eq(r["end"], "hazard")


func test_queued_manual_commands_preview_the_same_way() -> void:
	var r := DigDryRun.from_survey(_dig().survey()).run_ops(["north", "east"])
	check_eq(r["path"], [Vector2i(1, 2), Vector2i(1, 1), Vector2i(2, 1)] as Array[Vector2i])


func test_the_pilot_goes_round_the_gas_and_brings_the_ore_up() -> void:
	var d := _dig()
	var events := _drive(d, DigPilot.plan(d))
	check(not events.any(func(e: Dictionary) -> bool: return e["type"] in ["explosion", "cave_in"]))
	check_eq(d.banked.get("lumenite", 0), 3)
	check_eq(d.layer, 0, "ends at the surface")


func test_the_pilot_takes_a_deeper_layer_when_this_one_is_bare() -> void:
	var d := _dig({"cargo_max": 3})
	_drive(d, DigPilot.plan(d))
	check_eq(d.banked, {"lumenite": 3}, "one load")
	var again := _dig()
	again.from_save(d.to_save())
	_drive(again, DigPilot.plan(again))
	check_eq(again.banked, {"iron": 2}, "from L2")
	var locked := _dig({"can_enter": func(n: int) -> Dictionary: return {"ok": n < 2, "reason": ""}})
	locked.from_save(d.to_save())
	check_eq(DigPilot.plan(locked), [{"op": "lift", "to": 0}], "nothing it can reach: straight up")


func test_the_pilot_brings_ore_home_from_every_site() -> void:
	for site: String in GameState.sites:
		var d := DigState.new(DigSite.level(site), {"cargo_max": 8, "hull": 2,
			"can_enter": func(n: int) -> Dictionary: return {"ok": n <= 3, "reason": ""}, "drill_tier": 2})
		_drive(d, DigPilot.plan(d))
		check(not d.lost, "%s: %s" % [site, d.lost_reason])
		check(not d.banked.is_empty(), "%s: empty-handed" % site)
		check_eq(d.layer, 0, site)
