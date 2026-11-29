extends "res://tests/TestCase.gd"
## CB-003 §3: shipments to Earth and back (acceptance check 4). WS-6.

const MISSILES := {"lumenite": 8, "vantrium": 2}
const FUNDING := {"lumenite": 6}

var _saved := {}
var _arrived: Array[Dictionary] = []


func before() -> void:
	_saved = SaveGame.snapshot()
	SaveGame.new_game()
	Economy.from_dict({"iron": 200, "lumenite": 50, "vantrium": 10})
	GameState.buildings = {"return_launcher": 1}
	GameState.propellant = 10
	StoryDirector.set_flag("unlocked_earth_missiles")
	StoryDirector.set_flag("shipment_sent")  # not the first canister, unless a test says so
	Shipments.shipment_arrived.connect(_on_arrived)


func after() -> void:
	Shipments.shipment_arrived.disconnect(_on_arrived)
	SaveGame.restore(_saved)


func _runs(n: int) -> void:
	for i in n:
		Shipments.advance()


## A method, not a stored lambda: that would keep this script alive at exit.
func _on_arrived(items: Dictionary) -> void:
	_arrived.append(items)


## [leg, runs left in it] of every shipment.
func _legs() -> Array:
	return Shipments.in_transit().map(func(s: Dictionary) -> Array: return [s["leg"], s["runs_left"]])


func test_missiles_go_out_2_runs_are_made_in_1_and_come_back_in_2() -> void:
	Shipments.send(MISSILES)
	check_eq([Economy.amount("lumenite"), Economy.amount("vantrium")], [42, 8], "payload loaded")
	check_eq(GameState.propellant, 8, "propellant burnt")
	var seen := [_legs()]
	for i in 4:
		Shipments.advance()
		seen.append(_legs())
	check_eq(seen, [[["out", 2]], [["out", 1]], [["processing", 1]], [["back", 2]], [["back", 1]]])
	check_eq(_arrived, [], "not home yet")
	Shipments.advance()
	check_eq(_arrived, [{"earth_missiles": 4}], "home on the fifth run")
	check_eq(Shipments.missiles(), 4)
	check_eq(Shipments.in_transit(), [])


## Why the canister cannot go; "" if it can. A refused send() must take nothing.
func _refused(payload: Dictionary) -> String:
	var r := Shipments.can_send(payload)
	if not r["ok"]:
		var before_send := [Economy.inventory(), GameState.propellant, Shipments.in_transit().size()]
		Shipments.send(payload)
		check_eq([Economy.inventory(), GameState.propellant, Shipments.in_transit().size()],
				before_send, "nothing taken: " + r["reason"])
	return r["reason"]


func test_a_launch_needs_the_launcher_propellant_and_the_materials() -> void:
	check_eq(_refused(MISSILES), "")
	GameState.buildings = {}
	check_eq(_refused(MISSILES), "Needs Return Launcher tier 1")
	GameState.buildings = {"return_launcher": 1}
	GameState.propellant = 1
	check_eq(_refused(MISSILES), "Needs 2 propellant")
	GameState.propellant = 2
	Economy.from_dict({"lumenite": 7, "vantrium": 2})
	check_eq(_refused(MISSILES), "Not enough resources")
	check_eq(_refused({"lumenite": 7, "vantrium": 2}), "Not a payload Earth can use")
	check_eq(_refused({}), "Not a payload Earth can use")


func test_missiles_wait_for_their_chapter_and_one_offs_are_sent_once() -> void:
	GameState.story.erase("unlocked_earth_missiles")
	check_eq(_refused(MISSILES), "Needs Chapter 6")
	var optics := {"iron": 20, "lumenite": 10}
	Shipments.send(optics)
	check_eq(_refused(optics), "Already on its way")
	_runs(5)
	check_eq(_arrived, [{"precision_optics": 1}])
	check(StoryDirector.flag("precision_optics"), "opens Optics Lab tier 3")
	check_eq(_refused(optics), "Already received")


func test_funding_comes_back_as_resources() -> void:
	Economy.from_dict({"lumenite": 6})
	Shipments.send(FUNDING)
	_runs(5)
	check_eq([Economy.amount("iron"), Economy.amount("ice")], [50, 20])


func test_bigger_canisters_carry_two_batches_and_tier_3_is_faster() -> void:
	var double := {"lumenite": 16, "vantrium": 4}
	check_eq(_refused(double), "Needs bigger canisters (Return Launcher tier 2)")
	GameState.buildings = {"return_launcher": 2}
	check_eq(_refused({"lumenite": 24, "vantrium": 6}), "Too big for the canister")
	Shipments.send(double)
	_runs(5)
	check_eq(_arrived, [{"earth_missiles": 8}])
	GameState.buildings = {"return_launcher": 3}
	Shipments.send(FUNDING)
	_runs(2)
	check_eq(_legs(), [["back", 1]], "one run each way")
	_runs(1)
	check_eq(Shipments.in_transit(), [])


## The payload is how Earth knows what to make, so no two may look alike.
func test_every_recipe_has_its_own_payload() -> void:
	for id: String in Shipments.data()["recipes"]:
		for n: int in [1, 2]:
			check_eq(Shipments.recipe_for(Shipments.payload_for(id, n)), id, "%s x%d" % [id, n])


## The telemetry looks fine until the canister should have reached Earth.
func test_the_first_canister_is_destroyed_while_its_telemetry_looks_intact() -> void:
	GameState.story.erase("shipment_sent")
	Shipments.send(FUNDING)
	check(StoryDirector.flag("shipment_sent"), "StoryDirector hears of the launch")
	Shipments.send(FUNDING)
	_runs(1)
	check_eq(_legs(), [["out", 1], ["out", 1]], "both look alike")
	check_eq(Shipments.in_transit()[0].keys(), Shipments.in_transit()[1].keys())
	check(not StoryDirector.flag("canister_destroyed"))
	_runs(1)
	check(StoryDirector.flag("canister_destroyed"), "the reveal, as a story event")
	check_eq(_legs(), [["processing", 1]], "only the second is left")
	check(not StoryDirector.flag("shipment_arrived"))
	_runs(3)
	check_eq(_arrived, [{"iron": 50, "ice": 20}], "one canister's worth")
	check(StoryDirector.flag("shipment_arrived"))


func test_shipments_and_missiles_survive_a_save() -> void:
	Shipments.send(MISSILES)
	_runs(5)
	GameState.story.erase("shipment_sent")
	Shipments.send(FUNDING)  # doomed
	_runs(1)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(SaveGame.snapshot()))
	SaveGame.new_game()
	check_eq([Shipments.in_transit(), Shipments.missiles()], [[], 0], "a new game")
	SaveGame.restore(saved)
	check_eq(Shipments.missiles(), 4)
	check_eq(_legs(), [["out", 1]])
	check_eq(Shipments.in_transit()[0]["payload"], FUNDING)
	_runs(1)
	check(StoryDirector.flag("canister_destroyed"), "still doomed after loading")


func test_a_save_from_before_shipments_loads_with_none() -> void:
	Shipments.send(FUNDING)
	var old := SaveGame.snapshot()
	old.erase("shipments")
	SaveGame.restore(old)
	check_eq(Shipments.in_transit(), [])
