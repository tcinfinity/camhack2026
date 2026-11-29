extends "res://tests/TestCase.gd"
## CB-003 §1.2–1.3: the building model (WS-1).

const GATED := {
	"command_hab": {"name": "Command Hab", "start_tier": 1, "tiers": [
		{"cost": {}, "plots": 1}, {"cost": {"iron": 5}, "plots": 2},
	]},
	"sensor_mast": {"name": "Sensor Mast", "tiers": [{"cost": {"iron": 1}}, {"cost": {"iron": 1}}]},
	"armoury": {"name": "Armoury", "tiers": [
		{"cost": {"iron": 40}, "unlock_ids": ["rover_cannon"]},
		{"cost": {"iron": 5}, "requires": {"sensor_mast": 2}, "unlock_ids": ["auto_turret"]},
		{"cost": {"echo_shards": 2}, "flag": "relay_satellite", "flag_text": "Earth shipment: relay satellite"},
	]},
}


var _saved := {}


func before() -> void:
	_saved = SaveGame.snapshot()
	SaveGame.new_game()
	Economy.from_dict({"iron": 100})
	Buildings.data = GATED


func after() -> void:
	Buildings.data = {}
	GameState.demo_mode = false
	SaveGame.restore(_saved)


func _refusal(id: String) -> String:
	var r := Buildings.can_build(id)
	return "" if r["ok"] else r["reason"]


func _raise(id: String) -> void:
	Buildings.build(id)
	Buildings.complete_pending()


func test_a_build_is_paid_at_once_and_finishes_after_one_run() -> void:
	var changes: Array = []
	var on_changed := func(id: String, t: int) -> void: changes.append([id, t])
	Buildings.building_changed.connect(on_changed)
	Buildings.build("armoury")
	check_eq(Economy.amount("iron"), 60, "paid")
	check_eq(Buildings.tier("armoury"), 0, "not built yet")
	check_eq(Buildings.pending(), [{"id": "armoury", "tier": 1, "runs_left": 1}], "under construction")
	check(not Buildings.unlocked("rover_cannon"), "a scaffold unlocks nothing")
	Buildings.complete_pending()
	check_eq(Buildings.tier("armoury"), 1)
	check_eq(Buildings.pending(), [])
	check(Buildings.unlocked("rover_cannon"), "built after one run")
	check(not Buildings.unlocked("auto_turret"))
	check_eq(changes, [["armoury", 0], ["armoury", 1]], "scaffold, then built")
	check_eq(Buildings.take_finished(), ["armoury"], "for Houston")
	check_eq(Buildings.take_finished(), [], "said once")
	Buildings.building_changed.disconnect(on_changed)


func test_demo_mode_builds_instantly() -> void:
	GameState.demo_mode = true
	Buildings.build("armoury")
	check_eq(Buildings.tier("armoury"), 1)
	check_eq(Buildings.pending(), [])


func test_can_build_says_why_not() -> void:
	check_eq(Buildings.can_build("armoury"), {"ok": true, "reason": ""})
	check_eq(_refusal("moon_base"), "Unknown building")
	Economy.from_dict({"iron": 39})
	check_eq(_refusal("armoury"), "Not enough resources")
	Buildings.build("armoury")
	check_eq(Economy.amount("iron"), 39, "nothing taken")
	check_eq(Buildings.pending(), [])
	Economy.from_dict({"iron": 100})
	Buildings.build("armoury")
	check_eq(_refusal("armoury"), "Under construction")
	Buildings.build("armoury")
	check_eq(Economy.amount("iron"), 60, "not paid twice")


func test_a_tier_needs_its_buildings_built_not_just_started() -> void:
	_raise("command_hab")  # tier 2: a second plot
	_raise("armoury")
	check_eq(_refusal("armoury"), "Needs Sensor Mast tier 2")
	_raise("sensor_mast")
	Buildings.build("sensor_mast")
	check_eq(_refusal("armoury"), "Needs Sensor Mast tier 2")
	Buildings.complete_pending()
	check_eq(_refusal("armoury"), "")


