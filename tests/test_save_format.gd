extends "res://tests/TestCase.gd"
## The save format: versions and their migrations, damaged and newer files, and
## the inventory of GameState. Saves go to this process's scratch folder.
## (Fixtures use iron, ice and lumenite only: other resource ids may change.)

const SITES := {"deep_canyon": {"state": "explored", "explored": 0.5}}
## Version 1 (#88): resources, selection, prospects and sites.
const V1 := {"version": 1, "economy": {"iron": 5}, "loadout": {"chassis": "prospector", "modules": [], "consumables": {}},
	"prospects": {}, "sites": SITES, "camera_tier": 2, "unlocked_missions": ["launch", "run"]}
## Version 2 (#94, #113): story, trust and the garage.
const V2 := {"version": 2, "saved_at": 1.7e9, "economy": {"iron": 6}, "sites": SITES,
	"loadout": {"chassis": "prospector", "modules": [], "consumables": {}},
	"garage": {"chassis": ["prospector"], "modules": [], "consumables": {}},
	"story": {"landed": true, "spent": 12.0}, "solkin_trust": 2}
## Version 3 (#133, #146): the base, the chapter and shipments.
const V3 := {"version": 3, "saved_at": 1.7e9, "economy": {"iron": 7}, "sites": SITES,
	"story": {"landed": true, "building_pending": {"workshop": {"tier": 1.0, "runs_left": 1.0}}},
	"buildings": {"refinery": 1.0}, "echo_shards": 1, "water": 3, "propellant": 4, "chapter": 3,
	"shipments": {"in_transit": [{"id": 1.0, "recipe": "earth_missiles", "batches": 1.0, "done": 1.0,
		"runs": [1.0, 1.0, 1.0], "doomed": false}]}}

var _snap := {}


func before() -> void:
	_snap = SaveGame.snapshot()
	SaveGame.new_game()
	_remove()


func after() -> void:
	_remove()
	SaveGame.restore(_snap)


