extends Control
## The plain dark panel under the goal card and its Help. It turns light when the
## goal is finished.

const GOLD := HudStyle.TEXT_DIM  # labels
const PALE := HudStyle.TEXT      # titles
const INK := HudStyle.INK
const WARN := HudStyle.AMBER

var plain := false   # the Help panel
var done := false    # the goal is finished
var hover := 0.0     # 0..1, Card sets it
var flash := 0.0     # 1..0


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	var box := Rect2(Vector2.ZERO, size)
	draw_rect(box, PALE if done else Color(0.04, 0.036, 0.036, 0.94))
	draw_rect(box, Color(PALE, lerpf(0.3, 0.8, hover)), false, 1.0)
	if done:  # a big tick on the right
		var at := Vector2(size.x - 40.0, size.y * 0.5)
		draw_polyline(PackedVector2Array([at + Vector2(-14, 1), at + Vector2(-4, 12), at + Vector2(16, -12)]),
				INK, 4.0, true)
	if flash > 0.0:
		draw_rect(box, Color(Color.WHITE, 0.7 * flash * flash))


## A step's number in a square; a tick once it is done.
class Badge extends Control:
	var number := 1
	var done := false
	var current := false

	func _init() -> void:
		custom_minimum_size = Vector2(26.0, 26.0)
		size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var box := Rect2(2.0, 1.0, 22.0, 22.0)
		draw_rect(box, HudStyle.GREEN if done else HudStyle.TEXT if current else Color(HudStyle.TEXT, 0.5), current)
		if done:
			draw_polyline(PackedVector2Array([Vector2(8, 12), Vector2(11.5, 16), Vector2(19, 8)]),
					HudStyle.GREEN, 2.0, true)
			return
		draw_string(HudStyle.font("bold"), Vector2(0.0, 17.5), str(number), HORIZONTAL_ALIGNMENT_CENTER, 26.0, 14,
				INK if current else HudStyle.TEXT)
