extends "res://tests/TestCase.gd"
## Property: after any sequence of hub actions, save → reset → load gives the
## same game, and it then goes on exactly as if it had never been saved.

const SEQUENCES := 25
const STEPS := 40

var _snap := {}
var _slot := 1
var _rng := RandomNumberGenerator.new()
var _seen := {"transit": 0, "owned": 0}


func before() -> void:
	_snap = SaveGame.snapshot()
	# an earlier test may have played in another slot: autosave() follows it
	_slot = SaveGame.current_slot
	SaveGame.current_slot = SaveGame.AUTO_SLOT


func after() -> void:
	RunState.kind = ""
	RunState.distance = 0.0
	SaveGame.restore(_snap)
	SaveGame.current_slot = _slot


func test_a_reloaded_game_is_the_same_game() -> void:
	for n in SEQUENCES:
		# never saved
		SaveGame.new_game()
		_play(n * 2)
		var middle := _game()
		_play(n * 2 + 1)
		var straight := _game()
		# saved and reloaded half way
		SaveGame.new_game()
		_play(n * 2)
		_note()
		SaveGame.autosave()
		SaveGame.new_game()
		check(SaveGame.load_slot(SaveGame.AUTO_SLOT), "sequence %d loads" % n)
		check_eq(_game(), middle, "sequence %d after loading" % n)
		_play(n * 2 + 1)
		check_eq(_game(), straight, "sequence %d played on" % n)
		if not failures.is_empty():
			break
	for key: String in _seen:
		check(_seen[key] > 0, "some save had %s" % key)


## Everything a player could tell apart.
func _game() -> String:
	var d: Dictionary = SaveGame.snapshot()
	d.erase("saved_at")
	d["seen"] = [Economy.inventory(), Buildings.pending(), Shipments.in_transit(), Shipments.missiles(),
			StoryDirector.next_goal(), StoryDirector.unseen_cutscenes(), Loadout.cost(), Loadout.stats()]
	return JSON.stringify(JSON.parse_string(JSON.stringify(d)))


func _note() -> void:
	_seen["transit"] += Shipments.in_transit().size()
	_seen["owned"] += Loadout.garage_dict()["modules"].size()


func _play(seed_: int) -> void:
	_rng.seed = seed_
	for i in STEPS:
		_act(_rng.randi_range(0, 13), _rng.randi())


func _pick(from: Array, r: int) -> Variant:
	return from[r % from.size()]


func _act(action: int, r: int) -> void:
	match action:
		0:
			var haul := {}
			for res: String in Economy.RESOURCES:
				haul[res] = (r >> haul.size() * 3) % 60
			Economy.earn(haul)
		1:
			Loadout.set_chassis(_pick(Loadout.table("chassis").keys(), r))
		2:
			Loadout.toggle_module(_pick(Loadout.table("modules").keys(), r))
		3:
			Loadout.set_consumable(_pick(Loadout.table("consumables").keys(), r), r % 4)
		4:
			Loadout.buy()
		5:
			if r % 4 == 0:
				Loadout.on_craft_lost()
			else:
				Loadout.use_up(Loadout.consumables.duplicate())
		6:
			Buildings.build(_pick(Buildings.ids(), r))
		7:  # a run or dig is over, as Main does it
			RunState.kind = _pick(["prospect", "dig"], r)
			RunState.distance = float(r % 3000) + 0.5
			Shipments.advance()
			Buildings.complete_pending()
			WaterPlant.after_run()
			StoryDirector.on_event("run_finished")
		8:
			GameState.buildings["return_launcher"] = maxi(Buildings.tier("return_launcher"), 1)
			GameState.propellant += 2
			Economy.earn(Shipments.payload_for("funding"))
			Shipments.send(Shipments.payload_for(_pick(Shipments.data()["recipes"].keys(), r)))
		9:
			StoryDirector.on_event(_pick(["landed", "building_built", "boss_defeated"], r))
		10:
			var site: String = _pick(GameState.sites.keys(), r)
			GameState.set_site_state(site, _pick(GameState.SITE_STATES, r >> 3))
			GameState.set_site_explored(site, (r % 9) / 8.0)
			SiteRegistry.set_telemetry_lost(site, r % 5 == 0, "mirror" if r % 5 == 0 else "")
		11:
			SiteRegistry.rng.seed = r
			SiteRegistry.roll_discovery("deep_canyon", 0.0, float(r % 9000))
			SiteRegistry.add_survey_distance(float(r % 2000) + 0.25)
		12:
			GameState.story["digs"] = {"deep_canyon": {"dug": [r % 90], "mapped": [], "probed": [], "ore": {"3": r % 5}}}
			GameState.story["deposits"] = [_pick(GameState.sites.keys(), r)]
			GameState.story["seen_cutscene_" + str(_pick(["first_solkin", "first_echo"], r))] = true
		13:
			GameState.solkin_trust += r % 2
			GameState.echo_shards += r % 3
			GameState.camera_tier = 1 + r % 4
			GameState.unlock(_pick(["run", "dig", "chase"], r))
