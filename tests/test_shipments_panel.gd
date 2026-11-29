extends "res://tests/TestCase.gd"
## The hub's shipments panel (CB-003 §3): what is in flight and what can go. WS-6.

var _saved := {}
var _panel: Control


func before() -> void:
	_saved = SaveGame.snapshot()
	SaveGame.new_game()
	Economy.from_dict({"lumenite": 12})
	GameState.buildings = {"return_launcher": 1}
	GameState.propellant = 8
	StoryDirector.set_flag("shipment_sent")
	_panel = (load("res://logistics/ShipmentsPanel.tscn") as PackedScene).instantiate()
	tree.root.add_child(_panel)


func after() -> void:
	_panel.free()
	SaveGame.restore(_saved)


func _text() -> String:
	return " | ".join(_panel.find_children("*", "Label", true, false).map(
			func(l: Label) -> String: return l.text))


func _icons() -> Array:
	return _panel.find_child("InTransit", true, false).find_children("*", "Control", true, false) \
			.filter(func(n: Node) -> bool: return n is ResourceIcon) \
			.map(func(i: ResourceIcon) -> String: return i.id)


func _button(button_name: String) -> Button:
	return _panel.find_child(button_name, true, false)


func test_launching_from_the_panel_lists_the_canister_with_its_icons() -> void:
	check("Nothing in flight" in _text(), _text())
	_button("launch_funding_1").pressed.emit()
	check("Nothing in flight" not in _text(), _text())
	check("TO EARTH · 2 RUNS" in _text(), _text())
	check_eq(_icons(), ["lumenite"])
	Shipments.advance()
	Shipments.advance()
	_panel.refresh()
	check("ON EARTH · 1 RUN" in _text(), _text())


func test_a_canister_that_cannot_go_says_why() -> void:
	check(_button("launch_earth_missiles_1").disabled)
	check("Needs Chapter 6" in _text(), _text())
	check_eq(_button("launch_funding_2"), null, "no double canisters at tier 1")
	_button("launch_funding_1").pressed.emit()
	_button("launch_funding_1").pressed.emit()
	check(_button("launch_funding_1").disabled, "out of lumenite")
	check("Not enough resources" in _text(), _text())
