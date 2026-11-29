extends "res://tests/TestCase.gd"
## The "encounter" chase's rules: stop, look, charge, turn round, flee.

const DT := 1.0 / 60.0
const Rules := preload("res://missions/chase/ChaseEncounterRules.gd")


func _run(rules: Rules, seconds: float) -> Array:
	var types := []
	for i in roundi(seconds / DT):
		types.append_array(rules.step(DT).map(func(e: Dictionary) -> String: return e["type"]))
	return types


## Steps until `phase`; returns the seconds it took.
func _until(rules: Rules, phase: String) -> float:
	var t := 0.0
	while rules.phase != phase and t < 30.0:
		rules.step(DT)
		t += DT
	check_eq(rules.phase, phase)
	return t


func _road(at: float, type := "rock", lane := 1) -> Array[Dictionary]:
	return [{"type": type, "lane": lane, "at": at}]


func test_it_stops_looks_charges_and_reverses_in_that_order() -> void:
	var rules := Rules.new()
	check_eq(_run(rules, 12.0), ["stop", "look", "charge", "chase"])


func test_it_walks_up_from_ahead_and_the_rover_comes_to_a_stop_short_of_it() -> void:
	var rules := Rules.new()
	_run(rules, DT)
	check(rules.ahead > 75.0, "appears far ahead, %.0f" % rules.ahead)
	_until(rules, "look")
	var at := rules.rover.distance
	check_eq(rules.rover.speed, 0.0, "stopped")
	var ahead := rules.ahead
	check(ahead > 18.0 and ahead < 30.0, "near, with room left to charge: %.0f" % ahead)
	_run(rules, 1.0)
	check_eq(rules.rover.distance, at, "stays stopped")
	check(rules.ahead < ahead, "it keeps walking")


func test_the_drive_is_held_from_the_stop_until_the_rover_reverses() -> void:
	var rules := Rules.new()
	rules.apply({"type": "lane_left"})
	_run(rules, 1.0)
	check_eq(rules.rover.lane, 0, "drives normally on the approach")
	for phase: String in ["stop", "look", "charge"]:
		_until(rules, phase)
		rules.apply({"type": "lane_right"})
		rules.apply({"type": "speed_up"})
		check_eq(rules.rover.lane, 0, "held in %s" % phase)
		check_eq(rules.rover.speed_step, Tuning.RUN_START_STEP, "speed held")
	_until(rules, "chase")
	rules.apply({"type": "lane_right"})
	check_eq(rules.rover.lane, 1, "drives again once turned")


func test_the_chase_starts_with_it_behind_and_it_gains_the_whole_time() -> void:
	var rules := Rules.new()
	var intro := _until(rules, "chase")
	check(intro > 8.0 and intro < 11.0, "intro %.1f s" % intro)
	check_eq(rules.time, 0.0, "the chase clock starts here")
	check_eq(rules.state()["gap"], Tuning.CHASE_ENC_GAP_M)
	var last := rules.gap
	for i in 3:
		_run(rules, 5.0)
		check(rules.gap < last - 1.5, "gaining: %.1f after %.0f s" % [rules.gap, rules.time])
		last = rules.gap
	_run(rules, 15.0)
	check_eq(rules.gap, Tuning.CHASE_MIN_GAP_M, "no closer by creeping")


func test_top_speed_wins_the_gap_back_and_slowing_loses_it_faster() -> void:
	var rules := Rules.new()
	_until(rules, "chase")
	_run(rules, 10.0)
	var gap := rules.gap
	rules.apply({"type": "speed_up"})
	_run(rules, 2.0)
	check(rules.gap > gap + 1.5 and rules.closing < 0.0, "dropping back: %.1f" % rules.gap)
	_run(rules, 10.0)
	check_eq(rules.gap, Tuning.CHASE_ENC_GAP_M, "no further than it started")
	rules.apply({"type": "slow_down"})
	rules.apply({"type": "slow_down"})
	_run(rules, 5.0)
	check(rules.gap < Tuning.CHASE_ENC_GAP_M - 3.0, "slowed: %.1f" % rules.gap)


func test_it_cannot_catch_the_rover_while_missiles_remain_and_can_after() -> void:
	var hazards: Array[Dictionary] = []
	for i in 8:
		hazards.append_array(_road(20.0 + i * 8.0))
	var rules := Rules.new(hazards)
	_until(rules, "chase")
	check(not _run(rules, 10.0).has("ram"), "rammed")
	check(rules.gap >= Tuning.CHASE_ENC_FLOOR_M, "gap %.1f" % rules.gap)
	rules.missile_fired()
	rules.resolve([], 0)            # the last one misses
	_run(rules, 8.0)
	check_eq(rules.outcome, "caught")


func test_the_hazards_are_ahead_after_the_turn_with_time_to_act() -> void:
	var rules := Rules.new(_road(55.0))
	_until(rules, "chase")
	var to_go: float = rules.hazards[0]["at"] - rules.rover.distance
	# CB-003 fairness at the slowest feed (f = d), cruising, after the 0.6 s fade.
	check(to_go / Tuning.RUN_SPEEDS[Tuning.RUN_START_STEP] > Tuning.CHASE_DELAY * 2.0 + 1.5 + 0.6,
		"%.0f m" % to_go)
	check(_run(rules, 6.0).has("rock"), "driven into")


func test_it_escapes_after_its_own_length_of_chase() -> void:
	var rules := Rules.new()
	_until(rules, "chase")
	_run(rules, Tuning.CHASE_ENC_SECONDS - 1.0)
	check_eq(rules.outcome, "")
	_run(rules, 2.0)
	check_eq(rules.outcome, "escaped")
