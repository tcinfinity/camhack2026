extends "res://tests/TestCase.gd"
## CB-002: cargo and depth in the status block, and the landing and dig modes.


func before() -> void:
	HUD.clear()
	HUD.set_mode("run")


func after() -> void:
	HUD.clear()
	HUD.set_mode("")


func test_cargo_shows_unbanked_and_banked_apart() -> void:
	var panel = HUD._status_panel
	check(not panel.row("cargo").visible, "no cargo until a run sets it")
	check(panel.row("ore").visible, "ore score in a plain run")
	HUD.set_status({"unbanked": 24, "banked": 60, "cargo_max": 40})
	check(panel.row("cargo").visible, "cargo row")
	check(not panel.row("ore").visible, "the old ore score gives way to cargo")
	check_eq(panel._unbanked.text, "24", "at risk")
	check_eq(panel._banked.text, "60", "safe")
	check_near(panel._cargo_bar.fraction, 0.6, 0.0001, "bar")
	check_eq(panel._unbanked.label_settings.font_color, HudStyle.AMBER, "unbanked is amber")
	check_eq(panel._cargo_text.text, "hold 24 / 40", "fill")
	HUD.set_status({"unbanked": 40})
	check(panel._cargo_text.text.begins_with("HOLD FULL"), "says the hold is full")
	HUD.clear()
	check(not panel.row("cargo").visible, "clear resets")


func test_landing_and_dig_modes() -> void:
	var panel = HUD._status_panel
	HUD.set_mode("landing")
	check(HUD.visible, "landing accepted")
	check(panel.row("hull").visible, "hull")
	check(not panel.row("speed").visible, "no run rows")
	check_eq(HUD._queue._title.text, "IN FLIGHT TO LANDER", "noun")
	HUD.set_mode("dig")
	HUD.set_status({"unbanked": 4, "banked": 0, "cargo_max": 12, "depth": 72.0, "battery": 0.71, "hull": 2})
	HUD.set_objective("DEEP DIG · ASH RIDGE", "Reach the Lumenite seam", 0.5, "72 m down")
	HUD.banner("RADIO SHADOW", "warning")
	HUD._place_panels()
	check_eq(panel._depth.text, "72 m", "depth")
	for row_name: String in ["cargo", "depth", "battery", "hull"]:
		check(panel.row(row_name).visible, "%s in a dig" % row_name)
	check_eq(HUD._queue._title.text, "IN FLIGHT TO DRILL BOT", "noun")
	var editor_left: float = HUD._editor_left()
	check_near(editor_left, HUD._frame.size.x - HudStyle.INSET - Tuning.HUD_DIG_EDITOR_WIDTH, 0.5, "dig editor")
	for c: Control in [panel, HUD._objective, HUD._banner, HUD._queue]:
		check(c.position.x + c.size.x <= editor_left, "clear of the editor: %s" % c.get_script().resource_path.get_file())
	check(panel.position.x < HUD._frame.size.x * 0.5, "status on the left")
	check(HUD._radio.centre + HUD._radio.width * 0.5 <= editor_left, "radio line clear of the editor")
	HUD.set_mode("run")
	check_eq(HUD._radio.width, HUD._radio.WIDTH, "radio back to full width")


func test_a_prospecting_run_hides_the_unused_ore_score() -> void:
	# Run.status_values always sends "ore", which stays 0 while there is cargo.
	HUD.set_status({"hull": 3, "ore": 0, "unbanked": 4, "banked": 0, "cargo_max": 8})
	check(not HUD._status_panel.row("ore").visible, "cargo replaces the ore score")
	check(HUD._status_panel.row("hull").visible, "the line it shared stays")


func test_bank_and_return_have_queue_icons() -> void:
	var queue: Script = HUD._queue.get_script()
	check_eq(queue.Chip._look({"type": "bank", "label": "Bank cargo"}), ["bank", "Bank cargo"], "bank")
	check_eq(queue.Chip._look({"type": "return"}), ["retreat", "Return"], "return")
