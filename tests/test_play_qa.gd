extends "res://tests/TestCase.gd"
## Layout faults found watching the missions (play-qa).

const TeachOverlay := preload("res://hud/TeachOverlay.gd")


func test_teach_text_never_lies_over_what_it_rings() -> void:
	var overlay: CanvasLayer = TeachOverlay.new()
	overlay.auto_continue = false
	tree.root.add_child(overlay)
	var screen: Vector2 = overlay._paint.size
	# A tall ring just below the middle (the dig's mapped cave), one just above
	# it, and one at each edge.
	for share: Array in [[0.33, 0.70], [0.30, 0.62], [0.05, 0.15], [0.80, 0.95]]:
		var ring := Rect2(screen.x * 0.3, screen.y * share[0], screen.x * 0.3,
			screen.y * (share[1] - share[0]))
		overlay.target = func(_id: String) -> Rect2: return ring
		overlay.start("world", "This is all its sonar has mapped so far. Whatever rock it hasn't heard, "
			+ "we can't see either.")
		overlay._layout()
		var box := Rect2(overlay._box.position, overlay._box.size)
		check(not box.intersects(ring), "%s: text %s over the ring %s" % [share, box, ring])
		check(Rect2(Vector2.ZERO, screen).encloses(box), "%s: text off screen %s" % [share, box])
		overlay.cancel()
	overlay.free()
	tree.paused = false
