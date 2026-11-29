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
