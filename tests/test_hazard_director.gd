extends "res://tests/TestCase.gd"
## HazardDirector (CONTRACTS §10): the warning-lead rule and strike order.

var director: HazardDirector
var struck: Array = []


func before() -> void:
	Link.auto_step = false
	Link.reset(5.0)
	struck = []
	director = HazardDirector.new()
	director.manual = true
	director.hazard_struck.connect(func(h: Dictionary) -> void: struck.append(h["id"]))
	tree.root.add_child(director)


func after() -> void:
	director.free()
	Link.reset(0.0)
	Link.auto_step = true


func _run(seconds: float) -> void:
	for i in roundi(seconds * 60.0):
		Link.advance(1.0 / 60.0)
		director.advance()


func test_short_lead_is_raised_to_delay_plus_feed_delay_plus_margin() -> void:
	var h := director.schedule({"type": "quake", "tiles": [], "lead": 1.0})
	check_near(h["strike_at"] - h["warned_at"], 5.0 + Tuning.FEED_DELAY + 2.0, 0.001, "lead at 5 s delay")


func test_long_lead_is_kept() -> void:
	var h := director.schedule({"type": "quake", "tiles": [], "lead": 30.0})
	check_near(h["strike_at"] - h["warned_at"], 30.0, 0.001, "lead")


func test_strikes_in_strike_order_whatever_the_schedule_order() -> void:
	var late := director.schedule({"type": "quake", "tiles": [], "lead": 20.0})
	var soon := director.schedule({"type": "debris", "tiles": [], "lead": 13.0})
	_run(14.0)
	check_eq(struck, [soon["id"]], "the sooner one struck first, the later one is still pending")
	_run(7.0)
	check_eq(struck, [soon["id"], late["id"]], "both, in order")


func test_nothing_strikes_before_its_time_and_clear_drops_pending() -> void:
	director.schedule({"type": "quake", "tiles": [], "lead": 12.0})
	_run(11.5)
	check(struck.is_empty(), "not yet")
	director.clear()
	_run(2.0)
	check(struck.is_empty(), "cleared")
	check(director.pending().is_empty(), "nothing pending")
