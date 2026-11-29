extends "res://tests/TestCase.gd"
## The Silence's lava flood is drawn on the strike's own clock: down the whole
## lane by `t`, molten until `until`, then cold where it froze.


func test_the_flood_channel_spans_the_lane_ahead_and_past_the_rover() -> void:
	var sheet := LavaSheet.channel(Tuning.RUN_LANE_WIDTH * 0.5 - LavaSheet.MARGIN_M, 52.0, 60.0, "hell")
	var box := sheet.get_aabb()
	check(box.position.z <= -52.0 and box.end.z >= 8.0, "from its source back past the rover")
	check(box.size.x <= Tuning.RUN_LANE_WIDTH + 0.01, "never past its lane: %.2f" % box.size.x)
	sheet.pose(30.0, 0.5)
	check_eq(sheet.heat(), 0.5, "posed by hand")
	sheet.free()


func test_a_landing_puddle_needs_no_road() -> void:
	var puddle := LavaSheet.puddle(null, 0.0, 0.0, 1.3, 1.4, "hell")
	puddle.run(1.0, 1.0, 1.2)
	puddle.show_at(1.2 + Tuning.LAVA_COOL_S)
	check_eq(puddle.heat(), 0.0, "cold")
	puddle.free()
