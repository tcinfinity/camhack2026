extends "res://tests/TestCase.gd"
## The command markers are flat arrows on the road, with no upright bar.


func test_no_marker_kind_stands_up_off_the_road() -> void:
	var markers := RunMarkers.new()
	var tilted := 2.5 * sin(Tuning.RUN_MARKER_TILT)   # the tilted chevrons themselves
	for type: String in ["speed_up", "slow_down", "lane_left", "lane_right", "jump", "use_powerup"]:
		var box: AABB = markers._mesh_for(type).get_aabb()
		check(box.end.y <= tilted + 0.01, "%s: rises %.2f m" % [type, box.end.y])
	markers.free()
