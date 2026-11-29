extends "res://tests/TestCase.gd"
## A site's dig stays dug: later digs and saved games find the same tunnels, sonar
## picture and emptied deposits. Each site has its own map.

const SCENE := "res://missions/dig/Dig.tscn"
const DigSite := preload("res://missions/dig/DigSite.gd")
const DigPilot := preload("res://missions/dig/DigPilot.gd")
const DT := 1.0 / 60.0

var mission: Node
var _snap := {}


func before() -> void:
	_snap = SaveGame.snapshot()
	Link.auto_step = false
	GameState.reset()
	GameState.story = {}
	GameState.buildings = {}
	for site: String in GameState.sites:
		GameState.sites[site].erase("dig")
	Loadout.from_dict({})
	mission = null


func after() -> void:
	_close()
	HUD.clear()
	HUD.set_mode("")
	Link.reset(0.0)
	Link.auto_step = true
	GameState.demo_mode = false
	GameState.reset()
	var slot: String = SaveGame.path(SaveGame.AUTO_SLOT)
	if FileAccess.file_exists(slot):
		DirAccess.remove_absolute(slot)
	SaveGame.restore(_snap)


func _open(site: String) -> DigState:
	_close()
	RunState.begin("dig", site, 8)
	mission = load(SCENE).instantiate()
	tree.root.add_child(mission)
	return mission.world()


func _close() -> void:
	if mission != null:
		mission.free()
		mission = null
	if RunState.active:
		RunState.finish("returned")


## The pilot's trip, on the rover itself.
func _trip(w: DigState) -> void:
	for op: Variant in DigPilot.plan(w):
		w.act(op)
		w.advance(0.0)
		while w.busy():
			w.advance(60.0)


## Layer 1 as it truly is: [tunnels, mapped tiles, units of ore left].
func _state(w: DigState) -> Array:
	var dug: Array = []
	var units := 0
	for y in w.size(1).y:
		for x in w.size(1).x:
			var t := w.truth(1, Vector2i(x, y))
			if t["dug"]:
				dug.append(Vector2i(x, y))
			units += int(t.get("ore", {}).get("units", 0))
	return [dug, w.mapped(1).get_true_bit_count(), units]


func test_a_dig_after_save_and_load_continues_the_last_one() -> void:
	var first := _open("deep_canyon")
	var fresh := _state(first)
	_trip(first)
	var after_trip := _state(first)
	check(after_trip[0].size() > fresh[0].size(), "it dug new tunnel")
	check(after_trip[2] < fresh[2], "it took ore")
	_close()
	check(SaveGame.save(SaveGame.AUTO_SLOT), "saved")
	SaveGame.new_game()
	check(SaveGame.load_slot(SaveGame.AUTO_SLOT), "loaded")
	var again := _state(_open("deep_canyon"))
	check_eq(again[0], after_trip[0], "earlier tunnels are open")
	check(again[1] >= after_trip[1], "still on the sonar picture")
	check_eq(again[2], after_trip[2], "extracted ore does not come back")


func test_a_lost_rover_still_leaves_its_tunnel() -> void:
	var w := _open("deep_canyon")
	_trip(w)
	var dug: Array = _state(w)[0]
	w.lost = true
	_close()
	check_eq(_state(_open("deep_canyon"))[0], dug)


func test_a_new_game_forgets_the_digs() -> void:
	var fresh := _state(_open("deep_canyon"))
	_trip(mission.world())
	_close()
	SaveGame.new_game()
	check_eq(_state(_open("deep_canyon")), fresh, "untouched again")


func test_demo_mode_neither_reads_nor_writes_the_memory() -> void:
	var fresh := _state(_open("deep_canyon"))
	_trip(mission.world())
	_close()
	var kept: Dictionary = GameState.sites.duplicate(true)
	GameState.demo_mode = true
	check_eq(_state(_open("deep_canyon")), fresh, "the demo map is always the same")
	_trip(mission.world())
	_close()
	check_eq(GameState.sites, kept, "and leaves the save alone")


func test_sites_have_clearly_different_maps() -> void:
	var maps := {}
	for site: String in GameState.sites:
		var rows: Array = DigSite.level(site)["layers"][1]["rows"]
		check(rows not in maps.values(), site)
		maps[site] = rows


## Ash Ridge is the deep-ore site: nothing on its first two layers.
func test_every_site_but_ash_ridge_gives_ore_to_a_new_rover() -> void:
	for site: String in GameState.sites:
		var w := _open(site)
		check_eq(RunState.site_id, site, "the dig is at %s" % site)
		_trip(w)
		check(not w.lost, site)
		check_eq(w.banked.is_empty(), site == "ash_ridge", "%s: %s" % [site, w.banked])
