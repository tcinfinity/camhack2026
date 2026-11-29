extends "res://tests/TestCase.gd"
## CB-005 step 8: what Earth has delivered takes its place on the loadout screen.

var _saved := {}
var _demo := false
var _screen: LoadoutScreen


func before() -> void:
	_saved = SaveGame.snapshot()
	_demo = GameState.demo_mode
	GameState.demo_mode = false
	SaveGame.new_game()


func after() -> void:
	if _screen != null:
		_screen.free()
	GameState.demo_mode = _demo
	SaveGame.restore(_saved)


func _open(kind := "run") -> void:
	if _screen != null:
		_screen.free()
	_screen = load("res://scenes/Loadout.tscn").instantiate()
	_screen.kind = kind
	tree.root.add_child(_screen)


## The words in the Earth support block, or "" if it is not on screen.
func _support() -> String:
	var block := _screen.find_child("EarthSupport", true, false)
	if block == null:
		return ""
	return " | ".join(block.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text))


func test_nothing_from_earth_takes_no_room() -> void:
	_open()
	check_eq(_support(), "")


func test_each_delivery_is_listed_on_a_surface_run() -> void:
	GameState.story["earth_missiles"] = 4
	_open()
	check("Earth missiles" in _support() and "4 in stock" in _support(), _support())
	check("Laser array" not in _support(), _support())
	StoryDirector.set_flag("orbital_interceptor")  # what a delivery sets
	StoryDirector.set_flag("laser_array")
	_open()
	check("Orbital interceptor" in _support() and "3 strikes" in _support(), _support())
	check("Laser array" in _support(), _support())


func test_not_on_a_dig_or_in_the_demo() -> void:
	StoryDirector.set_flag("laser_array")
	_open("dig")
	check_eq(_support(), "")
	GameState.demo_mode = true
	_open()
	check_eq(_support(), "")
