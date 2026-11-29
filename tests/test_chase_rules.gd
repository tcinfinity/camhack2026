extends "res://tests/TestCase.gd"
## CB-004 §2: the chase finale's rules, with the interceptor's hit test.

const DT := 1.0 / 60.0
const Rules := preload("res://missions/chase/ChaseRules.gd")
const Interceptor := preload("res://combat/Interceptor.gd")
const LEAD := Tuning.CHASE_MISSILE_LEAD

var rules: Rules
var it: Interceptor
var landed: Array[Dictionary] = []   # resolve() results


func before() -> void:
	Link.auto_step = false
	Link.reset(Tuning.CHASE_DELAY)
	landed = []
	_start([])


func after() -> void:
	it.free()
	Link.reset(0.0)
	Link.auto_step = true


func _start(hazards: Array[Dictionary]) -> void:
	if it != null:
		it.free()
	rules = Rules.new(hazards)
	it = Interceptor.new()
	it.auto_step = false
	it.missiles = Tuning.CHASE_MISSILES
	it.half_m = Tuning.CHASE_BLAST_HALF_M
	it.lead_s = LEAD
	it.targets = rules.targets
	it.aim = func(_lane: int) -> float: return Rules.aim(rules.state(), LEAD)
	it.fired.connect(func(_s: Dictionary) -> void: rules.missile_fired())
	it.landed.connect(func(_s: Dictionary, ids: Array) -> void:
		landed.append(rules.resolve(ids, it.missiles)))
	tree.root.add_child(it)


func _run(seconds: float) -> Array:
	var events := []
	for i in roundi(seconds / DT):
		Link.advance(DT)
		events.append_array(rules.step(DT))
		it.advance()
	return events


func _types(events: Array) -> Array:
	return events.map(func(e: Dictionary) -> String: return e["type"])


## A missile on `lane`, `off` metres from the spot the Echo will be at.
func _strike(lane: int, off := 0.0) -> void:
	it.aim = func(_lane: int) -> float: return Rules.aim(rules.state(), LEAD) + off
	check(it.strike(lane), "no missile")


func test_the_missile_lands_after_its_lead_and_not_before() -> void:
	_strike(1)
	check(not it.strike(1), "two in the air")
	_run(LEAD - 0.1)
	check(landed.is_empty(), "landed early")
	_run(0.2)
	check_eq(landed.size(), 1, "landings")


func test_it_hits_only_a_pursuer_in_the_marked_lane_and_stretch() -> void:
	for case: Array in [[1, 0.0, true], [0, 0.0, false], [1, 40.0, false], [1, -40.0, false]]:
		landed.clear()
		_start([])
		_strike(case[0], case[1])
		_run(LEAD + 0.1)
		check_eq(landed[0]["pursuer_hit"], case[2], "lane %d off %.0f" % [case[0], case[1]])


func test_the_pursuer_follows_the_rovers_tracks_late() -> void:
	rules.apply({"type": "lane_left"})
	_run(Tuning.CHASE_FOLLOW_LAG_S - 0.2)
	check_eq(rules.pursuer_lane, 1, "followed too soon")
	_run(0.5)
	check_eq(rules.pursuer_lane, 0, "never followed")


func test_steering_out_just_before_the_blast_hits_it_and_saves_the_rover() -> void:
	# [seconds before landing the rover leaves, pursuer hit, rover hit]
	for case: Array in [[0.6, true, false], [2.5, false, false], [0.0, true, true]]:
		landed.clear()
		_start([])
		_strike(1)
		_run(LEAD - case[0] - 0.05)
		if case[0] > 0.0:
			rules.apply({"type": "lane_left"})
		_run(case[0] + 0.1)
		check_eq(landed[0]["pursuer_hit"], case[1], "pursuer, leaving %.1f s early" % case[0])
		check_eq(landed[0]["rover_hit"], case[2], "rover, leaving %.1f s early" % case[0])
		check_eq(rules.rover.hull, Tuning.HULL_MAX - (1 if case[2] else 0), "hull")


func test_two_real_hits_destroy_it_and_the_first_makes_it_project_copies() -> void:
	check(rules.fake_lanes().is_empty(), "copies before any hit")
	_strike(1)
	_run(LEAD + 0.1)
	check_eq(rules.outcome, "", "one hit was enough")
	check_eq(rules.fake_lanes(), [0, 2] as Array[int], "copies")
	_strike(0)                       # on a copy
	_run(LEAD + 0.1)
	check(landed[1]["fake_hit"] and not landed[1]["pursuer_hit"], "a copy counted")
	_strike(1)
	_run(LEAD + 0.1)
	check_eq(rules.outcome, "destroyed")
	check(rules.fake_lanes().is_empty(), "copies outlive it")


func test_a_miss_lets_it_close_in() -> void:
	_strike(0)
	_run(LEAD + DT)
	check(rules.gap < Tuning.CHASE_GAP_M - Tuning.CHASE_MISS_CLOSE_M * 0.8, "gap %.1f" % rules.gap)


func test_after_the_last_missile_misses_the_rover_is_caught_not_before() -> void:
	var events := []
	for i in Tuning.CHASE_MISSILES:
		check_eq(rules.outcome, "", "over before missile %d" % i)
		_strike(0)
		events.append_array(_run(LEAD + 0.1))
	check(not it.strike(0), "a fourth missile")
	events.append_array(_run(5.0))
	check_eq(rules.outcome, "caught")
	check(_types(events).has("ram"), "never rammed")
	check_eq(_types(events).count("over"), 1, "over")
	check(not rules.rover.dead(), "wrecked")


func test_a_rock_slows_it_and_lets_the_pursuer_close_a_crack_can_be_jumped() -> void:
	for type: String in ["rock", "crack"]:
		_start([{"type": type, "lane": 1, "at": 10.0}])
		check(_types(_run(1.0)).has(type), "no %s hit" % type)
		check(rules.gap < Tuning.CHASE_GAP_M - Tuning.CHASE_HAZARD_CLOSE_M * 0.8, "gap")
		check_eq(rules.rover.hull, Tuning.HULL_MAX - 1, "hull")
		_start([{"type": type, "lane": 1, "at": 10.0}])
		_run(0.55)
		rules.apply({"type": "jump"})
		check_eq(_types(_run(0.6)).has(type), type == "rock", "jumping a %s" % type)


func test_being_caught_does_not_end_the_run_while_missiles_remain() -> void:
	var hazards: Array[Dictionary] = []
	for i in 10:
		hazards.append({"type": "rock", "lane": 1, "at": 10.0 + i * 8.0})
	_start(hazards)
	check(_types(_run(8.0)).has("ram"), "never rammed")
	check_eq(rules.outcome, "")
	check_eq(rules.rover.hull, 1, "hull floor")


func test_time_runs_out_but_not_with_a_missile_in_the_air() -> void:
	_run(Tuning.CHASE_SECONDS - 2.0)
	_strike(0)
	_run(4.0)
	check_eq(rules.outcome, "", "ended under a missile")
	_run(LEAD)
	check_eq(rules.outcome, "escaped")
