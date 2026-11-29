extends "res://tests/TestCase.gd"
## CB-003 §1.2–1.3: the building model (WS-1).

const Model := preload("res://base/BuildingModel.gd")

const DATA := {
	"workshop": {"name": "Workshop", "tiers": [
		{"cost": {"iron": 10}, "unlocks": "Prospector"},
		{"cost": {"iron": 20}, "unlocks": "Ice tyres"},
	]},
}


const GATED := {
	"command_hab": {"name": "Command Hab", "start_tier": 1, "tiers": [
		{"cost": {}, "plots": 1}, {"cost": {"iron": 5}, "plots": 2},
	]},
	"sensor_mast": {"name": "Sensor Mast", "tiers": [{"cost": {"iron": 1}}, {"cost": {"iron": 1}}]},
	"armoury": {"name": "Armoury", "tiers": [
		{"cost": {"iron": 40}, "unlock_ids": ["rover_cannon"]},
		{"cost": {"iron": 5}, "requires": {"sensor_mast": 2}, "unlock_ids": ["auto_turret"]},
		{"cost": {"iron": 5}, "flag": "echo_shards", "flag_text": "Echo shards"},
	]},
}


class Stores:
	var iron := 100

	func can_afford(cost: Dictionary) -> bool:
		return iron >= int(cost.get("iron", 0))

	func spend(cost: Dictionary) -> bool:
		if not can_afford(cost):
			return false
		iron -= int(cost.get("iron", 0))
		return true


var stores: Stores


func before() -> void:
	stores = Stores.new()


func _model(runs := 1) -> Model:
	return Model.new(DATA, stores, runs)


func test_a_build_is_paid_at_once_and_finishes_after_one_run() -> void:
	var m := _model()
	var changes: Array = []
	m.building_changed.connect(func(id: String, tier: int) -> void: changes.append([id, tier]))
	check(m.build("workshop"), "build accepted")
	check_eq(stores.iron, 90, "paid")
	check_eq(m.tier("workshop"), 0, "not built yet")
	check_eq(m.pending(), {"workshop": {"tier": 1, "runs_left": 1}}, "under construction")
	check_eq(m.complete_pending(), ["workshop"], "finished by the run")
	check_eq(m.tier("workshop"), 1)
	check_eq(m.pending(), {})
	check_eq(changes, [["workshop", 0], ["workshop", 1]], "scaffold, then built")


func test_two_runs_to_build_takes_two_runs() -> void:
	var m := _model(2)
	m.build("workshop")
	check_eq(m.complete_pending(), [])
	check_eq(m.tier("workshop"), 0)
	check_eq(m.complete_pending(), ["workshop"])


func test_zero_runs_builds_instantly() -> void:
	var m := _model(0)
	m.build("workshop")
	check_eq(m.tier("workshop"), 1)
	check_eq(m.pending(), {})


func _refusal(m: Model, id: String) -> String:
	var r: Dictionary = m.can_build(id)
	return "" if r["ok"] else r["reason"]


func test_can_build_says_why_not() -> void:
	var m := Model.new(GATED, stores, 1)
	check_eq(m.can_build("armoury"), {"ok": true, "reason": ""})
	check_eq(_refusal(m, "moon_base"), "Unknown building")
	stores.iron = 39
	check_eq(_refusal(m, "armoury"), "Not enough resources")
	check(not m.build("armoury"), "refused")
	check_eq(stores.iron, 39, "nothing taken")
	check_eq(m.pending(), {})
	stores.iron = 100
	m.build("armoury")
	check_eq(_refusal(m, "armoury"), "Under construction")
	check(not m.build("armoury"), "not twice")


func test_a_tier_needs_its_buildings_built_not_just_started() -> void:
	var m := Model.new(GATED, stores, 1)
	m.build("command_hab")
	m.complete_pending()  # tier 2: a second plot
	m.build("armoury")
	m.complete_pending()
	check_eq(_refusal(m, "armoury"), "Needs Sensor Mast tier 2")
	m.build("sensor_mast")
	m.complete_pending()
	m.build("sensor_mast")
	check_eq(_refusal(m, "armoury"), "Needs Sensor Mast tier 2")
	m.complete_pending()
	check_eq(_refusal(m, "armoury"), "")


func test_story_and_shipment_gates_and_the_top_tier() -> void:
	var flags := {}
	var m := Model.new(GATED, stores, 0)
	m.flag_check = func(f: String) -> bool: return flags.get(f, false)
	m.build("command_hab")
	for id: String in ["sensor_mast", "sensor_mast", "armoury", "armoury"]:
		check(m.build(id), id)
	check_eq(_refusal(m, "armoury"), "Needs Echo shards")
	flags["echo_shards"] = true
	check(m.build("armoury"))
	check_eq(_refusal(m, "armoury"), "Fully built")


func test_a_new_building_needs_a_free_plot() -> void:
	var m := Model.new(GATED, stores, 1)
	m.build("sensor_mast")
	check_eq(_refusal(m, "armoury"), "No free plot: upgrade the Command Hab")
	m.complete_pending()
	check_eq(_refusal(m, "sensor_mast"), "", "upgrading needs no new plot")


func test_unlocks_follow_the_built_tier() -> void:
	var m := Model.new(GATED, stores, 1)
	m.build("armoury")
	check(not m.unlocked("rover_cannon"), "scaffold unlocks nothing")
	m.complete_pending()
	check(m.unlocked("rover_cannon"), "built after one run")
	check(not m.unlocked("auto_turret"))


func test_a_locked_upgrade_names_the_exact_requirement() -> void:
	var m := Model.new(GATED, stores, 0)
	check_eq(m.requirement({"armoury": 1}), "Needs Armoury tier 1")
	check_eq(m.requirement({"armoury": 1, "sensor_mast": 2}), "Needs Armoury tier 1 and Sensor Mast tier 2")
	m.build("armoury")
	check_eq(m.requirement({"armoury": 1}), "")
	check_eq(m.requirement({}), "")


func test_buildings_survive_a_save() -> void:
	var m := Model.new(GATED, stores, 2)
	m.build("sensor_mast")
	m.complete_pending()
	var saved: Variant = JSON.parse_string(JSON.stringify(m.to_dict()))
	var loaded := Model.new(GATED, stores, 2)
	loaded.from_dict(saved)
	check_eq(loaded.pending(), {"sensor_mast": {"tier": 1, "runs_left": 1}})
	check_eq(loaded.complete_pending(), ["sensor_mast"])
	check_eq(loaded.tier("sensor_mast"), 1)
	loaded.from_dict({})
	check_eq(loaded.tier("sensor_mast"), 0, "a new game")
	check_eq(loaded.tier("command_hab"), 1)
