extends "res://tests/TestCase.gd"
## Link contract tests (§2). Worker A extends these in M1.

const DT := 1.0 / 60.0


class FakeCraft:
	var x := 0.0
	func get_true_state() -> Dictionary:
		return {"position": Vector3(x, 0, 0), "lane": 1}


var arrived: Array = []


func before() -> void:
	Link.auto_step = false
	Link.reset(2.0)
	arrived = []
	Link.command_arrived.connect(_on_arrived)


func after() -> void:
	Link.command_arrived.disconnect(_on_arrived)
	Link.reset(0.0)
	Link.auto_step = true


func _on_arrived(cmd: Dictionary) -> void:
	arrived.append({"cmd": cmd, "at": Link.now})


func _step(seconds: float, craft: FakeCraft = null, speed := 0.0) -> void:
	var n := int(round(seconds / DT))
	for i in n:
		if craft != null:
			craft.x += speed * DT
		Link.advance(DT)


func test_command_arrives_no_earlier_than_delay() -> void:
	Link.send({"type": "jump"})
	_step(1.95)
	check_eq(arrived.size(), 0, "arrived early")
	_step(0.1)
	check_eq(arrived.size(), 1, "arrived after delay")
	check(arrived[0]["at"] >= 2.0 - 0.0001, "arrival time >= delay")


func test_delivery_order_is_preserved() -> void:
	Link.send({"type": "a"})
	_step(0.5)
	Link.delay = 0.5  # the second command would overtake without ordering
	Link.send({"type": "b"})
	_step(3.0)
	check_eq(arrived.size(), 2, "both arrived")
	check_eq(arrived[0]["cmd"]["type"], "a", "first")
	check_eq(arrived[1]["cmd"]["type"], "b", "second")


func test_displayed_state_is_delayed_and_interpolated() -> void:
	var craft := FakeCraft.new()
	Link.set_craft(craft)
	check(Link.displayed_state().is_empty(), "nothing displayed before first arrival")
	_step(6.0, craft, 10.0)
	var shown: Dictionary = Link.displayed_state()
	var lag: float = craft.x - shown["position"].x
	# 2 s delay at 10 m/s = 20 m behind, plus up to two snapshot intervals of buffering.
	check(lag >= 20.0 - 0.01 and lag <= 22.5, "lag %f not in [20, 22.5]" % lag)
	var before_x: float = shown["position"].x
	_step(DT * 2.0, craft, 10.0)
	var moved: float = Link.displayed_state()["position"].x - before_x
	check(moved > 0.0 and moved < 1.0, "moves smoothly between snapshots, moved %f" % moved)
	check_eq(shown["lane"], 1, "non-numeric values pass through")


func test_blackout_holds_then_releases() -> void:
	Link.send({"type": "jump"})
	_step(1.0)
	Link.blackout(5.0)
	check(Link.is_blackout(), "blackout active")
	_step(4.9)
	check_eq(arrived.size(), 0, "held during blackout")
	_step(0.2)
	check(not Link.is_blackout(), "blackout over")
	check_eq(arrived.size(), 0, "still needs the rest of its transit")
	_step(1.0)
	check_eq(arrived.size(), 1, "released after blackout")
	check(arrived[0]["at"] >= 7.0 - 0.0001, "arrived at delay + blackout")


func test_landing_distance() -> void:
	check_near(Link.landing_distance(10.0), 40.0, 0.0001, "2 * v * delay")
