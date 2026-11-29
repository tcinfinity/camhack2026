extends "res://tests/TestCase.gd"
## The "Back safe" page: tip, pour, settle, then the rover turns on a turntable.

var _screen: ResultsScreen
var _dones := [0]
var _economy := {}


func before() -> void:
	SaveGame.new_game()
	_economy = Economy.to_dict()
	_dones = [0]


func after() -> void:
	if _screen != null:
		_screen.free()
	SaveGame.new_game()
	Economy.from_dict(_economy)


func _open(banked: int, reason := "returned") -> void:
	_screen = load("res://scenes/Results.tscn").instantiate()
	_screen.result = {"reason": reason, "site_id": "deep_canyon", "kind": "prospect", "banked": banked}
	_screen.done.connect(func() -> void: _dones[0] += 1)
	tree.root.add_child(_screen)
	_screen.set_process(false)  # the test is the clock


func _play(seconds: float) -> void:
	for i in ceili(seconds / 0.05):
		_screen.advance(0.05)


func _shown() -> Dictionary:
	return _screen.sequence.shown(_screen.time())


func test_it_tips_pours_settles_then_turns() -> void:
	_open(20)
	var seen: Array[String] = [_screen.stage()]
	for i in 120:
		_screen.advance(0.05)
		if seen[-1] != _screen.stage():
			seen.append(_screen.stage())
	check_eq(seen, ["tip", "pour", "settle", "turn"] as Array[String], "order")
	check(Tuning.BANKED_TIP_S + Tuning.BANKED_POUR_S + Tuning.BANKED_SETTLE_S
			+ Tuning.BANKED_AUTO_CONTINUE_S <= 6.5, "about 6 s in the demo")


func test_counters_tick_up_to_exactly_what_was_earned() -> void:
	_open(20)
	check_eq(_shown(), {"iron": 0, "ice": 0, "lumenite": 0, "rare": 0}, "empty")
	_play(Tuning.BANKED_TIP_S + Tuning.BANKED_POUR_S * 0.6)
	var mid: int = _shown()["iron"]
	check(mid > 0 and mid < 12, "part way: %d" % mid)
	_play(Tuning.BANKED_POUR_S)
	check_eq(_shown(), Economy.inventory(), "the store's numbers")
	check(_screen.dings >= 5, "a ding per tick: %d" % _screen.dings)
	check_eq(_screen.chimes, 1, "one final chime")


func test_beads_follow_the_amounts_and_are_capped() -> void:
	var few := BankedSequence.new({"iron": 6, "ice": 2, "lumenite": 0, "rare": 0})
	var many := BankedSequence.new({"iron": 600, "ice": 200, "lumenite": 150, "rare": 1})
	check(few.beads.size() < many.beads.size(), "more banked, more beads")
	check(many.beads.size() <= Tuning.BANKED_BEADS_MAX, "capped: %d" % many.beads.size())
	var per := {}
	for b: Dictionary in many.beads:
		per[b["resource"]] = int(per.get(b["resource"], 0)) + 1
	check(per["iron"] > per["ice"] and per.get("rare", 0) > 0, "in proportion: %s" % per)
	check(not few.beads.any(func(b: Dictionary) -> bool: return b["resource"] == "rare"), "none of none")


func test_space_skips_to_the_end_then_continues() -> void:
	_open(20)
	_screen.button("continue").pressed.emit()
	check_eq(_screen.stage(), "turn", "skipped")
	check_eq(_shown(), Economy.inventory(), "totals up")
	check_eq(_dones[0], 0, "still here")
	_screen.button("continue").pressed.emit()
	check_eq(_dones[0], 1, "done")


func test_the_rover_shown_is_the_one_that_was_used() -> void:
	Loadout.set_chassis("hauler")
	Loadout.toggle_module("shield")
	_open(20)
	check_eq(_screen.scene.chassis, "hauler", "chassis")
	check(_screen.scene.rover.has_node("shield"), "fitted module shown")
	check(not _screen.scene.rover.has_node("sensors"), "not an unfitted one")


func test_a_lost_rover_keeps_the_sieve_page() -> void:
	_open(0, "destroyed")
	check_eq(_screen.stage(), "sieve", "as before")
	check(_screen.scene == null, "no turntable")


func _words() -> String:
	return " ".join(_screen.find_children("*", "Label", true, false).map(
			func(l: Label) -> String: return l.text))


func test_what_a_return_left_behind_is_said() -> void:
	_screen = load("res://scenes/Results.tscn").instantiate()
	_screen.result = {"reason": "returned", "site_id": "deep_canyon", "banked": 9, "lost": 4}
	tree.root.add_child(_screen)
	check("4 unbanked units left behind" in _words(), _words())


func test_a_recovered_flat_rover_is_not_said_to_be_gone() -> void:
	_screen = load("res://scenes/Results.tscn").instantiate()
	_screen.result = {"reason": "battery", "site_id": "deep_canyon", "banked": 9, "lost": 4,
			"craft_lost": false}
	tree.root.add_child(_screen)
	check("4 unbanked units lost" in _words(), "the cargo: %s" % _words())
	check("chassis are gone" not in _words(), "but not the craft")
	check("Rover recovered" in _words(), "and it says so")
