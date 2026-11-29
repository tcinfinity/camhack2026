extends "res://tests/TestCase.gd"
## CB-005 step 8: the orbital interceptor and the laser array, called down on a
## stretch of lane. Like the chase interceptor, a call lands a fixed lead after
## the key, the feed shows it FEED_DELAY later, and the rover's link has no say.

const DT := 1.0 / 60.0
const INTERCEPTOR := "orbital_interceptor"
const LASER := "laser_array"

var arsenal: EarthArsenal
var landed: Array = []   # [strike, Link.now]
var shown: Array = []    # [strike, Link.now]
var _story := {}


func before() -> void:
	_story = GameState.story.duplicate()
	GameState.story = {}
	Link.auto_step = false
	Link.reset(1.5)
	Tuning.FEED_DELAY = 0.0
	for id in EarthArsenal.IDS:
		EarthArsenal.grant(id)
	landed = []
	shown = []
	_build()


func after() -> void:
	arsenal.free()
	GameState.story = _story
	Tuning.FEED_DELAY = 0.0
	Link.reset(0.0)
	Link.auto_step = true


func _build() -> void:
	arsenal = EarthArsenal.new()
	arsenal.auto_step = false
	arsenal.landed.connect(func(s: Dictionary) -> void: landed.append([s, Link.now]))
	arsenal.shown.connect(func(s: Dictionary) -> void: shown.append([s, Link.now]))
	tree.root.add_child(arsenal)


func _run(seconds: float) -> void:
	for i in ceili(seconds / DT):
		Link.advance(DT)
		arsenal.advance()


func _lead(id: String) -> float:
	return arsenal.info(id)["lead_s"]


func test_lands_after_its_lead_and_shows_feed_delay_later() -> void:
	for f: float in [0.0, Link.delay]:
		Tuning.FEED_DELAY = f
		for id: String in EarthArsenal.IDS:
			arsenal.free()
			_build()
			landed.clear()
			shown.clear()
			var sent := Link.now
			check(arsenal.fire(id, 2, 80.0), "%s fired" % id)
			var s: Dictionary = arsenal.pending()[0]
			check_eq([s["weapon"], s["lane"], s["at"]], [id, 2, 80.0])
			check_near(s["lands_at"], sent + _lead(id), 0.001, "lands_at")
			check_near(s["shown_at"], sent + _lead(id) + f, 0.001, "shown_at, f=%.1f" % f)
			check_eq(s["half_m"], arsenal.info(id)["half_m"], "half_m")
			_run(_lead(id) + f + 0.5)
			check_eq([landed.size(), shown.size()], [1, 1], "%s once each, f=%.1f" % [id, f])
			if landed.size() == 1 and shown.size() == 1:
				check_near(landed[0][1], sent + _lead(id), 2.0 * DT, "Mars")
				check_near(shown[0][1], sent + _lead(id) + f, 2.0 * DT, "feed, f=%.1f" % f)
			check(arsenal.pending().is_empty(), "gone")


func test_quicker_than_the_chase_interceptor_and_the_laser_charges_first() -> void:
	check(_lead(INTERCEPTOR) < Tuning.CHASE_MISSILE_LEAD, "shorter lead than #171")
	check(_lead(LASER) > _lead(INTERCEPTOR), "the laser has to charge")
	arsenal.fire(LASER, 0, 50.0)
	check(arsenal.pending()[0]["sweep_s"] > 0.0, "the beam sweeps")


func test_the_rover_uplink_does_not_move_it() -> void:
	Link.blackout(2.0)
	arsenal.fire(INTERCEPTOR, 0, 50.0)
	check_eq(Link.in_flight_commands().size(), 0)
	Link.delay = 4.0
	_run(_lead(INTERCEPTOR) + 0.2)
	check_eq(landed.size(), 1, "on time whatever the link does")


func test_nothing_from_earth_until_it_is_delivered() -> void:
	GameState.story = {}
	for id: String in EarthArsenal.IDS:
		check_eq(EarthArsenal.owned(id), 0)
		check_eq(arsenal.can_fire(id), {"ok": false, "reason": "NOT BUILT"})
		check(not arsenal.fire(id, 1, 10.0))
	StoryDirector.set_flag(INTERCEPTOR)  # what a delivery sets
	check_eq(EarthArsenal.owned(INTERCEPTOR), 1)
	check(arsenal.can_fire(INTERCEPTOR)["ok"])
	check_eq(arsenal.can_fire("death_star")["reason"], "UNKNOWN")


func test_one_call_of_a_kind_in_the_air() -> void:
	check(arsenal.fire(INTERCEPTOR, 0, 50.0))
	check_eq(arsenal.can_fire(INTERCEPTOR)["reason"], "IN FLIGHT")
	check(arsenal.fire(LASER, 1, 50.0), "the other platform is free")
	check_eq(arsenal.pending().size(), 2)


func test_interceptor_charges_run_out_and_one_returns_per_orbit() -> void:
	var full: int = arsenal.info(INTERCEPTOR)["ammo"]
	check_eq(full, 3)
	var orbit: float = EarthArsenal.data(INTERCEPTOR)["orbit_s"]
	var first := Link.now
	for i in full:
		check(arsenal.fire(INTERCEPTOR, 0, 50.0), "charge %d" % i)
		_run(EarthArsenal.data(INTERCEPTOR)["cooldown"] + 0.1)
	check_eq(arsenal.can_fire(INTERCEPTOR)["reason"], "NO CHARGE")
	check_near(arsenal.info(INTERCEPTOR)["cooldown_left"], first + orbit - Link.now, 0.05)
	_run(first + orbit - Link.now + 0.1)
	check_eq(arsenal.info(INTERCEPTOR)["ammo"], 1, "one per orbit")
	_run(orbit * full)
	check_eq(arsenal.info(INTERCEPTOR)["ammo"], full, "never more than a full rack")


func test_the_laser_has_no_ammo_and_a_long_cooldown() -> void:
	check_eq(arsenal.info(LASER)["ammo"], -1)
	var cooldown: float = EarthArsenal.data(LASER)["cooldown"]
	check(cooldown >= 30.0, "long")
	arsenal.fire(LASER, 1, 50.0)
	_run(_lead(LASER) + 0.2)
	check_eq(arsenal.can_fire(LASER)["reason"], "COOLING")
	_run(cooldown - _lead(LASER))
	check(arsenal.can_fire(LASER)["ok"], "ready again")


func test_a_new_fight_starts_full() -> void:
	arsenal.fire(INTERCEPTOR, 0, 50.0)
	arsenal.fire(LASER, 0, 50.0)
	arsenal.free()
	_build()
	check_eq(arsenal.info(INTERCEPTOR)["ammo"], 3)
	check_eq(arsenal.info(LASER)["cooldown_left"], 0.0)
	check(arsenal.pending().is_empty())
