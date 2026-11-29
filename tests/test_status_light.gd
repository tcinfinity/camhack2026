extends "res://tests/TestCase.gd"
## CB-002 §1.3: the HUD command status light follows Link's command states.

class Craft:
	extends RefCounted

	func get_true_state() -> Dictionary:
		return {"position": Vector3.ZERO}


var _craft: Craft


func before() -> void:
	Link.auto_step = false
	Tuning.FEED_DELAY = 1.0  # the delayed-feed model, f = d
	Link.reset(1.0)
	_craft = Craft.new()
	Link.set_craft(_craft)
	HUD.clear()
	HUD.set_mode("run")


func after() -> void:
	Tuning.FEED_DELAY = 0.0
	Link.reset(0.0)
	Link.auto_step = true
	HUD.clear()
	HUD.set_mode("")


func _light() -> Control:
	var light: Control = HUD._queue.status_light
	light.refresh()
	return light


func _advance(seconds: float) -> void:
	for i in ceili(seconds * 60.0):
		Link.advance(1.0 / 60.0)
		HUD._queue.status_light.refresh()


func test_light_cycles_white_red_yellow_green_white() -> void:
	check_eq(_light().summary(), "idle", "white: nothing in flight")
	check_eq(_light().lights(), [] as Array[String], "no per-command lights")
	Link.send({"type": "jump"})
	check_eq(_light().summary(), "sent", "red")
	check_eq(_light().lights(), ["sent"] as Array[String], "one light")
	_advance(1.1)
	check_eq(_light().summary(), "received", "yellow")
	check_eq(HUD._queue.status_light.lights(), ["received"] as Array[String],
			"the light stays after the command's row has left the list")
	_advance(1.3)
	check_eq(_light().summary(), "confirmed", "green")
	_advance(Tuning.COMMAND_CONFIRMED_SHOW_S + 0.3)
	check_eq(_light().summary(), "idle", "white again")


## Steps frame by frame; returns [state, seconds] for each run of the summary.
func _watch(seconds: float) -> Array:
	var runs := []
	for i in roundi(seconds * 60.0):
		var s: String = _light().summary()
		if runs.is_empty() or runs[-1][0] != s:
			runs.append([s, 0.0])
		runs[-1][1] += 1.0 / 60.0
		Link.advance(1.0 / 60.0)
	return runs


func test_every_step_stays_readable_on_a_live_and_a_delayed_feed() -> void:
	for f: float in [0.0, 1.0]:
		for d: float in [0.0, 1.0]:
			Tuning.FEED_DELAY = f
			Link.reset(d)
			Link.set_craft(_craft)
			_advance(0.2)
			Link.send({"type": "jump"})
			var runs := _watch(d + f + 4.0)
			var where := "d=%.0f f=%.0f" % [d, f]
			check_eq(runs.map(func(r: Array) -> String: return r[0]),
					["sent", "received", "confirmed", "idle"], where)
			for i in mini(runs.size(), 3):
				check(runs[i][1] >= Tuning.COMMAND_STEP_MIN_S - 0.02,
						"%s: %s shown for only %.2f s" % [where, runs[i][0], runs[i][1]])


func test_the_light_never_runs_ahead_of_the_link() -> void:
	Tuning.FEED_DELAY = 0.0
	var rank := ["idle", "sent", "received", "confirmed"]
	var id := Link.send({"type": "jump"})
	for i in 180:
		var shown: String = _light().lights()[0] if not _light().lights().is_empty() else "idle"
		for c in Link.command_states():
			if c["id"] == id:
				check(rank.find(shown) <= rank.find(c["state"]), "shows %s, link says %s" % [shown, c["state"]])
		Link.advance(1.0 / 60.0)


func test_a_link_reset_drops_the_lights() -> void:
	Tuning.FEED_DELAY = 0.0
	Link.send({"type": "jump"})
	_advance(1.2)
	Link.reset(1.0)
	check_eq(_light().summary(), "idle", "nothing in flight after a reset")
	check_eq(_light().lights(), [] as Array[String], "no stale lights")


func test_one_light_per_command_and_a_cap() -> void:
	Link.send({"type": "lane_left"})
	_advance(1.1)
	Link.send({"type": "jump"})
	check_eq(_light().lights(), ["received", "sent"] as Array[String], "oldest first, each its own state")
	check_eq(_light().summary(), "sent", "the summary shows the least advanced")
	for i in 20:
		Link.send({"type": "jump"})
	check_eq(_light().lights().size(), HUD._queue.status_light.MAX_LIGHTS, "capped")
	check_eq(HUD._queue.status_light._hidden, 22 - HUD._queue.status_light.MAX_LIGHTS, "the rest counted")


func test_colours_are_the_brief_s() -> void:
	check_eq(HudStyle.light_color("idle"), HudStyle.LIGHT_IDLE, "white")
	check_eq(HudStyle.light_color("sent"), HudStyle.LIGHT_SENT, "red")
	check_eq(HudStyle.light_color("received"), HudStyle.LIGHT_RECEIVED, "yellow")
	check_eq(HudStyle.light_color("confirmed"), HudStyle.LIGHT_CONFIRMED, "green")