func test_shipment_gates_echo_shards_and_the_top_tier() -> void:
	_raise("command_hab")
	for id: String in ["sensor_mast", "sensor_mast", "armoury", "armoury"]:
		_raise(id)
	check_eq(_refusal("armoury"), "Needs Earth shipment: relay satellite")
	StoryDirector.set_flag("relay_satellite")
	check_eq(_refusal("armoury"), "Not enough resources", "no Echo shards")
	GameState.echo_shards = 3
	_raise("armoury")
	check_eq(GameState.echo_shards, 1)
	check_eq(_refusal("armoury"), "Fully built")


func test_a_new_building_needs_a_free_plot() -> void:
	Buildings.build("sensor_mast")
	check_eq(_refusal("armoury"), "No free plot: upgrade the Command Hab")
	Buildings.complete_pending()
	check_eq(_refusal("sensor_mast"), "", "upgrading needs no new plot")


func test_a_locked_upgrade_names_the_exact_requirement() -> void:
	check_eq(Buildings.requirement({"armoury": 1}), "Needs Armoury tier 1")
	check_eq(Buildings.requirement({"armoury": 1, "sensor_mast": 2}),
			"Needs Armoury tier 1 and Sensor Mast tier 2")
	_raise("armoury")
	check_eq(Buildings.requirement({"armoury": 1}), "")
	check_eq(Buildings.requirement({}), "")


func test_construction_survives_a_save() -> void:
	Buildings.build("sensor_mast")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(SaveGame.snapshot()))
	SaveGame.new_game()
	check_eq(Buildings.pending(), [], "a new game")
	check_eq(Buildings.tier("command_hab"), 1, "the hab stands from the start")
	SaveGame.restore(saved)
	check_eq(Buildings.pending(), [{"id": "sensor_mast", "tier": 1, "runs_left": 1}])
	Buildings.complete_pending()
	check_eq(Buildings.tier("sensor_mast"), 1)


## data/buildings.json against the CB-003 §1.3 table.
func test_the_real_table_gates_as_the_brief_says() -> void:
	Buildings.data = {}
	check_eq(Buildings.tier("command_hab"), 1)
	check_eq(Buildings.tier("comms_array"), 1)
	for id: String in Buildings.ids():
		var tiers: Array = Buildings.info(id)["tiers"]
		check_eq(tiers.size(), 1 if id == "greenhouse" else 3, id + " tiers")
		for spec: Dictionary in tiers:
			check(str(spec.get("unlocks", "")) != "", id + " says what it unlocks")
	check_eq(Buildings.ids().size(), 11, "the eleven of the brief")
	var armoury: Array = Buildings.info("armoury")["tiers"]
	check_eq(armoury[1]["requires"], {"sensor_mast": 2.0}, "auto-turret")
	check_eq(armoury[2]["requires"], {"water_plant": 3.0}, "Tachyon lance coolant")
	check(armoury[2]["cost"].has("echo_shards") and armoury[2]["cost"].has("lumenite"))
	check_eq(Buildings.info("optics_lab")["tiers"][2]["flag"], "precision_optics", "Mk IV from Earth")
	check_eq(Buildings.info("comms_array")["tiers"][2]["flag"], "relay_satellite")
	# CB-003 §7.2: the flags StoryDirector sets when a chapter starts
	check_eq(armoury[0]["flag"], "unlocked_armoury", "chapter 3")
	check_eq(Buildings.info("sensor_mast")["tiers"][1]["flag"], "unlocked_sensor_mast_t2", "chapter 4")
	check_eq(Buildings.info("greenhouse")["tiers"][0]["flag"], "unlocked_greenhouse", "chapter 4")
	for table: String in ["chassis", "modules"]:
		for id: String in Loadout.table(table):
			for building: String in Loadout.table(table)[id]["requires"]:
				check(Buildings.ids().has(building), "%s requires a real building" % id)
	check_eq(Buildings.upgrades("workshop")[0], {"name": "Prospector", "locked": "Needs Workshop tier 1"})
