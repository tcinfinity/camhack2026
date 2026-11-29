class_name RoverSide
extends RefCounted
## The rover drawn flat and side-on for 2D views: the deep dig's grid (image 10)
## and any small map icon. Same look as art/rover.tscn: light body #C7CCD6, blue
## solar strip, mast with camera head, six dark wheels, red tail light, and a drill
## on the nose. A dark outline keeps it readable on any stratum.
##
## Usage, from a CanvasItem's _draw():
##   RoverSide.draw(self, centre, Vector2.RIGHT, 32.0)
## `heading` is the way the drill points (any direction; the body rotates with it
## and stays upright when heading left). `length` is nose to tail in pixels.
## `spin` (0..1, e.g. fmod(time, 1)) turns the drill's thread while it works.

const BODY := Color("c7ccd6")
const BODY_SHADE := Color("9aa1ad")
const PANEL := Color("2f4a86")
const PANEL_GAP := Color("9aaed6")
const TYRE := Color("221e1d")
const HUB := Color("8e939c")
const DRILL := Color("d6dae2")
const OUTLINE := Color("120c0b")
const TAIL := Color("ff4a4a")
const EYE := Color("66e0eb")


static func draw(ci: CanvasItem, centre: Vector2, heading: Vector2, length: float,
		spin := 0.0) -> void:
	var dir := heading.normalized() if heading.length_squared() > 0.0 else Vector2.RIGHT
	var flip := dir.x < -0.5   # heading left: mirror rather than draw it upside down
	var angle := 0.0 if flip else dir.angle()
	var s := length / 32.0     # drawn in a 32 px design space, nose along +X
	ci.draw_set_transform(centre, angle, Vector2(-s if flip else s, s))
	var w := 1.6               # outline width in design pixels
	# drill: a cone on the nose with a turning thread
	ci.draw_colored_polygon(PackedVector2Array([Vector2(8, -5.7), Vector2(18.6, 0), Vector2(8, 5.7)]), OUTLINE)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(9, -4.5), Vector2(17, 0), Vector2(9, 4.5)]), DRILL)
	for i in 3:
		var x := 9.5 + fposmod(i / 3.0 + spin, 1.0) * 5.0
		ci.draw_line(Vector2(x, -_cone_half(x)), Vector2(x + 1.2, _cone_half(x + 1.2)), BODY_SHADE, 0.8)
	# wheels under the body
	for x: float in [-8.0, 0.0, 8.0]:
		ci.draw_circle(Vector2(x, 6.5), 4.4, OUTLINE)
		ci.draw_circle(Vector2(x, 6.5), 3.4, TYRE)
		ci.draw_circle(Vector2(x, 6.5), 1.4, HUB)
	# mast and camera head, at the front like the 3D model
	ci.draw_rect(Rect2(3.0, -12.0, 2.2, 6.0), OUTLINE)
	ci.draw_rect(Rect2(3.5, -12.0, 1.2, 6.0), BODY)
	_outlined(ci, _rounded(Rect2(1.0, -15.5, 7.5, 4.0), 1.5), BODY, w)
	ci.draw_circle(Vector2(7.6, -13.5), 1.0, OUTLINE)
	# body with a seam, a solar strip on top, the tail light and a sensor eye
	_outlined(ci, _rounded(Rect2(-13.0, -6.5, 23.0, 11.0), 3.0), BODY, w)
	ci.draw_rect(Rect2(-12.0, -0.5, 21.0, 0.9), BODY_SHADE)
	ci.draw_rect(Rect2(-11.0, -7.4, 12.5, 2.2), PANEL)
	for x: float in [-7.0, -3.0]:
		ci.draw_line(Vector2(x, -7.4), Vector2(x, -5.2), PANEL_GAP, 0.6)
	ci.draw_rect(Rect2(-13.3, -3.5, 1.6, 2.6), TAIL)
	ci.draw_circle(Vector2(8.0, -2.5), 1.3, EYE)
	ci.draw_set_transform(Vector2.ZERO)


## Half height of the drill cone at x (design space): 4.5 at its base, 0 at the tip.
static func _cone_half(x: float) -> float:
	return 4.5 * clampf((17.0 - x) / 8.0, 0.0, 1.0) - 0.6


static func _outlined(ci: CanvasItem, points: PackedVector2Array, fill: Color, width: float) -> void:
	ci.draw_colored_polygon(points, fill)
	var loop := points.duplicate()
	loop.append(points[0])
	ci.draw_polyline(loop, OUTLINE, width, false)


## Points of a rectangle with rounded corners, clockwise.
static func _rounded(r: Rect2, radius: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var corners: Array[Vector2] = [
		r.position + Vector2(r.size.x - radius, radius),
		r.position + Vector2(r.size.x - radius, r.size.y - radius),
		r.position + Vector2(radius, r.size.y - radius),
		r.position + Vector2(radius, radius)]
	for i in 4:
		for k in 4:
			var a := -PI * 0.5 + (i + k / 3.0) * PI * 0.5
			pts.append(corners[i] + Vector2(cos(a), sin(a)) * radius)
	return pts
