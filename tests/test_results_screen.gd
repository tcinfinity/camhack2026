extends "res://tests/TestCase.gd"
## CB-002 §2.3 results screen: banked regolith is sieved, shown and earned once.

var _screen: ResultsScreen
var _dones := [0]
var _economy := {}


func before() -> void:
	_economy = Economy.to_dict()
	Economy.reset()
	_dones = [0]


func after() -> void:
	_screen.free()
	Economy.from_dict(_economy)


func _open(banked: int, reason := "returned", lost := 0, tier := 0) -> void:
	_screen = load("res://scenes/Results.tscn").instantiate()
	_screen.result = {"reason": reason, "site_id": "deep_canyon", "kind": "prospect",
			"distance": 820.0, "banked": banked, "lost": lost}
	_screen.refinery_tier = tier
	_screen.done.connect(func() -> void: _dones[0] += 1)
	tree.root.add_child(_screen)


func _shown_text() -> String:
	var parts := PackedStringArray()
	for l: Label in _screen.find_children("*", "Label", true, false):
		if l.is_visible_in_tree():
			parts.append(l.text)
	return "\n".join(parts)


func test_banked_regolith_is_sieved_and_earned_once() -> void:
	_open(20)
	_screen.advance(60.0)
	_screen.proceed()
	_screen.proceed()
	check_eq(Economy.inventory(), {"iron": 12, "ice": 4, "lumenite": 3, "rare": 0}, "deep canyon yields")
	check_eq(_dones[0], 1, "done once")


func test_the_refinery_tier_raises_the_yield() -> void:
	_open(20, "returned", 0, 1)
	check_eq(Economy.amount("iron"), 15, "12 x 1.25")


func test_sieve_then_separator_then_the_breakdown() -> void:
	_open(20, "destroyed")
	check_eq(_screen.stage(), "sieve", "first")
	check(_screen.button("continue").text.begins_with("SKIP"), "the button skips while it works")
	_screen.advance(Tuning.RESULTS_SIEVE_S + 0.01)
	check_eq(_screen.stage(), "separate", "second")
	_screen.advance(Tuning.RESULTS_SEPARATE_S)
	check_eq(_screen.stage(), "yield", "then the breakdown")
	var text := _shown_text()
	for part: String in ["Iron", "+12", "Ice", "+4", "Lumenite", "+3", "Rare ore", "+0", "20 units banked"]:
		check(part in text, "%s in %s" % [part, text])
	check(_screen.button("continue").text.begins_with("CONTINUE"), "now it continues")
	check_eq(_dones[0], 0, "nothing until the player says")


func test_the_button_skips_the_animation_first_then_continues() -> void:
	_open(20, "destroyed")
	_screen.button("continue").pressed.emit()
	check_eq(_screen.stage(), "yield", "skipped to the breakdown")
	check_eq(_dones[0], 0, "still here")
	_screen.button("continue").pressed.emit()
	check_eq(_dones[0], 1, "done")


func test_a_lost_rover_says_what_was_lost() -> void:
	_open(0, "destroyed", 7)
	_screen.advance(60.0)
	var text := _shown_text()
	for part: String in ["Rover destroyed", "7 unbanked units lost", "Nothing was banked"]:
		check(part in text, "%s in %s" % [part, text])
	check_eq(Economy.amount("iron"), 0, "nothing earned")


func test_a_skipped_mission_has_an_empty_result() -> void:
	_screen = load("res://scenes/Results.tscn").instantiate()
	_screen.result = {"skipped": true}
	tree.root.add_child(_screen)
	_screen.advance(60.0)
	check("Nothing was banked" in _shown_text(), "no errors, nothing earned")
