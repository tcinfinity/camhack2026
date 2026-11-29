extends "res://tests/TestCase.gd"
## GlitchFX (§3): fairness guards, forced glitches, clean stop.

var _feed: FeedView
var _g: GlitchFX


func before() -> void:
	Link.auto_step = false
	Link.reset(2.0)
	HUD.clear()
	GameState.flags["glitches"] = true
	GameState.camera_tier = 1  # these tests assume the Mk I glitch rate
	_feed = FeedView.new()
	tree.root.add_child(_feed)
	_g = _feed.glitch
	_g.rng.seed = 42


func after() -> void:
	_feed.free()
	HUD.clear()
	Link.reset(0.0)
	Link.auto_step = true
	GameState.flags["glitches"] = true


func _run(seconds: float) -> void:
	for i in int(seconds * 60.0):
		Link.advance(1.0 / 60.0)
		_g.advance(1.0 / 60.0)


func test_glitches_happen_on_their_own_within_the_interval() -> void:
	var seen := []
	_g.glitched.connect(func(kind: String, _f: int) -> void: seen.append(kind))
	_run(Tuning.GLITCH_INTERVAL_MAX * 3.0 + 1.0)
	check(seen.size() >= 3, "at least one glitch per max interval, got %d" % seen.size())
	for k: String in seen:
		check(k in GlitchFX.KINDS, "known kind")


func test_glitch_ends_and_resets_the_shader() -> void:
	check(_g.trigger(true), "forced")
	_run(Tuning.GLITCH_DURATION_MAX + 0.05)
	check_eq(_g.active, "", "stopped")
	check_eq(_feed._post.get_shader_parameter("glitch_repeat"), 0.0, "repeat off")
	check_eq(_feed._post.get_shader_parameter("glitch_shift"), 0.0, "shift off")
	check_eq(_feed.world.render_target_update_mode, SubViewport.UPDATE_ALWAYS, "feed live")


func test_suppress_blocks_glitches() -> void:
	_feed.suppress_glitch(5.0)
	check(not _g.trigger(), "suppressed")
	_run(5.1)
	check(_g.can_glitch(), "allowed again")


func test_no_glitch_in_a_banners_final_second() -> void:
	HUD.banner("IMPACT IMMINENT", "danger", 3.0)
	check(_g.can_glitch(), "allowed with 3 s left")
	Link.advance(2.2)
	HUD._banner.advance(2.2)
	check(not _g.can_glitch(), "blocked in the final second")


func test_no_glitch_during_blackout_or_with_flag_off() -> void:
	Link.blackout(2.0)
	check(not _g.trigger(), "blackout")
	Link.reset(2.0)
	GameState.flags["glitches"] = false
	check(not _g.trigger(), "flag off")


func test_force_ignores_guards_and_sets_the_tag() -> void:
	_feed.suppress_glitch(10.0)
	_feed.force_glitch()
	check(_g.active != "", "forced through suppression")
	check(_g.tag_until > Link.now, "HUD tag shows")
	check(_g.frame_id > 0, "frame number")


func test_reconnect_after_blackout_is_a_shift_not_a_freeze() -> void:
	for i in 10:
		Link.blackout(0.1)
		_run(0.15)
		check_eq(_g.active, "shift", "reconnect glitch")
		check_eq(_feed.world.render_target_update_mode, SubViewport.UPDATE_ALWAYS, "feed live")
		_run(Tuning.GLITCH_DURATION_MAX + 0.05)


func test_suppress_ends_a_running_glitch_at_once() -> void:
	for kind: String in GlitchFX.KINDS:
		_g.trigger(true, kind)
		check_eq(_g.active, kind, "%s running" % kind)
		_feed.suppress_glitch(Tuning.GLITCH_HAZARD_GUARD)
		check_eq(_g.active, "", "%s ended by suppress" % kind)
		check_eq(_feed._post.get_shader_parameter("glitch_band"), Vector2(-1.0, -1.0), "band reset")
		check_eq(_feed._post.get_shader_parameter("glitch_repeat"), 0.0, "repeat reset")
		check_eq(_feed.world.render_target_update_mode, SubViewport.UPDATE_ALWAYS, "%s: feed live" % kind)
		_run(Tuning.GLITCH_HAZARD_GUARD + 0.05)


# Issue #45 finding 2 (Worker C's test, as proposed).
func test_glitch_ends_when_link_resets() -> void:
	_run(40.0)
	_g.trigger(true, "shift")
	Link.reset(2.0)  # checkpoint restart / next mining level
	_run(1.0)
	check_eq(_g.active, "", "a glitch running at a Link.reset ends within its 0.4 s")
	check(Link.now >= _g.tag_until, "the PACKET LOSS tag does not outlive the reset")
	var fired := [0]
	_g.glitched.connect(func(_k: String, _f: int) -> void: fired[0] += 1)
	_run(Tuning.GLITCH_INTERVAL_MAX + 1.0)
	check(fired[0] >= 1, "glitches resume within GLITCH_INTERVAL_MAX after a reset")


func test_link_reset_unfreezes_and_clears_the_shader_at_once() -> void:
	_run(5.0)
	_g.trigger(true, "freeze")
	Link.reset(2.0)
	_g.advance(1.0 / 60.0)
	check_eq(_g.active, "", "stopped on the first tick after the reset")
	check_eq(_feed.world.render_target_update_mode, SubViewport.UPDATE_ALWAYS, "feed live")
	check_eq(_feed._post.get_shader_parameter("glitch_band"), Vector2(-1.0, -1.0), "band cleared")
