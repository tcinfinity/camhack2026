extends "res://tests/TestCase.gd"
## The mining mission end to end, headless: upload each level's solution through Link
## and step the clock by hand.

const SCENE := "res://missions/mining/Mining.tscn"
const DT := 1.0 / 60.0

var mission: Node
var results: Array = []


func before() -> void:
	Link.auto_step = false
	GameState.reset()
	results = []
	mission = load(SCENE).instantiate()
	mission.finished.connect(func(r: Dictionary) -> void: results.append(r))
	tree.root.add_child(mission)


func after() -> void:
	mission.free()
	HUD.clear()
	HUD.set_mode("")
	Link.reset(0.0)
	Link.auto_step = true
	GameState.reset()


func _run(seconds: float) -> void:
	for i in int(seconds / DT):
		Link.advance(DT)
		mission._physics_process(DT)


func test_program_does_nothing_until_the_upload_arrives() -> void:
	var start: Vector3 = mission.get_true_state()["position"]
	mission.upload(MiningWorld.load_level("4a")["solution"], "TEST")
	check_eq(Link.in_flight_commands().size(), 1, "one packet in flight")
	check(Link.in_flight_commands()[0]["remaining"] > Tuning.MINING_DELAY, "size adds transit time")
	_run(Tuning.MINING_DELAY)
	check_eq(mission.get_true_state()["position"], start, "still parked while the upload is in flight")
	check_eq(mission.get_true_state()["program_state"], "idle", "program state")
	_run(2.0)
	check_eq(mission.get_true_state()["program_state"], "running", "running after arrival")
	check(mission.get_true_state()["position"] != start, "moving")


func test_live_commands_drive_the_rover_after_the_delay() -> void:
	var start: Vector3 = mission.get_true_state()["position"]
	Link.send({"type": "forward"})
	_run(Tuning.MINING_DELAY - 0.2)
	check_eq(mission.get_true_state()["position"], start, "not yet")
	_run(0.2 + 2.0 * Tuning.MINING_STEP_S)
	check_eq(mission.get_true_state()["position"], start + Vector3(1, 0, 0), "one tile east")


func test_solutions_carry_the_mission_from_4a_to_the_end() -> void:
	for id: String in Tuning.MINING_LEVELS:
		check_eq(mission.level_id(), id, "level")
		mission.upload(MiningWorld.load_level(id)["solution"], "TEST")
		_run(45.0)
	check_eq(results.size(), 1, "finished once")
	if results.size() == 1:
		check_eq(results[0]["ore"], 6, "ore in the result")
		check_eq(results[0]["hits"], 0, "no crashes")
	check_eq(GameState.ore, 6, "ore banked")
	_run(5.0)
	check_eq(GameState.ore, 6, "nothing more happens after the finish")


func test_crash_drops_queued_live_commands() -> void:
	# From the 4a base (2, 6) turn to face west; the third forward hits the map edge.
	for type: String in ["turn_left", "turn_left", "forward", "forward", "forward", "forward"]:
		Link.send({"type": type})
	_run(Tuning.MINING_DELAY + 5.0)
	check_eq(mission.get_true_state()["hull"], Tuning.HULL_MAX - 1, "one crash, not two")


func test_empty_hull_restarts_the_level() -> void:
	Link.send({"type": "turn_left"})
	Link.send({"type": "turn_left"})
	Link.send({"type": "forward"})
	Link.send({"type": "forward"})
	for i in Tuning.HULL_MAX:
		Link.send({"type": "forward"})
		_run(Tuning.MINING_DELAY + 2.0)
	check_eq(mission.get_true_state()["hull"], 0, "hull gone after hitting the edge three times")
	_run(Tuning.MINING_DELAY + Tuning.MINING_RESULT_HOLD_S)
	check_eq(mission.level_id(), "4a", "same level")
	check_eq(mission.get_true_state()["hull"], Tuning.HULL_MAX, "hull restored by the restart")
