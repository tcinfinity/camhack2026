extends "res://tests/TestCase.gd"
## CB-005 step 8: shipping minerals home builds a ladder of Earth weapons
## (missiles, then the orbital interceptor, then the laser array), and the
## LOGISTICS page shows each rung, what it needs and what is on its way.

const LADDER: Array[String] = ["earth_missiles", "orbital_interceptor", "laser_array"]

var _saved := {}
var _panel: Control


func before() -> void:
	_saved = SaveGame.snapshot()
	SaveGame.new_game()
	Economy.from_dict({"iron": 200, "ice": 50, "lumenite": 99, "vantrium": 99, "areite": 99, "solite": 99})
	GameState.buildings = {"return_launcher": 1}
	GameState.propellant = 40
	StoryDirector.set_flag("shipment_sent")
	StoryDirector.set_flag("unlocked_earth_missiles")


func after() -> void:
	if _panel != null:
		_panel.free()
	SaveGame.restore(_saved)


func _send(id: String) -> void:
	Shipments.send(Shipments.payload_for(id))


func _arrive() -> void:
	for i in 5:
		Shipments.advance()


func _refused(id: String) -> String:
	return Shipments.can_send(Shipments.payload_for(id))["reason"]


func _open() -> void:
	_panel = (load("res://logistics/ShipmentsPanel.tscn") as PackedScene).instantiate()
	tree.root.add_child(_panel)


func _rung(id: String) -> String:
	return " | ".join(_panel.find_child("rung_" + id, true, false).find_children("*", "Label", true, false)
			.map(func(l: Label) -> String: return l.text))


func test_each_rung_needs_the_one_below_delivered() -> void:
	check_eq(_refused("orbital_interceptor"), "Needs Earth missiles delivered first")
	check_eq(_refused("laser_array"), "Needs the orbital interceptor in orbit")
	_send("earth_missiles")
	check_eq(_refused("orbital_interceptor"), "Needs Earth missiles delivered first", "in flight is not delivered")
	_arrive()
	check_eq(_refused("orbital_interceptor"), "")
	_send("orbital_interceptor")
	_arrive()
	check_eq(EarthArsenal.owned("orbital_interceptor"), 1)
	check_eq(_refused("orbital_interceptor"), "Already received")
	check_eq(EarthArsenal.owned("laser_array"), 0)
	_send("laser_array")
	_arrive()
	check_eq(EarthArsenal.owned("laser_array"), 1)


func test_firing_every_missile_does_not_close_the_ladder_again() -> void:
	_send("earth_missiles")
	_arrive()
	GameState.story["earth_missiles"] = 0
	check_eq(_refused("orbital_interceptor"), "")


func test_each_rung_up_needs_a_rarer_mineral() -> void:
	var deepest := LADDER.map(func(id: String) -> int:
		return Shipments.payload_for(id).keys().map(func(r: String) -> int: return Economy.RESOURCES.find(r)).max())
	check(not deepest.has(-1), "known minerals only: %s" % [deepest])
	check(deepest[0] < deepest[1] and deepest[1] < deepest[2], "rarer each rung: %s" % [deepest])


func test_the_page_shows_the_ladder_what_it_needs_and_what_is_in_transit() -> void:
	_open()
	check("CAN SEND" in _rung("earth_missiles"), _rung("earth_missiles"))
	check("Needs Earth missiles delivered first" in _rung("orbital_interceptor"), _rung("orbital_interceptor"))
	for amount: int in Shipments.payload_for("laser_array").values():
		check(str(amount) in _rung("laser_array"), "shows its cost: " + _rung("laser_array"))
	(_panel.find_child("launch_earth_missiles_1", true, false) as Button).pressed.emit()
	check("IN TRANSIT · 5 RUNS" in _rung("earth_missiles"), _rung("earth_missiles"))
	_arrive()
	_panel.refresh()
	check("4 IN STOCK" in _rung("earth_missiles"), _rung("earth_missiles"))
	_send("orbital_interceptor")
	_arrive()
	_panel.refresh()
	check("IN ORBIT" in _rung("orbital_interceptor"), _rung("orbital_interceptor"))
	check(_panel.find_child("launch_orbital_interceptor_1", true, false) == null, "nothing left to send")
