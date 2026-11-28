extends "res://tests/TestCase.gd"
## CB-001 camera tiers in FeedView: Mk I is the original PS1 feed exactly; each
## tier sets its render size, filter, post params and glitch rate; switching at
## runtime works; project() stays correct at every size.

var _feed: FeedView
var _cam: Camera3D


func before() -> void:
	Link.auto_step = false
	Link.reset(0.0)
	GameState.camera_tier = 1
	_feed = FeedView.new()
	tree.root.add_child(_feed)
	_feed.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_feed.position = Vector2.ZERO
	_feed.size = Vector2(1600, 900)
	_cam = Camera3D.new()
	_feed.world.add_child(_cam)
	_cam.current = true


func after() -> void:
	_feed.free()
	GameState.camera_tier = 1
	Link.auto_step = true


func _param(n: String) -> Variant:
	return _feed._post.get_shader_parameter(n)


func test_mk1_is_the_original_ps1_feed() -> void:
	check_eq(_feed.tier, 1, "tier")
	check_eq(_feed.world.size, Vector2i(320, 180), "320x180")
	check_eq(_feed._rect.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST, "nearest")
	check_eq(_param("feed_size"), Vector2(320, 180), "shader feed size")
	check_eq(_param("smooth_sample"), false, "texel-centre sampling")
	check_near(_param("levels"), 32.0, 0.0001, "15-bit")
	check_near(_param("dither_strength"), 2.0, 0.0001, "strong dither (design 04)")
	check_near(_param("scanline_strength"), 0.025, 0.0001, "faint scanlines")
	check_near(_param("grain"), 0.0, 0.0001, "no grain")
	check_eq(_feed.world.msaa_3d, Viewport.MSAA_DISABLED, "no MSAA")
	check_near(_feed.glitch.rate, 1.0, 0.0001, "full glitch rate")


func test_each_tier_applies_its_settings_at_runtime() -> void:
	for t in range(1, Tuning.CAMERA_TIERS.size() + 1):
		GameState.camera_tier = t
		var d: Dictionary = Tuning.CAMERA_TIERS[t - 1]
		check_eq(_feed.tier, t, "follows GameState.camera_tier")
		var want: Vector2i = d["size"]
		if want == Vector2i.ZERO:
			check(_feed.world.size.x >= 1600, "native at least the feed rect (%s)" % _feed.world.size)
			check_near(float(_feed.world.size.x) / _feed.world.size.y, 16.0 / 9.0, 0.01, "native is 16:9")
		else:
			check_eq(_feed.world.size, want, "%s size" % d["name"])
		check_eq(_param("feed_size"), Vector2(_feed.world.size), "%s shader size" % d["name"])
		var linear: bool = d["linear"]
		check_eq(_feed._rect.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR, linear, "%s filter" % d["name"])
		check_near(_feed.glitch.rate, d["glitch_rate"], 0.0001, "%s glitch rate" % d["name"])
		check_near(_param("levels"), d["levels"], 0.0001, "%s levels" % d["name"])


func test_project_hits_the_feed_centre_at_every_tier_and_shape() -> void:
	for window: Vector2 in [Vector2(1600, 900), Vector2(1600, 1000)]:
		_feed.size = window
		for t in range(1, Tuning.CAMERA_TIERS.size() + 1):
			GameState.camera_tier = t
			var p := _feed.project(_cam.global_position + Vector3(0, 0, -10))
			check(p.distance_to(window * 0.5) < 1.0, "Mk %d at %s: centre %s" % [t, window, p])


func test_lower_glitch_rate_spaces_glitches_out() -> void:
	GameState.camera_tier = Tuning.CAMERA_TIERS.size()
	_feed.glitch._schedule()
	var gap: float = _feed.glitch._next_at - Link.now
	check(gap >= Tuning.GLITCH_INTERVAL_MIN / 0.1 - 0.001, "Mk IV glitches are rare (next in %.0f s)" % gap)



# Issue #66 finding 1 (Worker C's test, as proposed).
func test_tier_change_during_a_blackout_keeps_the_frozen_frame() -> void:
	var feed := FeedView.new()
	tree.root.add_child(feed)
	GameState.camera_tier = 1
	Link.auto_step = false
	Link.reset(0.0)
	Link.blackout(10.0)
	var frozen := feed.world.size
	GameState.camera_tier = 3  # F8 while the link is down
	check_eq(feed.world.size, frozen, "the frozen frame's viewport is not reallocated during the blackout")
	check_eq(feed.world.render_target_update_mode, SubViewport.UPDATE_DISABLED, "still frozen")
	Link.reset(0.0)  # ends the blackout
	check_eq(feed.world.size, Vector2i(800, 450), "the new tier applies once the link is back")
	feed.free()
	Link.auto_step = true


func test_tier_change_during_a_freeze_glitch_waits_for_the_picture() -> void:
	GameState.camera_tier = 1
	_feed.glitch.trigger(true, "freeze")
	GameState.camera_tier = 2
	check_eq(_feed.world.size, Vector2i(320, 180), "held while the freeze glitch holds the frame")
	check_eq(_param("feed_size"), Vector2(320, 180), "shader still matches the frozen texture")
	check_eq(_feed._rect.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST, "filter switched at once")
	check_near(_param("dither_strength"), Tuning.CAMERA_TIERS[1]["dither"], 0.0001, "post params switched at once")
	for i in 5:
		_feed.glitch.advance(1.0 / 60.0)
	check_eq(_feed.world.size, Vector2i(400, 225), "applied when the freeze ends")
	check_eq(_param("feed_size"), Vector2(400, 225), "shader follows")
