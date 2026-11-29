extends "res://tests/TestCase.gd"
## CB-005 §2: the first surface run, an authored tutorial with pause-and-teach
## beats. Stepped by hand; DemoPilot drives.

const DT := 1.0 / 60.0
const CONTROLS: Array[String] = ["run_lanes", "run_speed", "run_crater", "run_soil",
	"run_powerup", "run_pad", "run_falling", "run_mixed"]
## Everything an introducing beat points at has the road to itself this far.
const ALONE_M := 40.0

var run: Node = null
var result := {}
var done := false
var beats: Array[String] = []
var _demo := false
var _story := {}


func before() -> void:
	_demo = GameState.demo_mode
	_story = GameState.story.duplicate(true)
	Link.auto_step = false
	GameState.demo_mode = false
	beats = []


func after() -> void:
	_free()
	HUD.clear()
	HUD.set_mode("")
	tree.paused = false
	RunState.active = false
	GameState.story = _story
	GameState.demo_mode = _demo
	GameState.camera_tier = 1
	Link.reset(0.0)
	Link.auto_step = true


func test_one_beat_for_each_control_and_hazard_each_with_its_words() -> void:
	var tutorial := RunTutorial.new(false)
	var ids: Array[String] = []
	for beat: Dictionary in tutorial.beats:
		ids.append(str(beat["id"]))
		check(StoryText.text("teach", beat["id"]) != beat["id"], "%s: in teach.json" % beat["id"])
	check_eq(ids, CONTROLS, "beats in order")
	var types := {}
	for hazard: Dictionary in tutorial.level.hazards:
		types[hazard["type"]] = true
	check(types.has("rock") and types.has("crater") and not types.has("lava"), "hazards: %s" % [types])
	check(tutorial.level.events.any(func(e: Dictionary) -> bool: return e["type"] == "falling_rock"),
		"a falling asteroid")
	check(not tutorial.level.events.any(func(e: Dictionary) -> bool: return e["type"] == "eruption"),
		"no volcano on this map")
	check(tutorial.level.pickups.all(func(p: Dictionary) -> bool: return p["type"] == "powerup"),
		"no ore crystals or crates: only iron is scooped")


func test_every_line_of_the_tutorial_is_voiced() -> void:
	var voiced := {}
	for line: Dictionary in load("res://story/VoiceSources.gd").collect():
		voiced[line["id"]] = true
	for demo: bool in [false, true]:
		for beat: Dictionary in RunTutorial.new(demo).beats:
			check(voiced.has("teach:%s" % beat["id"]), "%s is voiced" % beat["id"])
	check(voiced.has("radio:run_tutorial_start") and voiced.has("radio:run_cave"), "the radio lines")


func test_each_lesson_comes_in_time_and_alone() -> void:
	var tutorial := RunTutorial.new(false)
	var top: float = Tuning.RUN_SPEEDS[Tuning.RUN_START_STEP]
	var things := _things(tutorial.level)
	for beat: Dictionary in tutorial.beats:
		var focus := str(beat.get("focus", ""))
		if focus == "":
			continue
		var ahead := things.filter(func(t: Dictionary) -> bool:
			return t["type"] == focus and t["at"] > beat["at"])
		if ahead.is_empty():
			check(false, "%s: no %s ahead of it" % [beat["id"], focus])
			continue
		var at: float = ahead[0]["at"]
		check(at - beat["at"] >= top * (Link.delay + 2.0), "%s: %.0f m to react" % [beat["id"], at - beat["at"]])
		var crowd := things.filter(func(t: Dictionary) -> bool:
			return t["hazard"] and absf(t["at"] - at) < ALONE_M)
		check_eq(crowd.size(), 1 if ahead[0]["hazard"] else 0, "%s: alone on the road" % beat["id"])


func test_demo_cut_has_at_most_two_beats() -> void:
	var tutorial := RunTutorial.new(true)
	check(tutorial.beats.size() >= 1 and tutorial.beats.size() <= 2, "%d beats" % tutorial.beats.size())
	for beat: Dictionary in tutorial.beats:
		check(StoryText.text("teach", beat["id"]) != beat["id"], "%s: in teach.json" % beat["id"])


func test_beats_fire_once_each_in_order() -> void:
	var tutorial := RunTutorial.new(false)
	check(tutorial.due(0.0).is_empty(), "nothing at the start line")
	check_eq(tutorial.due(10000.0).get("id"), CONTROLS[0], "first first")
	check_eq(tutorial.due(10000.0).get("id"), CONTROLS[1], "one at a time")
	for i in CONTROLS.size():
		tutorial.due(10000.0)
	check(tutorial.due(10000.0).is_empty(), "no repeats")


func test_a_crater_must_be_jumped() -> void:
	var level := RunLevel.endless("test")
	level.append_chunk({"slope": 0.0, "length": 200.0,
		"hazards": [{"type": "crater", "lanes": [0, 1, 2], "at": 40.0}]})
	var course := RunCourse.new()
	tree.root.add_child(course)
	course.build(level, 200.0)
	for jumps: bool in [false, true]:
		var rover := RunRover.new()
		rover.level = level
		while rover.distance < 60.0:
			if jumps and rover.distance > 36.0 and rover.distance < 37.0:
				rover.apply({"type": "jump"})
			var from := rover.distance
			rover.step(DT)
			course.collide(rover, from)
		check_eq(rover.hull, Tuning.HULL_MAX if jumps else Tuning.HULL_MAX - 1, "jumped %s" % jumps)
		course.rewind(0.0)
	check(RunCourse.label(course.items[0]).begins_with("CRATER"), "labelled")
	course.free()


