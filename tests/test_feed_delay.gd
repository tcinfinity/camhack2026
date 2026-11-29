extends "res://tests/TestCase.gd"
## Tuning.FEED_DELAY is the one downlink delay: telemetry and radio arrive that
## late; the uplink is unaffected.

const DT := 1.0 / 60.0


class FakeCraft:
	var x := 0.0
	func get_true_state() -> Dictionary:
		return {"position": Vector3(x, 0, 0)}


var arrived: Array = []
var radio: Array = []


func before() -> void:
	Link.auto_step = false
	Tuning.FEED_DELAY = 0.0
	Link.reset(2.0)
	arrived = []
	radio = []
	Link.command_arrived.connect(_on_cmd)
	Link.radio_arrived.connect(_on_radio)


func after() -> void:
	Link.command_arrived.disconnect(_on_cmd)
	Link.radio_arrived.disconnect(_on_radio)
	Tuning.FEED_DELAY = 0.0
	Link.reset(0.0)
	Link.auto_step = true


func _on_cmd(cmd: Dictionary) -> void:
	arrived.append({"cmd": cmd, "at": Link.now})


func _on_radio(id: String, lateness: float) -> void:
	radio.append({"id": id, "lateness": lateness})


func _step(seconds: float, craft: FakeCraft = null, speed := 0.0) -> void:
	for i in roundi(seconds / DT):
		if craft != null:
			craft.x += speed * DT
		Link.advance(DT)


func test_live_shows_live_but_commands_take_the_full_delay() -> void:
	var craft := FakeCraft.new()
	Link.set_craft(craft)
	Link.send({"type": "jump"})
	_step(3.0, craft, 10.0)
	var shown: float = Link.displayed_state()["position"].x
	# Within one snapshot interval (0.1 s at 10 m/s = 1 m) plus interpolation lag.
	check(craft.x - shown <= 10.0 * 2.0 / Tuning.SNAPSHOT_HZ + 0.01, "lag %.2f m" % (craft.x - shown))
	check(Link.displayed_age() <= 2.0 / Tuning.SNAPSHOT_HZ + 0.01, "age %.2f s" % Link.displayed_age())
	check_eq(arrived.size(), 1, "command arrived")
	check(arrived[0]["at"] >= 2.0 - 0.0001, "command still took the full 2 s")


func test_live_uplink_view_is_unchanged() -> void:
	Link.send({"type": "jump"})
	_step(0.5)
	var flying := Link.in_flight_commands()
	check_eq(flying.size(), 1, "command in flight")
	check_near(flying[0]["remaining"], 1.5, 0.02, "remaining uses the full delay")
	check_near(Link.landing_distance(10.0), 10.0 * (2.0 + Tuning.FEED_DELAY), 0.0001, "landing_distance unchanged")


func test_live_radio_is_live_and_no_telemetry_is_in_flight() -> void:
	Link.set_craft(FakeCraft.new())
	Link.radio("run_start")
	_step(DT)
	check_eq(radio.size(), 1, "radio arrived")
	check_near(radio[0]["lateness"], 0.0, DT + 0.001, "not late")
	_step(1.0)
	for p in Link.packets_in_flight():
		check(p["what"] != "telemetry", "telemetry arrives at once, nothing to draw")


func test_a_delayed_feed_delays_radio_and_picture_by_feed_delay_not_by_delay() -> void:
	Tuning.FEED_DELAY = 0.5
	var craft := FakeCraft.new()
	Link.set_craft(craft)
	Link.radio("x")
	_step(0.45, craft, 10.0)
	check_eq(radio.size(), 0, "not before FEED_DELAY")
	_step(0.1, craft, 10.0)
	check_eq(radio.size(), 1, "after FEED_DELAY")
	_step(3.0, craft, 10.0)
	check_near(Link.displayed_age(), 0.55, 0.06, "picture age, with d = 2 s")


func test_a_mission_does_not_change_the_feed_delay() -> void:
	Tuning.FEED_DELAY = 0.3
	for id: String in ["launch", "landing", "run", "mining", "dig"]:
		var m := Mission.new()
		m.scene_file_path = "res://missions/%s/X.tscn" % id
		tree.root.add_child(m)
		check_near(Tuning.FEED_DELAY, 0.3, 0.0001, id)
		m.free()
