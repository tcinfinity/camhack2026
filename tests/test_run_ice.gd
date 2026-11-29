extends "res://tests/TestCase.gd"
## The ice hook in the Run (CB-003 §2), on Polar Rim data only: surfaces on the
## road, commands deferred to the patch exit, the marker and chip, and a battery
## reach that knows about the cold.

const DT := 1.0 / 60.0

var run: Node = null
var _chassis := ""


func before() -> void:
	Link.auto_step = false
	_chassis = Loadout.chassis
	Loadout.set_chassis("scrap_bot")


func after() -> void:
	_free()
	Loadout.set_chassis(_chassis)
	GameState.camera_tier = 1
	Link.reset(0.0)
	Link.auto_step = true
	HUD.set_mode("")


func test_only_the_polar_rim_has_ice() -> void:
	_start("deep_canyon")
	check(run.true_rover().get_script() == RunRover, "plain rover elsewhere")
	check(run._level.surfaces.is_empty() and not run._markers is IceMarkers, "no ice elsewhere")
	_free()
	_start("polar_rim")
	_tick(40.0)
	check(run.true_rover() is IceRover and run._markers is IceMarkers, "ice rover and markers")
	check(not run._level.surfaces.is_empty(), "surfaces placed on the road")


func test_a_command_landing_on_ice_is_marked_at_the_exit_and_waits_until_then() -> void:
	_start("polar_rim")
	_tick(0.5)
	var rover: IceRover = run.true_rover()
	var lane := rover.lane
	# a long patch under where a command sent now arrives
	var exit := rover.distance + rover.speed * Link.delay + 40.0
	run._ice.patches = [{"lane": 1, "start": rover.distance + 2.0, "end": exit, "surface": "ice"}]
	Link.send({"type": "lane_left"})
	run._process(DT)
	var marks: Dictionary = run._markers.predict(Link.displayed_state(),
		Link.link_time - Link.displayed_age())
	var mark: Dictionary = marks.values()[0]
	check(mark["waiting"], "the marker knows it will wait")
	check_near(mark["distance"], exit, 0.01, "marker jumps to the patch exit")
	check_eq(Link.command_states()[0]["cmd"].get("label", ""), IceMarkers.WAITING, "chip")
	_tick(Link.delay + 0.3)
	check_eq(rover.lane, lane, "arrived, still waiting for grip")
	_tick((exit - rover.distance) / rover.speed + 0.5)
	check_eq(rover.lane, lane - 1, "applied at the exit")


func test_the_next_pad_and_the_reach_follow_the_polar_road_and_its_cold() -> void:
	_start("polar_rim")
	var gen := RunGenerator.new("polar_rim", 11, run._level.difficulty)
	var first := -1.0
	while first < 0.0:
		var pads: Array = gen.next_chunk()["pads"]
		if not pads.is_empty():
			first = pads[0]
	check_near(run._endless.next_pad(0.0), first, 0.01, "pad from the polar chunks")
	var state := {"battery": 1.0, "speed_step": 1}
	var warm := RunRover.reach_m(state, float(Loadout.stats()["battery"]))
	check_near(run.reach_m(state), warm / Tuning.POLAR_BATTERY_DRAIN_MULT, 0.5, "shorter in the cold")


func _start(site: String) -> void:
	RunState.begin("prospect", site, 8)
	run = load("res://missions/run/Run.tscn").instantiate()
	run.set_meta("seed", 11)
	tree.root.add_child(run)
	run.true_rover().hull = 99


func _free() -> void:
	if run != null:
		run.free()
		run = null
	RunState.active = false


func _tick(seconds: float) -> void:
	for i in roundi(seconds / DT):
		Link.advance(DT)
		run._physics_process(DT)
		run._process(DT)
