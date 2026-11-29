extends "res://tests/TestCase.gd"
## The drawn lava tells the truth about the rules: its front has covered the
## footprint for exactly the window in which it can hurt.

const DT := 1.0 / 60.0

var level: RunLevel


func before() -> void:
	Link.auto_step = false
	Link.reset(1.5)
	level = RunLevel.endless("lava_look")
	level.is_endless = false
	level.append_chunk({"slope": 0.0, "length": 600.0})


func after() -> void:
	HUD.clear()
	Link.reset(0.0)
	Link.auto_step = true


func test_the_front_arrives_as_the_rules_start_and_never_retreats() -> void:
	var strike := 10.0
	var last := 0.0
	for i in 900:
		var now := 6.0 + i * 0.01
		var front := LavaSheet.front_at(now, 6.0, strike)
		check(front >= last, "advances at %.2f" % now)
		check(front < 1.0 if now < strike - 0.05 else true, "not there early, %.2f" % now)
		check(front == 1.0 if now >= strike else true, "covers the lanes at %.2f" % now)
		last = front
	check(LavaSheet.front_at(strike - Tuning.LAVA_ADVANCE_S, 6.0, strike) <= LavaSheet.WELL + 0.001,
		"only welling at its source before it sets off")


func test_it_stays_molten_for_the_window_then_cools_to_black() -> void:
	var end := 14.0
	check_eq(LavaSheet.heat_at(10.0, end), 1.0, "molten at the strike")
	check_eq(LavaSheet.heat_at(end, end), 1.0, "molten to the end")
	check(LavaSheet.heat_at(end + 0.5, end) < 1.0, "then cooling")
	check_eq(LavaSheet.heat_at(end + Tuning.LAVA_COOL_S, end), 0.0, "black")


func test_a_hazard_view_keeps_the_rules_times_and_lies_cold_until_pruned() -> void:
	var lava := LavaHazards.new()
	tree.root.add_child(lava)
	lava.level = level
	var rover := RunRover.new()
	rover.level = level
	var item := lava.call_in({"type": "lava_flow", "side": "right", "reach": 2, "at": 100.0})
	var sheet: LavaSheet = item["view"].get_meta("flow")
	check_eq([sheet.warned_at, sheet.strike_at, sheet.end_at],
		[item["warned_at"], item["strike_at"], item["end_at"]], "one clock")
	while Link.now < item["end_at"] + Tuning.LAVA_COOL_S:
		Link.advance(DT)
		lava.tick(rover)
	sheet.show_at(Link.now)
	check_eq(item["state"], LavaHazards.DONE, "spent")
	check(is_instance_valid(sheet) and sheet.visible, "it does not slide away")
	check_eq(sheet.heat(), 0.0, "cold")
	lava.prune(200.0)
	check_eq(lava.items.size(), 0, "pruned")
	lava.free()


func test_the_sheet_covers_the_lanes_the_rules_close() -> void:
	var views := LavaViews.new()
	tree.root.add_child(views)
	var half_road := Tuning.RUN_LANE_WIDTH * Tuning.RUN_LANES * 0.5
	for side: String in ["left", "right"]:
		var lanes := LavaRules.lanes({"type": "lava_flow", "side": side, "reach": 2})
		var item := LavaViews.spec("lava_flow", lanes, 50.0, 3.0, side)
		item["view"] = views.make(item, level)
		var box: AABB = item["view"].get_meta("flow").get_aabb()
		var sign_ := 1.0 if side == "right" else -1.0
		var far := sign_ * (half_road - Tuning.RUN_LANE_WIDTH * lanes.size())
		var reached := box.position.x if side == "right" else box.end.x
		check(absf(reached - far) <= 0.3, "%s stops at the open lane: %.2f" % [side, reached])
		check(box.position.z <= -50.0 - LavaRules.FLOW_HALF_M
			and box.end.z >= -50.0 + LavaRules.FLOW_HALF_M, side + " is as long as the rules")
	views.free()
