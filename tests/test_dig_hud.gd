extends "res://tests/TestCase.gd"
## CB-005 §7: the layered dig's HUD, fed only by the §15 dig_hud_changed state.

const DigHud := preload("res://hud/DigHud.gd")
const Preview := preload("res://hud/test/DigHudPreview.gd")


func _hud(changes := {}) -> Control:
	var hud := DigHud.new()
	var state := Preview.STATE.duplicate(true)
	state.merge(changes, true)
	hud.apply(state)
	return hud


func test_the_stack_lists_the_surface_and_every_layer() -> void:
	var hud := _hud()
	var rows: Array = hud.layer_rows()
	check_eq(rows.size(), 6, "surface and five layers")
	check_eq(rows[0]["head"], "SURFACE", "surface first")
	check_eq(rows[2]["head"], "L2: 25 M", "depth")
	check_eq(rows[2]["lines"], ["Sandstone", "Explored 31%"], "explored")
	check(rows[2]["here"], "the rover is on L2")
	check(not rows[1]["here"], "and only there")
	check(rows[3]["locked"], "L3 locked")
	check_eq(rows[3]["lines"], ["Basalt"], "a locked layer shows no exploration")
	check_eq(rows[3]["reason"], "Needs Drill Mk II", "requirement text")
	hud.free()


func test_a_depth_range_reads_as_one() -> void:
	var hud := _hud({"layer": 0, "layers": [{"id": 1, "name": "Regolith", "depth_m": [0, 18],
			"explored": 0.0, "locked": false, "reason": ""}]})
	check(hud.layer_rows()[0]["here"], "layer 0 is the surface")
	check_eq(hud.layer_rows()[1]["head"], "L1: 0–18 M", "the data file's range")
	hud.free()


func test_the_radio_shadow_sits_above_the_first_layer_below_it() -> void:
	var hud := _hud()
	check_eq(hud.shadow_row(), 4, "between L3 and L4")
	hud.apply(Preview.STATE.merged({"shadow_m": 200.0}, true))
	check_eq(hud.shadow_row(), -1, "none when nothing is that deep")
	hud.free()


func test_title_tabs_and_rover_stats() -> void:
	var hud := _hud()
	check_eq(hud.titles(), ["DEEP DIG · ASH RIDGE", "LAYER 2 · SANDSTONE"], "title")
	check_eq(hud.tabs(), [{"text": "MANUAL", "active": false}, {"text": "PROGRAM", "active": true}], "tabs")
	check_eq(hud.stats().map(func(s: Dictionary) -> String: return "%s %s" % [s["value"], s["label"]]),
			["61% BATTERY", "7 / 16 CARGO", "MK I DRILL", "2 LUMENITE"], "stats, empty counts left out")
	hud.apply(Preview.STATE.merged({"mode": "manual", "program_locked": true, "drill_tier": 2}, true))
	check_eq(hud.tabs(), [{"text": "MANUAL", "active": true}, {"text": "PROGRAM (LOCKED)", "active": false}],
			"locked program tab")
	check_eq(hud.stats()[2]["value"], "MK II", "drill tier")
	hud.free()


func test_nothing_to_show_before_the_first_state() -> void:
	var hud := DigHud.new()
	check_eq(hud.layer_rows(), [], "no rows")
	check_eq(hud.shadow_row(), -1, "no shadow")
	check_eq(hud.titles(), ["", ""], "no title")
	check_eq(hud.mouse_filter, Control.MOUSE_FILTER_IGNORE, "never takes the editor's clicks")
	hud.free()


func test_the_layered_mode_puts_the_shared_hud_where_cb005_has_it() -> void:
	HUD.clear()
	HUD.set_mode("dig_layers")
	HUD.set_objective("OBJECTIVE", "Fill cargo and get back to the shaft.", 0.4, "Cargo 7 / 16")
	HUD._place_panels()
	check(HUD.visible, "mode accepted")
	check(not HUD._status_panel.visible, "the dig's own rover stats replace the status block")
	check(HUD._objective.position.x > HUD._frame.size.x * 0.5, "objective top-right")
	check(HUD._banner.position.y > 100.0, "banner under the layer title")
	HUD._link_panel._process(0.0)
	check_eq(HUD._link_panel._tier_name.text, "NO CAMERA, SONAR ONLY", "no camera underground")
	check(HUD._notes.offset_left > 300.0, "notes clear of the layer stack")
	check(HUD._radio.bottom < HUD._radio.BOTTOM, "radio under the tile key")
	HUD.set_mode("run")
	check(HUD._status_panel.visible, "status back")
	check_near(HUD._banner.position.y, HUD.BANNER_TOP, 0.01, "banner back")
	HUD._link_panel._process(0.0)
	check(HUD._link_panel._tier_name.text != "NO CAMERA, SONAR ONLY", "camera badge back")
	check_near(HUD._radio.bottom, HUD._radio.BOTTOM, 0.01, "radio back")
	HUD.clear()
	HUD.set_mode("")
