extends "res://tests/TestCase.gd"
## CB-003: per-command delay modes and the IN SYNC delay override
## (CONTRACTS §14.2).

const DT := 1.0 / 60.0
const D := 2.0

var arrived: Array = []   # [type, Link.now]


func before() -> void:
	Link.auto_step = false
	Link.reset(D)
	arrived = []
	Link.command_arrived.connect(_on_arrived)


func after() -> void:
	Link.command_arrived.disconnect(_on_arrived)
	Link.reset(0.0)
	Link.auto_step = true


func _on_arrived(cmd: Dictionary) -> void:
	arrived.append([cmd["type"], Link.now])


func _step(seconds: float) -> void:
	for i in roundi(seconds / DT):
		Link.advance(DT)


func _types() -> Array:
	return arrived.map(func(a: Array) -> String: return a[0])


func test_each_mode_has_its_own_transit_time() -> void:
	var want := {"link": D, "relay": Tuning.RELAY_DELAY_MULT * D, "earth": Tuning.EARTH_MISSILE_DELAY * D,
		"tachyon": Tuning.TACHYON_DELAY, "none": 0.0}
	for mode: String in want:
		check_near(Link.transit_time(mode), want[mode], 0.0001, mode)
		Link.reset(D)
		arrived.clear()
		Link.send({"type": mode}, mode)
		_step(want[mode] + 2.0 * DT)
		check_eq(_types(), [mode], "%s arrives" % mode)
		if not arrived.is_empty():
			check_near(arrived[0][1], want[mode], 1.5 * DT, "%s arrival time" % mode)


func test_faster_modes_overtake_and_lists_stay_ordered() -> void:
	Link.send({"type": "missile"}, "earth")
	Link.send({"type": "jump"})
	Link.send({"type": "lance"}, "tachyon")
	var flying := Link.in_flight_commands().map(func(e: Dictionary) -> String: return e["cmd"]["type"])
	check_eq(flying, ["lance", "jump", "missile"], "soonest first")
	var states := Link.command_states().map(func(e: Dictionary) -> String: return e["cmd"]["type"])
	check_eq(states, ["missile", "jump", "lance"], "oldest first")
	_step(Tuning.EARTH_MISSILE_DELAY * D + 0.1)
	check_eq(_types(), ["lance", "jump", "missile"], "arrival order")


func test_commands_of_one_mode_never_overtake_each_other() -> void:
	Link.send({"type": "first"}, "earth")
	Link.delay = 0.1
	Link.send({"type": "second"}, "earth")
	Link.send({"type": "other"})
	_step(Tuning.EARTH_MISSILE_DELAY * D + 0.1)
	check_eq(_types(), ["other", "first", "second"])


func test_blackout_holds_every_mode() -> void:
	Link.send({"type": "lance"}, "tachyon")
	Link.blackout(1.0)
	_step(0.9)
	check_eq(_types(), [], "held")
	_step(0.4)
	check_eq(_types(), ["lance"])


func test_delay_override_holds_then_releases() -> void:
	var changes: Array = []
	var record := func(d: float) -> void: changes.append(d)
	Link.delay_changed.connect(record)
	Link.set_delay_override(0.0, 3.0)
	check_near(Link.delay, 0.0, 0.0001, "in sync")
	check_near(Link.base_delay, D, 0.0001, "base untouched")
	Link.send({"type": "jump"})
	_step(2.0 * DT)
	check_eq(_types(), ["jump"], "sent live")
	Link.delay = 1.5  # a mission changing the base waits underneath
	check_near(Link.delay, 0.0, 0.0001)
	_step(3.1)
	check_near(Link.delay, 1.5, 0.0001, "released")
	check_eq(changes, [0.0, 1.5])
	Link.delay_changed.disconnect(record)


func test_reset_clears_the_override() -> void:
	Link.set_delay_override(0.0, 20.0)
	Link.reset(D)
	check_near(Link.delay, D, 0.0001)
	_step(0.1)
	check_near(Link.delay, D, 0.0001)


func test_an_override_of_no_length_does_nothing() -> void:
	Link.set_delay_override(0.0, 0.0)
	check_near(Link.delay, D, 0.0001)
