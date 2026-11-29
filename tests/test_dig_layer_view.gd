extends "res://tests/TestCase.gd"
## The top-down dig view (CB-005 §4, §7): it is given only what sonar has mapped.

const DigSite := preload("res://missions/dig/DigSite.gd")
const DigLayerView := preload("res://missions/dig/DigLayerView.gd")


func _dig() -> DigState:
	var d := DigState.new(DigSite.level("deep_canyon"))
	d.sonar.ping(d.rover_cell, 2)
	return d


func test_a_survey_carries_mapped_tiles_only_and_does_not_change_with_the_dig() -> void:
	var d := _dig()
	var s := d.survey()
	check_eq(s["layer"], 1)
	check_eq(s["size"], Vector2i(20, 14))
	check_eq(s["shaft"], Vector2i(6, 6))
	check_eq(s["rover"], Vector2i(6, 6))
	check(s["tiles"].has(Vector2i(7, 6)))
	check(not s["tiles"].has(Vector2i(13, 9)), "the seam is still in the dark")
	var count: int = s["tiles"].size()
	check_eq(count, d.mapped(1).get_true_bit_count())
	check_eq((s["fog"] as Image).get_pixel(13, 9).r8, 0)
	d.sonar.ping(d.rover_cell, 8)
	check_eq(s["tiles"].size(), count, "Earth's copy is as it was sent")


func test_the_preview_path_stops_where_the_map_does() -> void:
	var view := DigLayerView.new()
	view.show_survey(_dig().survey())
	view.set_path([Vector2i(6, 6), Vector2i(7, 6), Vector2i(8, 6), Vector2i(9, 6), Vector2i(10, 6), Vector2i(8, 6)])
	check_eq(view.path, [Vector2i(6, 6), Vector2i(7, 6), Vector2i(8, 6)] as Array[Vector2i])
	view.free()


func test_the_map_sits_clear_of_the_side_columns_at_the_design_size() -> void:
	var view := DigLayerView.new()
	view.set_anchors_preset(Control.PRESET_TOP_LEFT)  # so the size can be set
	view.size = Vector2(1600, 900)
	view.show_survey(_dig().survey())
	var map := view.map_rect()
	check_eq(map.size, Vector2(800, 560))
	check(map.position.x > 280.0 and map.end.x < 1196.0, str(map))
	check(map.position.y > 120.0 and map.end.y < 750.0, str(map))
	check_eq(view.cell_center(Vector2i.ZERO), map.position + Vector2(20, 20))
	view.free()
