class_name UpgradeIcon
extends Control
## Line icons for the loadout's chassis, modules, weapons and consumables, by
## their data id, drawn in code like ResourceIcon. On a 24 x 24 grid each stroke
## is [x, y, x, y, ...] (a polyline), [cx, cy, r] (a circle) or
## [cx, cy, r, from_deg, to_deg] (an arc).

const SHAPES := {
	# chassis: side views, each heavier or taller than the last
	"scrap_bot": [[5, 14, 19, 14, 19, 10, 13, 10, 11, 12, 5, 11, 5, 14], [8, 18, 2.5], [17, 18, 2.5], [9, 11, 7, 5]],
	"prospector": [[3, 14, 21, 14, 21, 10, 3, 10, 3, 14], [6, 18, 2.5], [12, 18, 2.5], [18, 18, 2.5], [8, 10, 8, 5],
			[6, 5, 11, 5]],
	"hauler": [[2, 14, 22, 14, 22, 6, 9, 6, 9, 9, 2, 9, 2, 14], [6, 18, 2.8], [12, 18, 2.8], [18, 18, 2.8],
			[13, 6, 13, 14], [17, 6, 17, 14]],
	"pathfinder": [[4, 15, 20, 15, 18, 11, 6, 11, 4, 15], [6, 19, 2.2], [12, 19, 2.2], [18, 19, 2.2], [12, 11, 12, 3],
			[9, 3, 15, 3], [15, 7, 4, 300, 420]],
	# modules
	"shield": [[12, 2, 20, 5, 20, 12, 12, 22, 4, 12, 4, 5, 12, 2], [8, 11, 11, 14, 16, 8]],
	"cargo_bay": [[3, 8, 21, 8, 21, 21, 3, 21, 3, 8], [3, 8, 7, 3, 17, 3, 21, 8], [3, 8, 21, 21], [21, 8, 3, 21]],
	"battery": [[4, 6, 20, 6, 20, 21, 4, 21, 4, 6], [8, 6, 8, 3, 16, 3, 16, 6], [13, 9, 9, 14, 15, 13, 11, 18]],
	"sensors": [[12, 22, 12, 10], [12, 8, 2], [12, 8, 5.5, 140, 220], [12, 8, 5.5, -40, 40], [12, 8, 9.5, 145, 215],
			[12, 8, 9.5, -35, 35], [8, 22, 16, 22]],
	"camera_mk2": [[2, 7, 7, 7, 9, 4, 15, 4, 17, 7, 22, 7, 22, 20, 2, 20, 2, 7], [12, 13, 4.5], [12, 13, 1.5]],
	"recall_booster": [[5, 12, 12, 5, 19, 12], [5, 18, 12, 11, 19, 18], [4, 22, 20, 22]],
	# weapons
	"rover_cannon": [[2, 18, 22, 18], [7, 18, 5, 180, 360], [10, 14, 21, 7], [19, 5, 23, 9]],
	"auto_turret": [[5, 21, 19, 21, 17, 17, 7, 17, 5, 21], [12, 13, 4], [15, 11, 22, 8], [15, 14, 22, 11],
			[9, 8, 6, 220, 320]],
	"tachyon_lance": [[3, 21, 18, 6], [14, 3, 21, 3, 21, 10], [5, 15, 9, 19], [8, 12, 12, 16], [11, 9, 15, 13]],
	# consumables
	"echo_probe": [[9, 22, 9, 9, 12, 4, 15, 9, 15, 22], [9, 18, 6, 22], [15, 18, 18, 22], [12, 12, 1.5]],
	"deep_sonar": [[12, 5, 2], [12, 5, 6, 25, 155], [12, 5, 11, 30, 150], [12, 5, 16, 50, 130]],
	"brace_kit": [[4, 3, 4, 21], [20, 3, 20, 21], [4, 4, 20, 12, 4, 20], [20, 4, 4, 12, 20, 20]],
	"cooling_pack": [[12, 2, 12, 22], [3, 7, 21, 17], [21, 7, 3, 17], [9, 3, 12, 6, 15, 3], [9, 21, 12, 18, 15, 21]],
	"signal_buoy": [[9, 22, 15, 22, 14, 13, 10, 13, 9, 22], [12, 13, 12, 8], [12, 6, 2], [12, 6, 5, 200, 340],
			[12, 6, 8.5, 210, 330]],
}
const GRID := 24.0
const WIDTH := 1.8

var id := ""
var color := HudStyle.TEXT: set = _set_color


static func make(upgrade: String, size: int) -> UpgradeIcon:
	var icon := UpgradeIcon.new()
	icon.id = upgrade
	icon.custom_minimum_size = Vector2(size, size)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon


func _set_color(v: Color) -> void:
	color = v
	queue_redraw()


func _draw() -> void:
	var k := size.x / GRID
	for stroke: Array in SHAPES.get(id, []):
		match stroke.size():
			3:
				draw_arc(Vector2(stroke[0], stroke[1]) * k, stroke[2] * k, 0.0, TAU, 24, color, WIDTH, true)
			5:
				draw_arc(Vector2(stroke[0], stroke[1]) * k, stroke[2] * k, deg_to_rad(stroke[3]),
						deg_to_rad(stroke[4]), 16, color, WIDTH, true)
			_:
				var points := PackedVector2Array()
				for i in range(0, stroke.size(), 2):
					points.append(Vector2(stroke[i], stroke[i + 1]) * k)
				draw_polyline(points, color, WIDTH, true)