func _remove() -> void:
	for suffix: String in ["", ".tmp", ".bak", ".unreadable"]:
		var p: String = SaveGame.path(SaveGame.AUTO_SLOT) + suffix
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func _write(text: String, suffix := "") -> void:
	DirAccess.make_dir_recursive_absolute(SaveGame.dir)
	var f := FileAccess.open(SaveGame.path(SaveGame.AUTO_SLOT) + suffix, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _load(save: Dictionary) -> bool:
	_write(JSON.stringify(save))
	return SaveGame.load_slot(SaveGame.AUTO_SLOT)


func _status() -> String:
	return SaveGame.status(SaveGame.AUTO_SLOT)


func test_the_format_is_version_4() -> void:
	check_eq(SaveGame.VERSION, 4, "version")
	check_eq(SaveGame.snapshot()["version"], 4, "written")


func test_a_version_1_save_loads() -> void:
	GameState.solkin_trust = 9
	check(_load(V1), "loads")
	check_eq([Economy.amount("iron"), Loadout.chassis, GameState.camera_tier], [5, "prospector", 2], "kept")
	check(not Loadout.owns("prospector"), "nothing was owned yet")
	check_eq([GameState.solkin_trust, GameState.story, GameState.chapter], [0, {}, 1], "defaults")
	check_eq(GameState.site_state("deep_canyon"), "explored", "site")


func test_a_version_2_save_loads() -> void:
	GameState.water = 9
	check(_load(V2), "loads")
	check(Loadout.owns("prospector"), "garage")
	check_eq([Economy.spent(), GameState.solkin_trust], [12, 2], "story and trust")
	check_eq([GameState.water, GameState.chapter, Shipments.in_transit()], [0, 1, []], "defaults")


func test_a_version_3_save_loads() -> void:
	check(_load(V3), "loads")
	check_eq([GameState.water, GameState.propellant, GameState.echo_shards, GameState.chapter], [3, 4, 1, 3], "base")
	check_eq(Buildings.tier("refinery"), 1, "built")
	check_eq(Buildings.pending(), [{"id": "workshop", "tier": 1, "runs_left": 1}] as Array[Dictionary], "pending")
	var ship: Array[Dictionary] = Shipments.in_transit()
	check_eq(ship.size(), 1, "in transit")
	check_eq([typeof(ship[0]["id"]), ship[0]["leg"], ship[0]["runs_left"]], [TYPE_INT, "processing", 1], "where it was")


func test_a_version_4_save_round_trips() -> void:
	SaveGame.restore(V3)
	var before_save := _comparable()
	check(SaveGame.autosave(), "saved")
	SaveGame.new_game()
	check(SaveGame.load_slot(SaveGame.AUTO_SLOT), "loaded")
	check_eq(_comparable(), before_save, "the same")
	check_eq(_status(), "ok", "status")


func _comparable() -> String:
	var d: Dictionary = SaveGame.snapshot()
	d.erase("saved_at")
	return JSON.stringify(JSON.parse_string(JSON.stringify(d)))


func test_every_save_keeps_the_one_before_and_a_damaged_save_falls_back() -> void:
	check_eq(_status(), "empty", "nothing yet")
	Economy.earn({"iron": 1})
	SaveGame.autosave()
	Economy.earn({"iron": 1})
	SaveGame.autosave()
	_write("{\"version\": 4, \"economy\": {")  # cut short
	check_eq(_status(), "backup", "status")
	check(SaveGame.has_slot(SaveGame.AUTO_SLOT), "still a game to continue")
	check(SaveGame.load_slot(SaveGame.AUTO_SLOT), "the save before loads")
	check_eq(Economy.amount("iron"), 1, "its data")
	# saving over the damaged file must not destroy the good backup
	SaveGame.autosave()
	_write("garbage")
	check(SaveGame.load_slot(SaveGame.AUTO_SLOT), "backup still good")
	check_eq(Economy.amount("iron"), 1, "its data")


func test_a_lost_main_file_falls_back_too() -> void:
	_write(JSON.stringify(V3), ".bak")
	check_eq(_status(), "backup", "status")
	check(SaveGame.load_slot(SaveGame.AUTO_SLOT), "loads")
	check_eq(Economy.amount("iron"), 7, "its data")


func test_damaged_saves_are_refused_and_change_nothing() -> void:
	Economy.earn({"iron": 3})
	var bad := ["", "[1,2]", "{}", "{ nope", JSON.stringify({"version": 4, "economy": "lots"}),
		JSON.stringify({"version": 4, "economy": {"iron": null}}),
		JSON.stringify({"version": 4, "economy": {}, "chapter": "two"}),
		JSON.stringify({"version": 4, "economy": {}, "loadout": {"modules": [1, 2]}}),
		JSON.stringify({"version": 4, "economy": {}, "prospects": {"polar_rim": {"found": true}}}),
		JSON.stringify({"version": 4, "economy": {}, "sites": {"deep_canyon": 1}}),
		JSON.stringify({"version": 4, "economy": {}, "story": {"building_pending": {"workshop": 1}}}),
		JSON.stringify({"version": 4, "economy": {}, "shipments": {"in_transit": [3]}})]
	for text: String in bad:
		_write(text)
		check_eq(_status(), "damaged", "status of %s" % text)
		check(not SaveGame.load_slot(SaveGame.AUTO_SLOT), "refused %s" % text)
		check(SaveGame.slot_info(SaveGame.AUTO_SLOT).is_empty(), "no summary %s" % text)
	check_eq(Economy.amount("iron"), 3, "untouched")


func test_a_newer_save_is_refused_and_kept_aside() -> void:
	_write(JSON.stringify(V3), ".bak")
	_write(JSON.stringify({"version": 99, "economy": {"iron": 1}}))
	check_eq(_status(), "newer", "status")
	check(not SaveGame.load_slot(SaveGame.AUTO_SLOT), "refused, not swapped for an older one")
	SaveGame.autosave()  # a new game reaches the hub
	check(FileAccess.file_exists(SaveGame.path(SaveGame.AUTO_SLOT) + ".unreadable"), "the newer file is kept")
	check_eq(_status(), "ok", "and the new save works")


func test_content_that_no_longer_exists_is_dropped() -> void:
	check(_load({"version": 4, "economy": {"iron": 2},
		"loadout": {"chassis": "gone", "modules": ["gone"], "consumables": {"gone": 1}},
		"shipments": {"in_transit": [{"id": 1, "recipe": "gone", "batches": 1, "done": 0, "runs": [1, 1, 1],
			"doomed": false}]}}), "loads")
	check_eq([Loadout.chassis, Loadout.modules, Loadout.consumables], [Loadout.FREE_CHASSIS, [] as Array[String], {}], "loadout")
	check_eq(Shipments.in_transit(), [] as Array[Dictionary], "shipment")


func test_player_saves_are_only_for_a_player_in_a_normal_game() -> void:
	var script: GDScript = load("res://autoload/SaveGame.gd")
	check(not script.uses_scratch(false, PackedStringArray()), "a player")
	check(not script.uses_scratch(false, PackedStringArray(["--warp=2"])), "another flag")
	for arg: String in ["--demo", "--autoplay", "--capture=out/a.png", "--mission=run", "--step=globe"]:
		check(script.uses_scratch(false, PackedStringArray([arg])), arg)
	check(script.uses_scratch(true, PackedStringArray()), "headless")


## A new GameState variable must be saved (SaveGame.snapshot/restore/new_game)
## or listed here as not lasting.
func test_every_game_state_variable_is_saved_or_known_to_be_temporary() -> void:
	var temporary := ["demo_mode", "ore", "hull", "flags", "results"]
	var keys: Array = SaveGame.snapshot().keys()
	for p: Dictionary in GameState.get_script().get_script_property_list():
		if p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var name_: String = p["name"]
			check(name_ in keys or name_ in temporary, "GameState.%s is not saved" % name_)
