extends Control
## The gold plate under the goal card (and, `plain`, under its HELP panel):
## bottom-left corner cut at 45 degrees, gold rim, a sheen that sweeps across.

const GOLD := Color("f0bf4c")
const PALE := Color("ffe9ad")
const DEEP := Color("8a6220")
const INK := Color("241a06")
const WARN := Color("ffb28a")
const FILL_TOP := Color(0.19, 0.135, 0.045, 0.95)
const FILL_BOTTOM := Color(0.07, 0.05, 0.025, 0.95)
const CUT := 28.0
const SHEEN_EVERY_S := 4.5
const SHEEN_S := 1.1
const BAND := 46.0

var plain := false   # no sheen: something to read
var done := false    # the goal is finished: brighter
var hover := 0.0     # 0..1, Card sets it
var flash := 0.0     # 1..0
var _t := 3.6        # the first sweep comes soon


func _process(delta: float) -> void:
	_t = fmod(_t + delta * (1.0 + hover), SHEEN_EVERY_S)
	if is_visible_in_tree():
		queue_redraw()


## The outline, clockwise from the top left, `inset` px inside the edge.
func outline(inset := 0.0) -> PackedVector2Array:
	var w := size.x - inset
	var h := size.y - inset
	var cut := CUT - inset * 0.4
	return PackedVector2Array([Vector2(inset, inset), Vector2(w, inset), Vector2(w, h),
			Vector2(inset + cut, h), Vector2(inset, h - cut)])


func _draw() -> void:
	if size.y < CUT * 2.0:
		return
	var shape := outline()
	# A soft shadow that deepens and drops as the card lifts.
	for i in 10:
		var drop := Vector2(0.0, 3.0 + 7.0 * hover)
		draw_colored_polygon(_moved(outline(-i * 1.4), drop), Color(0.0, 0.0, 0.0, 0.035))
	var lit := 1.0 if done else flash
	var colours := PackedColorArray()
	for p in shape:
		var down := clampf(p.y / size.y, 0.0, 1.0)
		var c := FILL_TOP.lerp(FILL_BOTTOM, down)
		colours.append(PALE.lerp(GOLD, down) if done else c.lerp(Color(DEEP, 0.96), lit))
	draw_polygon(shape, colours)
	# The header bar: a short bright rule over a faint full one.
	draw_line(Vector2(1.0, 2.5), Vector2(size.x - 1.0, 2.5), Color(GOLD, 0.35), 3.0)
	draw_line(Vector2(1.0, 2.5), Vector2(size.x * 0.38, 2.5), PALE, 3.0)
	if not plain:
		_sheen(shape)
	var rim := shape.duplicate()
	rim.append(shape[0])
	if hover > 0.0 or flash > 0.0:
		draw_polyline(rim, Color(GOLD, 0.25 * maxf(hover, flash)), 7.0, true)
	draw_polyline(rim, GOLD.lerp(PALE, maxf(hover * 0.6, lit)), 1.8, true)
	var inner := outline(5.0)
	inner.append(inner[0])
	draw_polyline(inner, Color(GOLD, 0.28), 1.0, true)
	# The cut corner's own gold chip.
	draw_colored_polygon(PackedVector2Array([Vector2(0.0, size.y - CUT + 9.0),
			Vector2(CUT - 9.0, size.y), Vector2(0.0, size.y)]), Color(GOLD, 0.9))
	if done:  # a big tick on the right
		var at := Vector2(size.x - 40.0, size.y * 0.5)
		draw_polyline(PackedVector2Array([at + Vector2(-14, 1), at + Vector2(-4, 12), at + Vector2(16, -12)]),
				INK, 4.0, true)
	if flash > 0.0:
		draw_colored_polygon(shape, Color(Color.WHITE, 0.7 * flash * flash))


## A slanted band of light crossing the plate, clipped to it.
func _sheen(shape: PackedVector2Array) -> void:
	if _t > SHEEN_S:
		return
	var slant := size.y * 0.6
	var x := lerpf(-BAND - slant, size.x + BAND, _t / SHEEN_S)
	for layer: Vector2 in [Vector2(1.0, 0.07), Vector2(0.4, 0.09)]:
		var half := BAND * 0.5 * layer.x
		var mid := x + BAND * 0.5
		var band := PackedVector2Array([Vector2(mid - half + slant, 0.0), Vector2(mid + half + slant, 0.0),
				Vector2(mid + half, size.y), Vector2(mid - half, size.y)])
		for piece in Geometry2D.intersect_polygons(shape, band):
			draw_colored_polygon(piece, Color(PALE, layer.y))


func _moved(points: PackedVector2Array, by: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in points:
		out.append(p + by)
	return out


## A step's number in a gold diamond; a tick once it is done.
class Badge extends Control:
	var number := 1
	var done := false
	var current := false

	func _init() -> void:
		custom_minimum_size = Vector2(26.0, 26.0)
		size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := Vector2(13.0, 12.0)
		var diamond := PackedVector2Array([c + Vector2(0, -12), c + Vector2(12, 0), c + Vector2(0, 12),
				c + Vector2(-12, 0), c + Vector2(0, -12)])
		if current:
			draw_colored_polygon(diamond.slice(0, 4), Color("f0bf4c"))
		else:
			draw_polyline(diamond, Color("8cf5b5") if done else Color(0.94, 0.75, 0.3, 0.7), 1.4, true)
		if done:
			draw_polyline(PackedVector2Array([c + Vector2(-5, 0), c + Vector2(-1.5, 4), c + Vector2(6, -4)]),
					Color("8cf5b5"), 2.0, true)
			return
		var f := HudStyle.font("cond_bold")
		draw_string(f, Vector2(c.x - 13.0, c.y + 5.5), str(number), HORIZONTAL_ALIGNMENT_CENTER, 26.0, 15,
				INK if current else Color("ffe9ad"))
