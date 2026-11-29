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
	Link.auto_step = false
	Link.reset(0.0)
	HUD.banner("SOLAR CONJUNCTION IN 10", "warning", 2.0)
	Link.advance(1.5)
	HUD._banner.advance(1.5)
	check(HUD._banner.is_active(), "active during countdown")
	check_near(HUD._banner.remaining, 0.5, 0.001, "counts down")
	Link.advance(0.6)
	HUD._banner.advance(0.6)
	check(not HUD._banner.is_active(), "gone at zero")
	Link.auto_step = true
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
	HUD._banner.advance(0.5)  # a frame between physics ticks
	check_near(HUD._banner.remaining, 3.0, 0.001, "still while the link clock is still")
	Link.auto_step = true


## The link steps 60 times a second; a fast screen draws frames in between.
func test_banner_countdown_keeps_link_time_on_fast_screens() -> void:
	Link.auto_step = false
	for fps: int in [120, 240]:
		Link.reset(0.0)
		HUD.clear()
		HUD.banner("SOLAR CONJUNCTION IN", "critical", 5.0)
		var per_tick := fps / 60
		for frame in fps * 3:   # three seconds of frames
			if frame % per_tick == 0:
				Link.advance(1.0 / 60.0)
			HUD._banner.advance(1.0 / fps)
		check_near(HUD._banner.remaining, 2.0, 0.02, "%d fps" % fps)
		check(HUD._banner.is_active(), "%d fps: still up" % fps)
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


func test_objective_shows_clamps_and_clears() -> void:
	var o = HUD._objective
	check(not o.visible, "hidden until a mission sets it")
	HUD.set_objective("RUN TO THE MINE", "Reach the mine entrance", 1.4, "1.8 km remaining")
	check(o.visible, "shown")
	check_eq(o._text.text, "Reach the mine entrance", "objective sentence")
	check_near(o.progress(), 1.0, 0.0001, "progress clamped to 0..1")
	HUD.set_objective("RUN TO THE MINE", "Reach the mine entrance")
	check(not o._line.visible, "no progress line without progress")
	check(not o._detail.visible, "no detail line without detail")
	HUD.clear()
	check(not o.visible, "clear hides it")


func test_objective_stays_off_the_banner_and_the_mining_editor() -> void:
	HUD.set_objective("RUN TO THE MINE", "Reach the mine entrance", 0.4, "1.8 km remaining")
	HUD.banner("VOLCANO ERUPTION · LANES 2–3", "danger")
	HUD._place_panels()
	var o := Rect2(HUD._objective.position, HUD._objective.size)
	var banner := Rect2(HUD._banner.position, HUD._banner.size)
	check(o.position.x > HUD._frame.size.x * 0.5, "run: top-right")
	check(not o.intersects(banner), "run: clear of the banner")
	HUD.set_mode("mining")
	HUD.set_objective("MINE · LEVEL 4C", "Collect the ore before the link drops", 0.0, "0 / 1 ore")
	HUD._place_panels()
	o = Rect2(HUD._objective.position, HUD._objective.size)
	var editor := Rect2(HUD._editor_left(), Tuning.MINING_EDITOR_TOP, Tuning.MINING_EDITOR_WIDTH,
			HUD._frame.size.y - Tuning.MINING_EDITOR_TOP - Tuning.MINING_EDITOR_BOTTOM)
	check(not o.intersects(editor), "mining: not under the block editor")
	var link := Rect2(HUD._link_panel.position, HUD._link_panel.get_combined_minimum_size())
	check(not o.intersects(link), "mining: under the link block, not on it")
	check(HUD._notes.top >= o.end.y, "mining: notifications start below the objective")


func test_clock_never_reads_sixty_seconds() -> void:
	check_eq(HudStyle.clock(59.96), "00:00:59.9", "truncated, not rounded up to 60.0")
	check_eq(HudStyle.clock(3600.0 + 61.25), "01:01:01.2", "hh:mm:ss.s")


func test_queue_header_names_the_craft_and_mining_notes_wrap() -> void:
	HUD.set_mode("launch")
	check_eq(HUD._queue._title.text, "IN FLIGHT TO ROCKET", "launch flies commands to the rocket")
	HUD.set_mode("run")
	check_eq(HUD._queue._title.text, "IN FLIGHT TO ROVER", "run and mining to the rover")
	HUD.set_mode("mining")
	HUD.notify("LEVEL 4C · CONJUNCTION", "info", 3.0,
			"We lose the link soon. Whatever it runs must look before it moves.")
	var note: Control = HUD._notes._notes[-1]["node"]
	check(note.get_combined_minimum_size().x <= HUD._notes.MAX_W[true] + 20.0,
			"a long note wraps inside the left column, clear of the board")


func test_radio_lines_resolve_from_json() -> void:
	var written: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RadioLines.PATH))
	check_eq(RadioLines.text("launch_predictor_off"), written["launch_predictor_off"]["text"], "text")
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
