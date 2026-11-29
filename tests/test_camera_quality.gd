extends "res://tests/TestCase.gd"
## FeedView.set_quality: the continuous Earth-to-Mars camera (playtest
## amendment): 1.0 native/HDR, 0.0 about Mk I, and an untiered HUD tag.

var _feed: FeedView


func before() -> void:
	Link.auto_step = false
	Link.reset(0.0)
	GameState.camera_tier = 4
	_feed = FeedView.new()
	tree.root.add_child(_feed)
	_feed.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_feed.position = Vector2.ZERO
	_feed.size = Vector2(1600, 900)


func after() -> void:
	_feed.free()
	GameState.camera_tier = 1
	Link.auto_step = true


func _param(n: String) -> Variant:
	return _feed._post.get_shader_parameter(n)


func test_ends_are_native_hdr_and_about_mk1() -> void:
	_feed.set_quality(1.0)
	check_eq(_feed.world.size, Vector2i(1600, 900), "native")
	check_near(_param("levels"), 256.0, 0.0001, "full colour")
	check_near(_param("dither_strength"), 0.0, 0.0001, "no dither")
	check_near(_param("grain"), 0.0, 0.0001, "no grain")
	check_near(_feed.glitch.rate, 0.1, 0.0001, "rare glitches")
	_feed.set_quality(0.0)
	check_eq(_feed.world.size, Vector2i(320, 180), "320x180")
	check_eq(_param("feed_size"), Vector2(320, 180), "shader size")
	check_near(_param("levels"), 32.0, 0.0001, "15-bit")
	check_near(_param("dither_strength"), 2.0, 0.0001, "strong dither")
	check_eq(_feed._rect.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST, "nearest")
	check_near(_feed.glitch.rate, 1.0, 0.0001, "full glitch rate")


func test_falls_steadily() -> void:
	var last := {"w": 100000, "levels": 1000.0, "dither": -1.0, "grain": -1.0, "rate": -1.0}
	for q: float in [1.0, 0.8, 0.6, 0.3, 0.0]:
		_feed.set_quality(q)
		var now := {"w": _feed.world.size.x, "levels": _param("levels"),
			"dither": _param("dither_strength"), "grain": _param("grain"), "rate": _feed.glitch.rate}
		check(now.w < last.w and now.levels < last.levels, "resolution and colour fall at %.1f" % q)
		check(now.dither >= last.dither and now.grain >= last.grain and now.rate > last.rate, "noise rises at %.1f" % q)
		check_near(float(_feed.world.size.x) / _feed.world.size.y, 16.0 / 9.0, 0.01, "16:9")
		last = now


func test_quality_overrides_tiers_until_cleared() -> void:
	_feed.set_quality(0.0)
	GameState.camera_tier = 3
	check_eq(_feed.world.size, Vector2i(320, 180), "a tier change leaves the quality picture")
	_feed.clear_quality()
	check_eq(_feed.world.size, Vector2i(800, 450), "back on the current tier")
	check_near(_feed.glitch.rate, 0.3, 0.0001, "tier glitch rate")


func test_sweeping_quality_does_not_postpone_glitches() -> void:
	_feed.set_quality(1.0)
	var gap: float = _feed.glitch._next_at - Link.now
	for i in range(1, 101):
		_feed.set_quality(1.0 - i / 100.0)
	check_near(_feed.glitch._next_at - Link.now, gap * 0.1, 0.01, "the wait shrinks with the rate")


func test_hud_tag_names_no_mark_while_quality_is_set() -> void:
	var panel: Control = HUD.get("_link_panel")
	_feed.set_quality(1.0)
	panel._process(0.0)
	check_eq(panel._tier_name.text, "CAMERA", "no Mk")
	check_eq(panel._tier_label.text, "NATIVE · HDR", "native")
	_feed.set_quality(0.0)
	panel._process(0.0)
	check_eq(panel._tier_label.text, "320×180 · 15-BIT", "degraded")
	GameState.camera_tier = 2
	panel._process(0.0)
	check_eq(panel._tier_name.text, "CAMERA", "a tier change does not bring Mk back")
	_feed.clear_quality()
	panel._process(0.0)
	check_eq(panel._tier_name.text, "CAM MK II", "tier tag returns")
