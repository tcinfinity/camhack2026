extends "res://tests/TestCase.gd"
## HUD alert logic (§2): notification stacking, banner priority and countdown.
## Drives the components' advance(dt) directly, so no frames are needed.


func before() -> void:
	HUD.clear()
	HUD.set_mode("run")


func after() -> void:
	HUD.clear()
	HUD.set_mode("")


func test_notifications_stack_to_max_and_push_out_the_oldest() -> void:
	for i in 5:
		HUD.notify("N%d" % i, "info", 3.0)
	check_eq(HUD._notes.count(), Tuning.NOTIFY_MAX, "capped")


func test_notification_holds_then_leaves() -> void:
	HUD.notify("HELLO", "info", 1.0)
	HUD._notes.advance(0.2 + 0.9)
	check_eq(HUD._notes.count(), 1, "still up during hold")
	HUD._notes.advance(0.2)
	check_eq(HUD._notes.count(), 0, "leaving after slide-in + hold")


func test_banner_priority() -> void:
	HUD.banner("LOW", "warning")
	HUD.banner("HIGH", "critical")
	check_eq(HUD._banner.text, "HIGH", "higher replaces lower")
	HUD.banner("LOW AGAIN", "warning")
	check_eq(HUD._banner.text, "HIGH", "lower does not replace higher")
	HUD.banner("SAME", "critical")
	check_eq(HUD._banner.text, "SAME", "same level replaces")


func test_banner_countdown_removes_itself() -> void:
	HUD.banner("SOLAR CONJUNCTION IN 10", "warning", 2.0)
	HUD._banner.advance(1.5)
	check(HUD._banner.is_active(), "active during countdown")
	check_near(HUD._banner.remaining, 0.5, 0.001, "counts down")
	HUD._banner.advance(0.6)
	check(not HUD._banner.is_active(), "gone at zero")
	HUD.banner("LOW", "warning")
	check_eq(HUD._banner.text, "LOW", "a fading banner does not block a new one")


func test_clear_banner_and_clear() -> void:
	HUD.banner("X", "critical")
	HUD.clear_banner()
	check(not HUD._banner.is_active(), "clear_banner")
	HUD.notify("A")
	HUD.banner("Y", "danger")
	HUD.clear()
	check_eq(HUD._notes.count(), 0, "clear drops notifications")
	check(not HUD._banner.is_active(), "clear drops the banner")


func test_banner_countdown_follows_the_link_clock() -> void:
	Link.auto_step = false
	Link.reset(0.0)
	HUD.banner("SOLAR CONJUNCTION IN", "critical", 5.0)
	Link.advance(2.0)  # a mission stepping Link by itself, or a long frame
	HUD._banner.advance(0.016)
	check_near(HUD._banner.remaining, 3.0, 0.001, "link time, not frame time")
	HUD._banner.advance(0.5)  # link clock still: falls back to the frame delta
	check_near(HUD._banner.remaining, 2.5, 0.001, "frame delta while the link clock is still")
	Link.auto_step = true


func test_banner_clears_the_link_block_and_the_mining_editor() -> void:
	HUD.banner("VOLCANO ERUPTION · LANES 2–3", "danger")
	for mode: String in ["run", "mining"]:
		HUD.set_mode(mode)
		var link := Rect2(HUD._link_panel.position, HUD._link_panel.get_combined_minimum_size())
		var banner := Rect2(HUD._banner.position, HUD._banner.size)
		check(HUD._frame.size.x >= 1000.0, "%s: the HUD frame has a real size" % mode)
		check(not banner.intersects(link), "%s: banner clear of the link block" % mode)
		check(banner.end.x <= HUD._frame.size.x - HudStyle.INSET, "%s: banner inside the frame" % mode)
	HUD.set_mode("mining")
	var banner := Rect2(HUD._banner.position, HUD._banner.size)
	check(banner.end.x <= HUD._editor_left(), "mining: banner ends left of the block editor")
	check(HUD._radio.centre < HUD._editor_left() - HUD._radio.WIDTH * 0.5, "mining: radio line left of the editor")


func test_radio_lines_resolve_from_json() -> void:
	check_eq(RadioLines.text("launch_predictor_off"), "Telemetry predictor offline. You're on your own.", "text")
	check_eq(RadioLines.text("no_such_line"), "no_such_line", "unknown id falls back to the id")
	check_eq(RadioLines.audio("run_start"), "", "no recorded audio yet")



func test_shield_armed_shows_beside_the_hull_whatever_the_slot_holds() -> void:
	var panel = HUD._status_panel
	HUD.set_status({"powerup": "booster", "shield_armed": true, "hull": 2})
	check(panel._armed.visible, "ARMED shows with a booster in the slot")
	check(panel._rows["hull"].visible, "hull row visible")
	HUD.set_status({"shield_armed": false})
	check(not panel._armed.visible, "hidden once used up")
	HUD.clear()
	check(not panel._armed.visible, "clear hides it")
