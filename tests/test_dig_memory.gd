extends "res://tests/TestCase.gd"
## A site's dig stays dug: later digs and saved games find the same tunnels, sonar
## picture and emptied deposits. Each site has its own map.

const SCENE := "res://missions/dig/Dig.tscn"
const DigSites := preload("res://missions/dig/DigSites.gd")
const DT := 1.0 / 30.0

var mission: Node
var results: Array = []
var _snap := {}


func before() -> void:
	_snap = SaveGame.snapshot()
	Link.auto_step = false
	GameState.reset()
	GameState.story = {}
	Loadout.from_dict({})
	results = []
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


func _open(site: String) -> DigWorld:
	_close()
	results = []
	RunState.begin("dig", site, 8)
	mission = load(SCENE).instantiate()
	mission.finished.connect(func(r: Dictionary) -> void: results.append(r))
	tree.root.add_child(mission)
	return mission.world()


func _close() -> void:
	if mission != null:
		mission.free()
		mission = null
	if RunState.active:
		RunState.finish("returned")


## Uploads the level's program and runs until the dig ends.
func _dig() -> void:
	mission.editor().upload()
	var t := 0.0
	while results.is_empty() and t < 300.0:
		Link.advance(DT)
		mission._physics_process(DT)
		mission._process(DT)
		t += DT


func _tiles_where(w: DigWorld, key: String) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	for y in w.height:
		for x in w.width:
			if w.tile(Vector2i(x, y))[key]:
				found.append(Vector2i(x, y))
	return found


func _ore(w: DigWorld) -> int:
	var n := 0
	for y in w.height:
		for x in w.width:
			n += int(w.tile(Vector2i(x, y))["n"])
	return n


func _contains_all(have: Array[Vector2i], want: Array[Vector2i]) -> bool:
	return want.all(func(p: Vector2i) -> bool: return p in have)


func test_a_dig_after_save_and_load_continues_the_last_one() -> void:
	var first := _open("ash_ridge")
	var dug_before := _tiles_where(first, "dug")
	var ore_before := _ore(first)
	_dig()
	check_eq(results.size(), 1, "the first dig ends")
	var dug := _tiles_where(first, "dug")
	var mapped := _tiles_where(first, "mapped")
	var ore := _ore(first)
	check(dug.size() > dug_before.size(), "it dug new tunnel")
	check(ore < ore_before + Tuning.DIG_ECHO_RARE_UNITS, "it took ore")
	_close()
	check(SaveGame.save(SaveGame.AUTO_SLOT), "saved")
	SaveGame.new_game()
	check(SaveGame.load_slot(SaveGame.AUTO_SLOT), "loaded")
	var again := _open("ash_ridge")
	check(_contains_all(_tiles_where(again, "dug"), dug), "earlier tunnels are open")
	check(_contains_all(_tiles_where(again, "mapped"), mapped), "still on the sonar picture")
	check_eq(_ore(again), ore, "extracted ore does not come back")


func test_a_rare_echo_stays_opened_and_emptied() -> void:
	var w := _open("ash_ridge")
	var echo := Vector2i(19, 10)
	w.pos = echo + Vector2i.LEFT
	w.heading = DigWorld.RIGHT
	w.act("drill")
	w.advance(60.0)
	w.act("extract")
	w.advance(60.0)
	check_eq(w.tile(echo)["n"], 0, "emptied")
	_close()
	var again := _open("ash_ridge")
	check(again.tile(echo)["dug"], "open")
	check_eq(again.tile(echo)["echo"], "rare", "known")
	check_eq(again.tile(echo)["n"], 0, "still empty")


func test_a_lost_bot_still_leaves_its_tunnel() -> void:
	var w := _open("ash_ridge")
	var target := w.ahead()
	w.act("drill")
	w.advance(60.0)
	w.lost = true
	_close()
	check(_open("ash_ridge").tile(target)["dug"], "the tunnel is there for the next bot")


func test_a_new_game_forgets_the_digs() -> void:
	var fresh := _tiles_where(_open("ash_ridge"), "dug")
	_dig()
	_close()
	SaveGame.new_game()
	check_eq(_tiles_where(_open("ash_ridge"), "dug"), fresh, "untouched again")


func test_demo_mode_neither_reads_nor_writes_the_memory() -> void:
	var fresh := _tiles_where(_open("ash_ridge"), "dug")
	_dig()
	_close()
	var kept: Dictionary = GameState.story.duplicate(true)
	GameState.demo_mode = true
	check_eq(_tiles_where(_open("ash_ridge"), "dug"), fresh, "the demo map is always the same")
	_dig()
	_close()
	check_eq(GameState.story, kept, "and leaves the save alone")


func test_sites_have_clearly_different_maps() -> void:
	var maps := {}
	for site: String in GameState.sites:
		var def: Dictionary = DigSites.level(site)["world"]
		check_eq(DigSites.level(site)["world"], def, "%s is the same every visit" % site)
		maps[site] = [def["open"], def["deposits"]]
	var ids := maps.keys()
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			check(maps[ids[i]][0] != maps[ids[j]][0], "%s / %s tunnels" % [ids[i], ids[j]])
			check(maps[ids[i]][1] != maps[ids[j]][1], "%s / %s deposits" % [ids[i], ids[j]])


func test_every_site_program_brings_ore_home() -> void:
	for site: String in GameState.sites:
		var w := _open(site)
		check_eq(RunState.site_id, site, "the dig is at %s" % site)
		check(not w.tile(w.pos)["kind"] == "bedrock" and w.tile(w.pos)["dug"], "%s: starts in tunnel" % site)
		_dig()
		check_eq(results.size(), 1, "%s: ends" % site)
		if results.size() == 1:
			check_eq(results[0]["reason"], "returned", "%s: home" % site)
			check(results[0]["ore"] > 0, "%s: with ore" % site)
