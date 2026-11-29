extends "res://tests/TestCase.gd"
## The turning 3D rover on the loadout screen (RoverPreview).

var _screen: LoadoutScreen
var _loadout := {}


func before() -> void:
	_loadout = Loadout.to_dict()
	Loadout.from_dict({})
	_open("run")


func after() -> void:
	_screen.free()
	Loadout.from_dict(_loadout)


func _open(kind: String) -> void:
	if _screen != null:
		_screen.free()
	_screen = load("res://scenes/Loadout.tscn").instantiate()
	_screen.kind = kind
	tree.root.add_child(_screen)


func test_the_preview_shows_the_chosen_loadout_as_it_changes() -> void:
	var dressing := _screen.preview().dressing
	check_eq(dressing.part_names(), ["patches"], "the Scrap Bot as it is")
	_screen.button("module/battery").pressed.emit()
	check(dressing.shown("battery_pack") != null, "fitted")
	_screen.button("module/shield").pressed.emit()
	check(dressing.bubble() != null, "forcefield")
	_screen.button("module/battery").pressed.emit()
	check(dressing.shown("battery_pack") == null, "removed")


func test_it_is_the_run_rover_turning_slowly_on_mars() -> void:
	var p := _screen.preview()
	check_eq((p.rover.get_script() as Script).resource_path, "res://art/rover.gd")
	check(not p.find_children("*", "MarsEnvironment", true, false).is_empty(), "lit as Mars")
	var was := p.turntable.rotation.y
	p.advance(1.0)
	var turned := absf(p.turntable.rotation.y - was)
	check(turned > 0.1 and turned < 0.8, "slowly: %.2f rad/s" % turned)


func test_a_dig_loadout_previews_its_consumables() -> void:
	_open("dig")
	_screen.button("consumable/echo_probe/add").pressed.emit()
	check(_screen.preview().dressing.shown("probe_rack") != null)
