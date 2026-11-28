class_name HudIcon
extends Control
## Thin vector-line icons (no emoji). Set `icon` and `color`. Owner: A.
## Icons: up down left right jump program powerup shield booster predictor
## signal_boost drill forward turn_left turn_right throttle hold abort retreat
## bank.

const WIDTH := 1.6

var icon := "": set = _set_icon
var color := HudStyle.TEXT: set = _set_color


func _init(icon_name := "", icon_color := HudStyle.TEXT, px := 24.0) -> void:
	icon = icon_name
	color = icon_color
	custom_minimum_size = Vector2(px, px)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _set_icon(v: String) -> void:
	icon = v
	queue_redraw()


func _set_color(v: Color) -> void:
	color = v
	queue_redraw()


func _draw() -> void:
	match icon:
		"up", "forward", "throttle":
			_arrow(Vector2(0.5, 0.88), Vector2(0.5, 0.12))
		"down":
			_arrow(Vector2(0.5, 0.12), Vector2(0.5, 0.88))
		"left":
			_arrow(Vector2(0.88, 0.5), Vector2(0.12, 0.5))
		"right":
			_arrow(Vector2(0.12, 0.5), Vector2(0.88, 0.5))
		"jump":
			_arc(Vector2(0.5, 0.8), 0.36, PI, TAU)
			_line([Vector2(0.7, 0.62), Vector2(0.86, 0.8), Vector2(1.0, 0.6)])
			_line([Vector2(0.06, 0.92), Vector2(0.94, 0.92)])
		"program":
			_line([Vector2(0.14, 0.6), Vector2(0.14, 0.9), Vector2(0.86, 0.9), Vector2(0.86, 0.6)])
			_arrow(Vector2(0.5, 0.72), Vector2(0.5, 0.08))
		"powerup":
			_line([Vector2(0.5, 0.08), Vector2(0.86, 0.5), Vector2(0.5, 0.92), Vector2(0.14, 0.5), Vector2(0.5, 0.08)])
		"shield":
			_line([Vector2(0.5, 0.06), Vector2(0.88, 0.2), Vector2(0.88, 0.55), Vector2(0.5, 0.94),
					Vector2(0.12, 0.55), Vector2(0.12, 0.2), Vector2(0.5, 0.06)])
		"booster":
			_line([Vector2(0.2, 0.9), Vector2(0.5, 0.55), Vector2(0.8, 0.9)])
			_line([Vector2(0.2, 0.55), Vector2(0.5, 0.2), Vector2(0.8, 0.55)])
		"predictor":
			_arc(Vector2(0.5, 0.5), 0.36, 0.0, TAU)
			_line([Vector2(0.5, 0.02), Vector2(0.5, 0.3)])
			_line([Vector2(0.5, 0.7), Vector2(0.5, 0.98)])
			_line([Vector2(0.02, 0.5), Vector2(0.3, 0.5)])
			_line([Vector2(0.7, 0.5), Vector2(0.98, 0.5)])
		"signal_boost":
			_arc(Vector2(0.5, 0.9), 0.25, PI * 1.2, PI * 1.8)
			_arc(Vector2(0.5, 0.9), 0.5, PI * 1.2, PI * 1.8)
			_arc(Vector2(0.5, 0.9), 0.75, PI * 1.2, PI * 1.8)
		"drill":
			_line([Vector2(0.25, 0.1), Vector2(0.75, 0.1), Vector2(0.5, 0.92), Vector2(0.25, 0.1)])
			_line([Vector2(0.33, 0.38), Vector2(0.67, 0.38)])
			_line([Vector2(0.41, 0.64), Vector2(0.59, 0.64)])
		"turn_left":
			_line([Vector2(0.8, 0.9), Vector2(0.8, 0.35), Vector2(0.2, 0.35)])
			_line([Vector2(0.4, 0.15), Vector2(0.2, 0.35), Vector2(0.4, 0.55)])
		"turn_right":
			_line([Vector2(0.2, 0.9), Vector2(0.2, 0.35), Vector2(0.8, 0.35)])
			_line([Vector2(0.6, 0.15), Vector2(0.8, 0.35), Vector2(0.6, 0.55)])
		"abort":  # stop: a square
			_line([Vector2(0.2, 0.2), Vector2(0.8, 0.2), Vector2(0.8, 0.8), Vector2(0.2, 0.8), Vector2(0.2, 0.2)])
		"bank":  # a canister leaving the uplink pad
			_line([Vector2(0.32, 0.52), Vector2(0.68, 0.52), Vector2(0.68, 0.76), Vector2(0.32, 0.76),
					Vector2(0.32, 0.52)])
			_arrow(Vector2(0.5, 0.42), Vector2(0.5, 0.02))
			_line([Vector2(0.1, 0.94), Vector2(0.9, 0.94)])
		"retreat":  # back to base: a hook arrow returning to a base line
			_line([Vector2(0.86, 0.1), Vector2(0.86, 0.42), Vector2(0.24, 0.42)])
			_line([Vector2(0.42, 0.24), Vector2(0.24, 0.42), Vector2(0.42, 0.6)])
			_line([Vector2(0.1, 0.9), Vector2(0.9, 0.9)])
		_:
			_arc(Vector2(0.5, 0.5), 0.12, 0.0, TAU)


func _line(points: Array) -> void:
	var pts := PackedVector2Array()
	for p: Vector2 in points:
		pts.append(p * size)
	draw_polyline(pts, color, WIDTH, true)


func _arrow(from: Vector2, to: Vector2) -> void:
	var dir := (to - from).normalized()
	var side := Vector2(-dir.y, dir.x)
	_line([from, to])
	_line([to - dir * 0.3 + side * 0.28, to, to - dir * 0.3 - side * 0.28])


func _arc(center: Vector2, radius: float, from: float, to: float) -> void:
	draw_arc(center * size, radius * size.x, from, to, 24, color, WIDTH, true)
