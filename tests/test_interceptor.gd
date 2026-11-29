extends "res://tests/TestCase.gd"
## CB-004 §2: the interceptor fired from Earth. It lands on its mark a fixed
## time after the key, the feed shows that FEED_DELAY later, and it reports
## what was inside the marked stretch of lane.

const Interceptor := preload("res://combat/Interceptor.gd")
const DT := 1.0 / 60.0

var it: Node
var where: Array = []
var landed: Array = []   # [hit_ids, Link.now]
var shown: Array = []    # [hit_ids, Link.now]


func before() -> void:
	Link.auto_step = false
	Link.reset(1.5)
	Tuning.FEED_DELAY = 0.0
	where = []
	landed = []
	shown = []
	it = Interceptor.new()
	it.auto_step = false
	it.half_m = 10.0
	it.aim = func(_lane: int) -> float: return 100.0
	it.targets = func() -> Array: return where
	it.landed.connect(func(_s: Dictionary, hits: Array) -> void: landed.append([hits, Link.now]))
	it.shown.connect(func(_s: Dictionary, hits: Array) -> void: shown.append([hits, Link.now]))
	tree.root.add_child(it)


func after() -> void:
	it.free()
	Tuning.FEED_DELAY = 0.0
	Link.reset(0.0)
	Link.auto_step = true


func _run(seconds: float) -> void:
	for i in ceili(seconds / DT):
		Link.advance(DT)
		it.advance()


func test_lands_after_the_lead_and_shows_feed_delay_later() -> void:
	for f: float in [0.0, Link.delay]:
		Tuning.FEED_DELAY = f
		it.missiles = 3
		landed.clear()
		shown.clear()
		var sent := Link.now
		check(it.strike(1), "fired")
		var s: Dictionary = it.pending()[0]
		check_near(s["lands_at"], sent + it.lead_s, 0.001, "lands_at")
		check_near(s["shown_at"], sent + it.lead_s + f, 0.001, "shown_at, f=%.1f" % f)
		check_eq([s["lane"], s["at"]], [1, 100.0])
		_run(it.lead_s + f + 0.5)
		check_eq(landed.size(), 1)
		check_eq(shown.size(), 1)
		if landed.is_empty() or shown.is_empty():
			continue
		check_near(landed[0][1], sent + it.lead_s, 2.0 * DT, "Mars")
		check_near(shown[0][1], sent + it.lead_s + f, 2.0 * DT, "feed, f=%.1f" % f)
		check(it.pending().is_empty(), "gone")


func test_reports_what_was_in_the_marked_stretch() -> void:
	where = [
		{"id": "pursuer", "lane": 2, "at": 91.0},
		{"id": "rover", "lane": 2, "at": 111.0},    # just past it
		{"id": "fake_1", "lane": 0, "at": 100.0},   # other lane
		{"id": "fake_2", "lane": 2, "at": 108.0},
	]
	it.strike(2)
	_run(it.lead_s + 0.2)
	check_eq(landed[0][0], ["pursuer", "fake_2"])


func test_the_targets_are_read_at_impact_not_at_firing() -> void:
	where = [{"id": "pursuer", "lane": 0, "at": 100.0}]
	it.strike(0)
	where = [{"id": "pursuer", "lane": 1, "at": 100.0}]
	_run(it.lead_s + 0.2)
	check_eq(landed[0][0], [])


func test_three_missiles_one_in_the_air() -> void:
	var fired: Array = []
	it.fired.connect(func(s: Dictionary) -> void: fired.append(s["id"]))
	check(it.strike(0))
	check(not it.strike(1), "one already in the air")
	check_eq(it.missiles, 2, "a refused key costs nothing")
	for i in 2:
		_run(it.lead_s + 0.2)
		check(it.strike(1))
	_run(it.lead_s + 0.2)
	check(not it.strike(1), "none left")
	check_eq(it.missiles, 0)
	check_eq(fired, [1, 2, 3])


func test_it_comes_from_earth_not_over_the_rover_uplink() -> void:
	Link.blackout(2.0)
	it.strike(0)
	check_eq(Link.in_flight_commands().size(), 0)
	Link.delay = 4.0
	_run(it.lead_s + 0.2)
	check_eq(landed.size(), 1, "on time whatever the link does")


func test_keys_one_to_three_mark_that_lane() -> void:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_3
	key.pressed = true
	it._unhandled_input(key)
	check_eq(it.pending()[0]["lane"], 2)
	_run(it.lead_s + 0.2)
	it.keys = false
	it._unhandled_input(key)
	check(it.pending().is_empty(), "keys off")


func test_the_view_counts_down_to_the_blast_the_feed_shows() -> void:
	Tuning.FEED_DELAY = 1.0
	var view := StrikeView.new(it, func(lane: int, at: float) -> Vector3: return Vector3(lane, 0, -at))
	tree.root.add_child(view)
	check_near(view.countdown(), -1.0)
	it.strike(1)
	check_near(view.countdown(), it.lead_s + 1.0, 0.001)
	check(view.inset_visible(), "launch inset up")
	_run(it.lead_s)
	check(view.countdown() > 0.0, "still counting: the feed is a second behind")
	_run(1.2)
	check_near(view.countdown(), -1.0)
	view.free()
	HUD.clear()
