extends "res://tests/TestCase.gd"
## CB-003 hub integration step 3: armoury weapons in the loadout once their
## buildings stand (WS-1).

const WEAPONS: Array[String] = ["rover_cannon", "auto_turret", "tachyon_lance"]

var _saved := {}
var _demo := false
var _screen: LoadoutScreen


func before() -> void:
	_saved = SaveGame.snapshot()
	_demo = GameState.demo_mode
	GameState.demo_mode = false
	SaveGame.new_game()
	Economy.from_dict({"iron": 200, "lumenite": 50, "areite": 5})


func after() -> void:
	if _screen != null:
		_screen.free()
	GameState.demo_mode = _demo
	SaveGame.restore(_saved)


func _open(kind := "run") -> void:
	_screen = load("res://scenes/Loadout.tscn").instantiate()
	_screen.kind = kind
	tree.root.add_child(_screen)


func _text() -> String:
	var out := ""
	for l: Label in _screen.find_children("*", "Label", true, false):
		out += l.text + "\n"
	return out


func test_the_entries_match_the_weapons_table() -> void:
	var weapons: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/weapons.json"))["weapons"]
	for id in WEAPONS:
		var entry: Dictionary = Loadout.table("modules")[id]
		check(entry.get("weapon", false), id)
		check_eq(entry["name"], weapons[id]["name"], id)
		check_eq(entry["requires"], weapons[id]["requires"], id)


func test_a_weapon_is_locked_until_its_buildings_stand() -> void:
	_open()
	check(_screen.button("module/rover_cannon").disabled)
	check("Needs Armoury tier 1" in _text())
	check("Needs Armoury tier 2 and Sensor Mast tier 2" in _text())


func test_a_built_armoury_puts_the_rover_cannon_in_the_loadout() -> void:
	GameState.buildings = {"armoury": 1}
	_open()
	check(not _screen.button("module/rover_cannon").disabled)
	check(_screen.button("module/auto_turret").disabled)
	_screen.button("module/rover_cannon").pressed.emit()
	check("rover_cannon" in Loadout.modules)
	check(_screen.confirm(), "bought")
	check(Loadout.owns("rover_cannon"))


func test_the_demo_loadout_has_no_weapons() -> void:
	GameState.demo_mode = true
	GameState.buildings = {"armoury": 1}
	_open()
	check(_screen.button("module/rover_cannon") == null)


func test_a_dig_drops_a_weapon_not_yet_paid_for() -> void:
	GameState.buildings = {"armoury": 1}
	Loadout.toggle_module("rover_cannon")
	Loadout.toggle_module("shield")
	_open("dig")
	check(_screen.button("module/rover_cannon") == null)
	check_eq(Loadout.modules, ["shield"] as Array[String])
