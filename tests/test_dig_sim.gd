extends "res://tests/TestCase.gd"
## What Earth knows about a dig (CB-002 §5): DigWorld.survey(), Interpreter.fork()
## and DigSim, the dry run over known tiles behind Simulate and the preview path.

const DT := 1.0 / 60.0


## 12 x 12, all sandstone (2 s a tile at drill tier 1 would be regolith). Shaft column 2.
func _def(extra := {}) -> Dictionary:
	var d := {
		"width": 12, "height": 12, "shaft_x": 2,
		"strata": [{"kind": "sandstone", "to_m": 96}],
		"cargo_max": 12,
	}
	d.merge(extra, true)
	return d


func _known(survey: Dictionary, x: int, y: int) -> bool:
	return survey["tiles"].has(x + y * int(survey["width"]))


func test_a_level_can_start_with_tunnels_surveys_and_the_bot_down_the_shaft() -> void:
	var w := DigWorld.new(_def({
		"open": [[2, 1], [2, 2], [3, 2]], "start": [3, 2], "heading": "right",
		"surveys": [[9, 9, 1]],
	}))
	check_eq(w.pos, Vector2i(3, 2), "start")
	check_eq(w.heading, DigWorld.RIGHT, "heading")
	check(w.tile(Vector2i(2, 1))["dug"], "open tunnel")
	check(w.tile(Vector2i(9, 9))["mapped"], "surveyed")
	check(w.tile(Vector2i(10, 9))["mapped"], "survey radius")
	check(not w.tile(Vector2i(11, 9))["mapped"], "beyond the survey")


func test_the_survey_holds_mapped_tiles_only_and_hides_echo_contents() -> void:
	var w := DigWorld.new(_def({
		"deposits": [{"x": 9, "y": 9, "res": "lumenite", "n": 3}],
		"echoes": [{"x": 3, "y": 0, "contents": "rare"}, {"x": 9, "y": 8, "contents": "gas"}],
	}))
	var s := w.survey()
	check(_known(s, 3, 0), "beside the shaft is mapped")
	check(not _known(s, 9, 9), "a far deposit is not in the survey")
	check_eq(s["tiles"][3]["contents"], "", "an unprobed echo keeps its contents")
	check_eq(s["tiles"][3]["echo"], "unknown", "but the echo itself shows")
	check_eq(s["echoes"].size(), 2, "every dense echo shows, mapped or not")
	check_eq(s["echoes"][1]["echo"], "unknown", "unmapped echo contents unknown")
	check(s["tiles"].values().all(func(t: Dictionary) -> bool: return t["contents"] == ""), "no tile contents")
	check(not str(s["echoes"]).contains("rare") and not str(s["echoes"]).contains("gas"), "no echo contents")


func test_a_survey_is_a_copy() -> void:
	var w := DigWorld.new(_def())
	var s := w.survey()
	w.act("forward")
	for i in 600:
		w.advance(DT)
	check_eq(s["pos"], Vector2i(2, 0), "the old picture does not move")
	check(not s["tiles"][2 + 12]["dug"], "nor do its tiles")


func test_a_forked_interpreter_carries_on_without_touching_the_original() -> void:
	var w := DigWorld.new(_def())
	var interp := Interpreter.new()
	interp.load_program([{"op": "forward", "n": 2}, {"op": "turn_right"}, {"op": "forward"}], w)
	check_eq(interp.step(), "forward", "first of two")
	var other := DigWorld.new(_def())
	var copy := interp.fork(other)
	var ops: Array[String] = []
	while copy.state == "running":
		var op := copy.step()
		if op != "":
			ops.append(op)
	check_eq(ops, ["forward", "turn_right", "forward"] as Array[String], "the rest of the program")
	check_eq(interp.state, "running", "original still running")
	check_eq(interp.step(), "forward", "original's second forward is still to come")


func test_a_fork_keeps_loop_counts_to_itself() -> void:
	var w := DigWorld.new(_def())
	var interp := Interpreter.new()
	interp.load_program([{"op": "repeat", "n": 3, "body": [{"op": "turn_right"}]}], w)
	interp.step()
	var copy := interp.fork(DigWorld.new(_def()))
	while copy.state == "running":
		copy.step()
	var left := 0
	while interp.state == "running":
		if interp.step() != "":
			left += 1
	check_eq(left, 2, "the original still has two passes")


