extends "res://tests/TestCase.gd"
## CB-005 §8: the first dig, in the L1 cave, is taught in five beats.

const DigTeach := preload("res://missions/dig/DigTeach.gd")
const DT := 1.0 / 60.0
const IDS: Array[String] = ["dig_teach_delay", "dig_teach_late", "dig_teach_map",
	"dig_teach_seam", "dig_teach_hazards"]

var dig: Node = null
var beats: Array[String] = []
var ringed: Array[bool] = []
var _story := {}
var _demo := false


func before() -> void:
	_demo = GameState.demo_mode
	_story = GameState.story.duplicate(true)
	GameState.demo_mode = false
	GameState.sites["deep_canyon"].erase("dig")
	Link.auto_step = false
	beats = []
	ringed = []


func after() -> void:
	if dig != null:
		dig.free()
		dig = null
	HUD.clear()
	HUD.set_mode("")
	tree.paused = false
	RunState.active = false
	GameState.story = _story
	GameState.demo_mode = _demo
	Link.reset(0.0)
	Link.auto_step = true


func test_only_the_dig_after_the_tutorial_run_is_taught() -> void:
	check(not DigTeach.wanted({}, false), "an ordinary dig")
	check(DigTeach.wanted({"teach_first_dig": true}, false), "after the tutorial run")
	check(not DigTeach.wanted({"teach_first_dig": true}, true), "never in --demo")
	for id: String in IDS:
		check(StoryText.text("teach", id) != id, id + ": written")


## The beats wait for what they talk about: the first move, the seam in sight, the
## first lumenite aboard.
func test_each_beat_waits_for_what_it_teaches() -> void:
	GameState.story["teach_first_dig"] = true
	await _start()
	_tick(4.0)
	check_eq(beats, IDS.slice(0, 2), "the delay, before anything is pressed")
	check_eq(Link.delay, Tuning.DIG_TUTORIAL_DELAY)
	dig.send("east")
	_tick(4.0)
	check_eq(beats, IDS.slice(0, 3), "then the sonar, once it has moved")
	# Drive along the cave to the seam's side: what the level's program does.
	for op: String in ["east", "east", "east", "east"]:
		dig.send(op)
	for op: String in ["south", "south", "south", "east"]:
		dig.send(op)
	_tick(10.0)
	check_eq(beats, IDS.slice(0, 4), "the seam, once sonar has it")
	dig.send("east")
	dig.send("extract")
	_tick(10.0)
	check_eq(beats, IDS, "and the hazards with lumenite aboard")
	check_eq(ringed.count(true), IDS.size(), "each one rings something: %s" % [ringed])
	check(not GameState.story.has("teach_first_dig"), "not again")


func test_the_tutorial_is_titled() -> void:
	GameState.story["teach_first_dig"] = true
	await _start()
	_tick(0.2)
	var state: Dictionary = dig.hud_state()
	check_eq(state["site_title"], "Tutorial")
	check_eq(state["program_locked"], true)


func test_an_ordinary_dig_is_not_paused() -> void:
	GameState.story.erase("teach_first_dig")
	await _start()
	_tick(8.0)
	check_eq(beats, [] as Array[String], "no lessons")


func _start() -> void:
	RunState.active = false
	dig = load("res://missions/dig/Dig.tscn").instantiate()
	tree.root.add_child(dig)
	await tree.process_frame   # the editor lays itself out
	await tree.process_frame


func _tick(seconds: float) -> void:
	for i in roundi(seconds / DT):
		Link.advance(DT)
		dig._physics_process(DT)
		dig._process(DT)
		if HUD.is_teaching():
			beats.append(dig.teach().current_id)
			ringed.append(HUD.teach_rect("world").has_area())
			HUD._teach.proceed()
