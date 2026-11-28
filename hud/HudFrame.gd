extends Control
## Thin corner brackets framing the feed, and the feed label bottom-left. Owner: A.

const ARM := 40.0

var _feed_label: Label


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feed_label = HudStyle.label("", 12, HudStyle.TEXT_DIM, "mono")
	HudStyle.floating(_feed_label)
	_feed_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_feed_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_feed_label.position = Vector2(HudStyle.INSET, -HudStyle.INSET - 16.0)
	add_child(_feed_label)
	resized.connect(queue_redraw)


func _process(_delta: float) -> void:
	# Placeholder bitrate: it wobbles while the link is up and reads 0 in a blackout.
	var kbps := 0.0 if Link.is_blackout() else 1.2 + 0.1 * sin(Link.now * 1.7)
	_feed_label.text = "FEED %d×%d · 15-BIT\nDOWNLINK %.1f kbps" % [Tuning.FEED_SIZE.x, Tuning.FEED_SIZE.y, kbps]


func _draw() -> void:
	var m := HudStyle.MARGIN
	for corner: Vector2 in [Vector2(m, m), Vector2(size.x - m, m), Vector2(m, size.y - m), size - Vector2(m, m)]:
		var dx := ARM if corner.x < size.x * 0.5 else -ARM
		var dy := ARM if corner.y < size.y * 0.5 else -ARM
		draw_polyline(PackedVector2Array([corner + Vector2(dx, 0.0), corner, corner + Vector2(0.0, dy)]),
				HudStyle.TEXT, 1.0)
