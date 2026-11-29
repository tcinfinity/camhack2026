extends "res://tests/TestCase.gd"
## The "encounter" chase's rules: stop, look, charge, then the chase in reverse.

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
	check_eq(_run(rules, 10.0), ["stop", "look", "charge", "chase"])


func test_it_walks_up_from_ahead_and_the_rover_comes_to_a_stop_short_of_it() -> void:
	var rules := Rules.new()
	_run(rules, DT)
	check(rules.ahead > 80.0, "appears far ahead, %.0f" % rules.ahead)
	_until(rules, "look")
	var at := rules.rover.distance
	check_eq(rules.rover.speed, 0.0, "stopped")
	var ahead := rules.ahead
	check(ahead > Tuning.CHASE_GAP_M * 2.0, "room left to charge, %.0f" % ahead)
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
		check_eq(rules.rover.lane, 0, "held in %s" % phase)
	_until(rules, "chase")
	rules.apply({"type": "lane_right"})
	check_eq(rules.rover.lane, 1, "drives again in reverse")


func test_the_chase_starts_with_the_echo_at_its_usual_gap_up_the_road() -> void:
	var rules := Rules.new()
	var intro := _until(rules, "chase")
	check(intro > 7.0 and intro < 10.0, "intro %.1f s" % intro)
	check_eq(rules.time, 0.0, "the chase clock starts here")
	var s := rules.state()
	check_eq(s["gap"], Tuning.CHASE_GAP_M)
	check_eq(Rules.road_m(rules.pursuer_distance(), rules.pivot), rules.pivot + Tuning.CHASE_GAP_M)


func test_reversing_goes_back_down_the_road_into_the_hazards() -> void:
	var rules := Rules.new(_road(40.0))
	_until(rules, "chase")
	var types := _run(rules, 5.0)
	check(types.has("rock"), "hit the rock behind")
	check(Rules.road_m(rules.rover.distance, rules.pivot) < rules.pivot - 20.0, "went back")
	check(Rules.road_m(rules.rover.distance, rules.pivot) > 0.0)


func test_it_escapes_after_its_own_length_of_chase() -> void:
	var rules := Rules.new()
	_until(rules, "chase")
	_run(rules, Tuning.CHASE_ENC_SECONDS - 1.0)
	check_eq(rules.outcome, "")
	_run(rules, 2.0)
	check_eq(rules.outcome, "escaped")


func test_every_hazard_is_warned_of_d_plus_f_plus_a_second_and_a_half_ahead() -> void:
	var old := Tuning.FEED_DELAY
	for f: float in [0.0, Tuning.CHASE_DELAY]:
		Tuning.FEED_DELAY = f
		var rules := Rules.new(_road(55.0))
		_until(rules, "chase")
		var states: Array[Dictionary] = []
		var warned := -1.0
		var hit := -1.0
		var t := 0.0
		while hit < 0.0 and t < 15.0:
			t += DT
			if rules.step(DT).any(func(e: Dictionary) -> bool: return e["type"] == "rock"):
				hit = t
			states.append(rules.state())
			var late := states.size() - 1 - roundi(f / DT)   # what Earth sees now
			if warned < 0.0 and late >= 0 \
					and not Rules.warnings(rules.hazards, states[late], Tuning.CHASE_DELAY).is_empty():
				warned = t
		check(warned > 0.0 and hit > 0.0, "warned and hit, f %.1f" % f)
		# Seen on the feed, the hit comes f after Mars.
		check(hit + f - warned >= Tuning.CHASE_DELAY + f + 1.5,
			"%.2f s of warning, f %.1f" % [hit + f - warned, f])
	Tuning.FEED_DELAY = old


func test_no_warnings_before_the_chase() -> void:
	var rules := Rules.new(_road(5.0))
	check(Rules.warnings(_road(rules.rover.distance + 5.0), rules.state(), 1.0).is_empty())