func test_the_dry_run_follows_the_program_over_mapped_tiles() -> void:
	var w := DigWorld.new(_def({"surveys": [[2, 2, 3]]}))
	var sim := DigSim.from_survey(w.survey())
	var r := sim.run_program([{"op": "forward", "n": 2}, {"op": "turn_right"}, {"op": "forward"}])
	check_eq(r["end"], "end", "ran to the end")
	check_eq(r["path"].map(func(p: Dictionary) -> Vector2i: return p["pos"]),
		[Vector2i(2, 0), Vector2i(2, 1), Vector2i(2, 2), Vector2i(3, 2)], "path")
	check_near(r["seconds"], 3.0 * Tuning.DIG_TIME_S["sandstone"], 0.05, "dig times")
	check_eq(w.pos, Vector2i(2, 0), "the real bot stays put")


func test_the_dry_run_stops_where_the_map_ends() -> void:
	var w := DigWorld.new(_def())
	w.ping(2)
	var sim := DigSim.from_survey(w.survey())
	var r := sim.run_program([{"op": "forward", "n": 9}])
	check_eq(r["end"], "unmapped", "stopped at the dark")
	check_eq(r["path"][-1]["pos"], Vector2i(2, 2), "on the last known tile")


func test_the_dry_run_cannot_tell_what_is_in_the_dark() -> void:
	# Two worlds that differ only where nothing is mapped must look the same.
	var results: Array = []
	for hidden: Dictionary in [{}, {"gas": [[2, 4]], "deposits": [{"x": 2, "y": 5, "res": "rare", "n": 3}]}]:
		var w := DigWorld.new(_def(hidden))
		w.ping(2)
		var r := DigSim.from_survey(w.survey()).run_program([{"op": "repeat", "n": 8, "body": [
			{"op": "if", "cond": "gas_ahead", "then": [{"op": "turn_right"}], "else": [{"op": "forward"}]},
			{"op": "if", "cond": "ore_here", "then": [{"op": "extract"}], "else": []},
		]}])
		results.append([r["end"], r["path"], r["cargo"]])
		check(not w.tile(Vector2i(2, 4))["mapped"], "the real map is unchanged")
	check_eq(results[0], results[1], "identical dry runs")
	check_eq(results[0][0], "unmapped", "and both stop at the dark")


func test_an_echo_probe_in_the_dry_run_reveals_nothing() -> void:
	var w := DigWorld.new(_def({"echoes": [{"x": 2, "y": 3, "contents": "rare"}],
		"consumables": {"echo_probe": 1}}))
	var sim := DigSim.from_survey(w.survey())
	var r := sim.run_program([{"op": "use", "item": "echo_probe"}, {"op": "turn_right"}])
	check_eq(r["end"], "end", "the program carries on")
	check_eq(sim.tile(Vector2i(2, 3))["contents"], "", "nothing learned")
	check_eq(w.consumables["echo_probe"], 1, "the real probe is not spent")


func test_the_dry_run_continues_the_action_in_progress() -> void:
	var w := DigWorld.new(_def({"surveys": [[2, 2, 3]]}))
	var interp := Interpreter.new()
	interp.load_program([{"op": "forward", "n": 2}], w)
	interp.step()
	w.advance(1.0)
	var survey := w.survey()
	var r := DigSim.from_survey(survey).run(interp.fork(w))
	check_near(r["seconds"], 2.0 * Tuning.DIG_TIME_S["sandstone"] - 1.0, 0.05, "the rest of the first dig, then one")
	check_eq(r["path"][-1]["pos"], Vector2i(2, 2), "end of the path")
	check_eq(DigSim.pos_at(r["path"], 0.5), Vector2i(2, 0), "estimate: still digging")
	check_eq(DigSim.pos_at(r["path"], Tuning.DIG_TIME_S["sandstone"]), Vector2i(2, 1), "estimate: one down")
	check_eq(DigSim.pos_at(r["path"], 99.0), Vector2i(2, 2), "estimate: no further than the program")
