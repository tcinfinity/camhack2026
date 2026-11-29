extends "res://tests/TestCase.gd"
## CB-002 §2.3 results screen: banked regolith is sieved and earned once.
## The pages themselves: test_banked_page.gd and test_lost_page.gd.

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
	check_eq(Economy.inventory(), 
			{"iron": 20, "ice": 0, "lumenite": 0, "vantrium": 0, "areite": 0, "solite": 0}, "deep canyon yields")
	check_eq(_dones[0], 1, "done once")


func test_the_refinery_tier_raises_the_yield() -> void:
	_open(20, "returned", 0, 1)
	check_eq(Economy.amount("iron"), 25, "20 x 1.25")


func test_a_skipped_mission_has_an_empty_result() -> void:
	_screen = load("res://scenes/Results.tscn").instantiate()
	_screen.result = {"skipped": true}
	tree.root.add_child(_screen)
	_screen.advance(60.0)
	check("Nothing was banked" in _shown_text(), "no errors, nothing earned")