func test_a_good_driver_gets_to_the_end_with_iron_aboard_and_every_lesson() -> void:
	_start()
	check(run.is_tutorial(), "the tutorial")
	check(run._endless == null and run._cargo != null, "authored road, with cargo")
	var pilot := _pilot()
	_tick(200.0, pilot)
	check(done, "finished at %.0f of %.0f m" % [run.true_rover().distance, run._end])
	check_eq(beats, CONTROLS, "every lesson shown")
	check_eq(run._hits, 0, "no hits")
	check_eq(result.get("reason"), "returned", "reason")
	check_eq(result.get("kind"), "prospect", "sieved like any surface run")
	check(result.get("tutorial", false), "marked")
	check(int(result.get("banked", 0)) > 0 and int(result.get("lost", 0)) == 0, "all iron kept: %s" % result)
	check(GameState.story.get("teach_first_dig", false), "the dig it leads to will be taught")


func test_a_wreck_restarts_at_a_checkpoint() -> void:
	_start()
	run.true_rover().hull = 1
	run._shown_hull = 1
	_tick(95.0 / Tuning.RUN_SPEEDS[Tuning.RUN_START_STEP] + Tuning.RUN_RESTART_S + 1.0)  # into a rock
	check(not done, "the run goes on")
	check_eq(run._hits, 1, "one hit seen")
	check_eq(run.true_rover().hull, run._hull_max, "hull restored")
	check(run.true_rover().distance < 95.0, "back before the rock")


func test_the_demo_cut_takes_about_twenty_three_seconds() -> void:
	GameState.demo_mode = true
	_start()
	_tick(80.0, _pilot())
	check(done, "ended by itself")
	check_eq(run._hits, 0, "no hits")
	check_near(float(result.get("time", 0.0)), 23.0, 3.0, "seconds")
	check(beats.size() >= 1 and beats.size() <= 2, "beats %s" % [beats])
	check(int(result.get("banked", 0)) > 0, "something banked")


func test_a_teach_beat_can_ring_something_in_the_world() -> void:
	HUD.set_mode("run")
	HUD.teach_focus = func() -> Rect2: return Rect2(10, 20, 30, 40)
	check_eq(HUD.teach_rect("world"), Rect2(10, 20, 30, 40), "the mission's rect")
	HUD.clear()
	check(not HUD.teach_rect("world").has_area(), "dropped with the mission")


func test_it_ends_at_a_cave_mouth_the_track_runs_into() -> void:
	_start()
	var mine: Node3D = run._feed.world.find_child("MineEntrance", true, false)
	var cave: Node3D = run._feed.world.find_child("CaveEntrance", true, false)
	check(mine != null and not mine.visible, "no built mine")
	if cave == null:
		check(false, "no cave")
		return
	check(-cave.position.z > run._end + 6.0, "the rover stops outside it")
	var face: MeshInstance3D = cave.get_node("Face")
	var lanes := Tuning.RUN_LANES * Tuning.RUN_LANE_WIDTH * 0.5
	var box := face.mesh.get_aabb()
	check(box.size.x > 40.0 and box.size.y > 15.0, "a cliff: %s" % box)
	var blocked := 0
	for v: Vector3 in face.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if absf(v.x) < lanes and v.y > -0.5 and v.y < 3.5:
			blocked += 1
	check_eq(blocked, 0, "the mouth clears every lane")


# --- helpers ---------------------------------------------------------------------

## Everything on the road, by distance: {type, at, hazard}.
func _things(level: RunLevel) -> Array:
	var out := []
	for h: Dictionary in level.hazards:
		out.append({"type": h["type"], "at": float(h["at"]), "hazard": true})
	for e: Dictionary in level.events:
		out.append({"type": e["type"], "at": float(e["at"]), "hazard": true})
	for p: Dictionary in level.pickups:
		out.append({"type": p["type"], "at": float(p["at"]), "hazard": false})
	for p: Dictionary in level.patches:
		out.append({"type": "patch", "at": float(p["at"]), "hazard": false})
	for at: float in level.pads:
		out.append({"type": "pad", "at": at, "hazard": false})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["at"] < b["at"])
	return out


func _start() -> void:
	done = false
	result = {}
	RunState.active = false
	run = load("res://missions/run/Run.tscn").instantiate()
	run.set_meta("tutorial", true)
	run.finished.connect(func(r: Dictionary) -> void:
		result = r
		done = true)
	tree.root.add_child(run)


func _pilot() -> DemoPilot:
	var pilot := DemoPilot.new()
	pilot.mission = run
	pilot.kind = "run"
	pilot.set_physics_process(false)
	run.add_child(pilot)
	return pilot


func _free() -> void:
	if run != null:
		run.free()
		run = null


func _tick(seconds: float, pilot: DemoPilot = null) -> void:
	for i in roundi(seconds / DT):
		if done:
			return
		if pilot != null:
			pilot._physics_process(DT)
		Link.advance(DT)
		run._physics_process(DT)
		run._process(DT)
		if HUD.is_teaching():
			beats.append(run.tutorial().current_id)
			HUD._teach.proceed()
