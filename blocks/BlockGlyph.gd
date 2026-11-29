class_name BlockGlyph
extends Control
## Thin-line icon for a block. Actions reuse HudIcon's shapes (so they match the uplink
## chips); wait and the control blocks are drawn here.

const WIDTH := 1.6

var op := ""
var color := HudStyle.TEXT


static func make(block_op: String, px := 16.0) -> Control:
	if block_op in ["forward", "turn_left", "turn_right", "drill"]:
		var icon := HudIcon.new(block_op, BlockRow.accent_color(block_op), px)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		return icon
	var g := BlockGlyph.new()
	g.op = block_op
	g.color = BlockRow.accent_color(block_op)
	g.custom_minimum_size = Vector2(px, px)
	g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return g


func _draw() -> void:
	var s := size.x
	var c := size * 0.5
	match op:
		"wait":
			draw_arc(c, s * 0.42, 0.0, TAU, 20, color, WIDTH, true)
			draw_polyline(PackedVector2Array([c + Vector2(0, -s * 0.26), c, c + Vector2(s * 0.2, 0)]),
				color, WIDTH, true)
		"repeat", "repeat_until":
			# A loop: three-quarter circle with an arrowhead at its end.
			var r := s * 0.36
			draw_arc(c, r, -PI * 0.35, PI * 1.35, 18, color, WIDTH, true)
			var tip := c + Vector2(cos(-PI * 0.35), sin(-PI * 0.35)) * r
			draw_polyline(PackedVector2Array([tip + Vector2(-s * 0.26, -s * 0.02), tip,
				tip + Vector2(-s * 0.04, s * 0.24)]), color, WIDTH, true)
			if op == "repeat_until":
				draw_line(c + Vector2(-s * 0.12, 0), c + Vector2(s * 0.12, 0), color, WIDTH, true)
		"move_to_safe_tile":
			# A shield outline with an arrow leaving it to the right.
			var shield := PackedVector2Array([Vector2(s * 0.1, s * 0.15), Vector2(s * 0.5, s * 0.15),
				Vector2(s * 0.5, s * 0.55), Vector2(s * 0.3, s * 0.85), Vector2(s * 0.1, s * 0.55),
				Vector2(s * 0.1, s * 0.15)])
			draw_polyline(shield, color, WIDTH, true)
			draw_line(Vector2(s * 0.45, s * 0.5), Vector2(s * 0.95, s * 0.5), color, WIDTH, true)
			draw_polyline(PackedVector2Array([Vector2(s * 0.75, s * 0.32), Vector2(s * 0.95, s * 0.5),
				Vector2(s * 0.75, s * 0.68)]), color, WIDTH, true)
		"turn_up", "turn_down":
			var tip := Vector2(c.x, s * (0.12 if op == "turn_up" else 0.88))
			var back := -1.0 if op == "turn_down" else 1.0
			draw_line(Vector2(c.x, s - tip.y), tip, color, WIDTH, true)
			draw_polyline(PackedVector2Array([tip + Vector2(-s * 0.22, s * 0.22 * back), tip,
				tip + Vector2(s * 0.22, s * 0.22 * back)]), color, WIDTH, true)
		"extract":
			draw_polyline(PackedVector2Array([Vector2(s * 0.14, s * 0.6), Vector2(s * 0.14, s * 0.9),
				Vector2(s * 0.86, s * 0.9), Vector2(s * 0.86, s * 0.6)]), color, WIDTH, true)
			draw_line(Vector2(c.x, s * 0.66), Vector2(c.x, s * 0.1), color, WIDTH, true)
			draw_polyline(PackedVector2Array([Vector2(s * 0.3, s * 0.3), Vector2(c.x, s * 0.1),
				Vector2(s * 0.7, s * 0.3)]), color, WIDTH, true)
		"brace":
			for x: float in [0.18, 0.82]:
				draw_line(Vector2(s * x, s * 0.1), Vector2(s * x, s * 0.9), color, WIDTH, true)
			draw_line(Vector2(s * 0.18, s * 0.25), Vector2(s * 0.82, s * 0.75), color, WIDTH, true)
		"lift_to":
			# The lift: a shaft with an arrowhead at each end.
			for end: float in [0.08, 0.92]:
				var back := 0.22 if end < 0.5 else -0.22
				draw_polyline(PackedVector2Array([Vector2(s * 0.28, s * (end + back)), Vector2(c.x, s * end),
					Vector2(s * 0.72, s * (end + back))]), color, WIDTH, true)
			draw_line(Vector2(c.x, s * 0.08), Vector2(c.x, s * 0.92), color, WIDTH, true)
		"return_to_shaft", "go_to_shaft":
			draw_polyline(PackedVector2Array([Vector2(s * 0.85, s * 0.85), Vector2(s * 0.85, s * 0.3),
				Vector2(s * 0.2, s * 0.3)]), color, WIDTH, true)
			draw_polyline(PackedVector2Array([Vector2(s * 0.4, s * 0.12), Vector2(s * 0.2, s * 0.3),
				Vector2(s * 0.4, s * 0.48)]), color, WIDTH, true)
		"use":
			draw_arc(c, s * 0.42, 0.0, TAU, 20, color, WIDTH, true)
			draw_circle(c, s * 0.12, color)
		"if":
			# A fork: one stem splitting into two branches.
			var top := Vector2(c.x, s * 0.1)
			var mid := Vector2(c.x, s * 0.5)
			draw_line(top, mid, color, WIDTH, true)
			draw_line(mid, Vector2(s * 0.15, s * 0.9), color, WIDTH, true)
			draw_line(mid, Vector2(s * 0.85, s * 0.9), color, WIDTH, true)
