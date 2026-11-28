extends "res://tests/TestCase.gd"
## FeedView keeps the 320x180 feed at 16:9 on any window, and project() maps
## into the feed rect.

var _feed: FeedView
var _cam: Camera3D


func before() -> void:
	_feed = FeedView.new()
	tree.root.add_child(_feed)
	_cam = Camera3D.new()
	_feed.world.add_child(_cam)
	_cam.current = true


func after() -> void:
	_feed.free()


func _at(window: Vector2) -> void:
	_feed.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_feed.position = Vector2.ZERO
	_feed.size = window


func test_16_9_windows_are_unchanged() -> void:
	for window: Vector2 in [Vector2(1600, 900), Vector2(1920, 1080)]:
		_at(window)
		check_eq(_feed._feed_rect(), Rect2(Vector2.ZERO, window), "fills %s" % window)
		check_eq(_feed._rect.size, window, "screen fills %s" % window)


func test_taller_window_letterboxes() -> void:
	_at(Vector2(1600, 1000))  # 1280x800 under canvas_items/expand
	var r := _feed._feed_rect()
	check_eq(r, Rect2(0, 50, 1600, 900), "letterbox")
	check_eq(_feed._rect.position, r.position, "screen moved")


func test_wider_window_pillarboxes() -> void:
	_at(Vector2(2133, 900))  # 2560x1080 under canvas_items/expand
	var r := _feed._feed_rect()
	check_near(r.size.x / r.size.y, 16.0 / 9.0, 0.01, "square pixels")
	check_eq(r.size.y, 900.0, "full height")
	check_near(r.position.x, (2133.0 - r.size.x) * 0.5, 1.0, "centred")


func test_project_maps_into_the_feed_rect() -> void:
	_at(Vector2(1600, 1000))
	# A point straight ahead of the camera lands in the centre of the feed.
	var centre := _feed.project(_cam.global_position + Vector3(0, 0, -10))
	check(centre.distance_to(Vector2(800, 500)) < 1.0, "centre %s" % centre)
	_at(Vector2(2133, 900))
	centre = _feed.project(_cam.global_position + Vector3(0, 0, -10))
	check(centre.distance_to(Vector2(1066.5, 450)) < 1.5, "centre %s" % centre)
