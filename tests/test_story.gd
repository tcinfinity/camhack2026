extends "res://tests/TestCase.gd"
## Chapters and story flags (CB-003 §7.2): story/chapters.json and the
## StoryDirector. Buildings, readiness and the run are faked.

const Logic := preload("res://autoload/StoryDirector.gd")

var _story := {}
var _chapter := 1
var _save := {}
var _d: Logic
var _started: Array[int] = []
var _tiers := {}
var _ready_for := false
var _run := {"kind": "prospect", "distance": 0.0}


func before() -> void:
	_story = GameState.story.duplicate(true)
	_save = SaveGame.snapshot()
	_chapter = GameState.chapter
	GameState.story = {}
	GameState.chapter = 1
	_tiers = {}
	_ready_for = false
	_d = Logic.new()
	_d.tier_of = func(id: String) -> int: return _tiers.get(id, 0)
	_d.ready_for = func(_boss: String) -> bool: return _ready_for
	_d.last_run = func() -> Dictionary: return _run
	_d.chapter_started.connect(func(n: int) -> void: _started.append(n))


func after() -> void:
	_d.free()
	SaveGame.restore(_save)
	GameState.story = _story
	GameState.chapter = _chapter


func test_seven_chapters_in_order_with_goals() -> void:
	var list := _d.chapters()
	check_eq(list.size(), 7)
	for i in list.size():
		check_eq(int(list[i]["n"]), i + 1, "numbered in order")
		check(str(list[i]["goal"]).begins_with("NEXT: "), "chapter %d says what to do" % (i + 1))
	check_eq(list[1]["cutscene"], "first_solkin", "chapter 2 is the meeting")
	check_eq(_d.next_goal(), "NEXT: land on Mars")


func test_flags_are_kept_in_the_save() -> void:
	check(not _d.flag("x"))
	_d.set_flag("x")
	check(_d.flag("x"))
	check(GameState.story.get("x", false), "in GameState.story, which SaveGame stores")


func test_landing_and_a_surface_run_open_chapters_1_and_2() -> void:
	_d.on_event("landed")
	check_eq(GameState.chapter, 1)
	check(_d.flag("unlocked_workshop") and _d.flag("unlocked_refinery"))
	check_eq(_d.next_goal(), "NEXT: drive a surface run")
	_run = {"kind": "dig", "distance": 0.0}
	_d.on_event("run_finished")
	check_eq(GameState.chapter, 1, "a dig is not a surface run")
	_run = {"kind": "prospect", "distance": 900.0}  # what the hub flow drives
	_d.on_event("run_finished")
	check_eq(GameState.chapter, 2)
	check_eq(_started, [1, 2] as Array[int], "each announced once")


func test_distance_adds_up_across_runs() -> void:
	_to_chapter(2)
	_run = {"kind": "prospect", "distance": 3000.0}
	_d.on_event("run_finished")
	check_eq(GameState.chapter, 2, "not far enough yet")
	_d.on_event("run_finished")
	check_eq(GameState.chapter, 3, "6 km in total")


func test_the_whole_arc() -> void:
	_to_chapter(3)
	_d.on_event("shipment_sent")
	check_eq(GameState.chapter, 4)
	_tiers["armoury"] = 1
	_d.on_event("building_built")
	check_eq(GameState.chapter, 5)
	_d.on_event("boss_defeated")
	check_eq(GameState.chapter, 6, "the boss of chapter 5 is The Mirror")
	check(_d.flag("mirror_defeated"))
	_tiers["command_hab"] = 3
	_d.on_event("building_built")
	check_eq(GameState.chapter, 6, "the readiness list is not complete")
	_ready_for = true
	_d.on_event("shipment_arrived")
	check_eq(GameState.chapter, 7)
	check_eq(_d.next_goal(), "NEXT: face The Silence")
	_d.on_event("boss_defeated")
	check(_d.flag("silence_defeated"))
	check_eq(_d.next_goal(), "", "nothing left")
	check_eq(_started, [1, 2, 3, 4, 5, 6, 7] as Array[int])


func test_things_done_early_count_when_their_chapter_comes() -> void:
	_tiers["armoury"] = 1
	_d.on_event("shipment_sent")
	check_eq(GameState.chapter, 1, "chapters stay in order")
	check(_started.is_empty(), "nothing before the landing")
	_to_chapter(3)
	check_eq(GameState.chapter, 5, "shipment and Armoury were already done")


func test_landing_twice_announces_chapter_1_once() -> void:
	_d.on_event("landed")
	_d.on_event("landed")
	check_eq(_started, [1] as Array[int])


func test_the_story_survives_a_save_round_trip() -> void:
	_to_chapter(2)
	_run = {"kind": "prospect", "distance": 3000.0}
	_d.on_event("run_finished")
	var snap: Dictionary = JSON.parse_string(JSON.stringify(SaveGame.snapshot()))
	GameState.story = {}
	GameState.chapter = 1
	SaveGame.restore(snap)
	check_eq(GameState.chapter, 2)
	_d.on_event("run_finished")
	check_eq(GameState.chapter, 3, "the distance came back too")


func test_the_autoload_answers_for_a_new_game() -> void:
	var story: Node = tree.root.get_node("StoryDirector")
	check_eq(story.next_goal(), "NEXT: land on Mars")


func test_every_chapter_has_its_next_goal() -> void:
	var goals: Array[String] = [_d.next_goal()]
	_d.chapter_started.connect(func(_n: int) -> void: goals.append(_d.next_goal()))
	_to_chapter(3)
	_d.on_event("shipment_sent")
	_tiers["armoury"] = 1
	_d.on_event("building_built")
	_d.on_event("boss_defeated")
	_tiers["command_hab"] = 3
	_ready_for = true
	_d.on_event("building_built")
	_d.on_event("boss_defeated")
	goals.append(_d.next_goal())
	check_eq(goals, [
		"NEXT: land on Mars",
		"NEXT: drive a surface run",
		"NEXT: drive 5 km in total",
		"NEXT: build the Return Launcher and send a canister home",
		"NEXT: build the Armoury",
		"NEXT: drive off the Echo on the ridge",
		"NEXT: raise the Command Hab to tier 3 and finish the readiness list",
		"NEXT: face The Silence",
		"",
	] as Array[String])


func test_every_building_gate_can_be_met() -> void:
	var from_earth := ["relay_satellite", "precision_optics"]  # shipments set these (WS-6)
	var given := {}
	for c: Dictionary in _d.chapters():
		for f: String in c.get("sets", []):
			given[f] = int(c["n"])
		for id: String in c.get("unlocks", []):
			given["unlocked_" + id] = int(c["n"])
	var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/buildings.json"))
	for id: String in table:
		for tier: Dictionary in table[id]["tiers"]:
			if tier.has("flag"):
				check(tier["flag"] in from_earth or given.has(tier["flag"]), "%s waits for %s" % [id, tier["flag"]])
	_to_chapter(3)
	check(_d.flag("unlocked_armoury"), "chapter 3 opens the Armoury")
	check(not _d.flag("unlocked_greenhouse") and not _d.flag("unlocked_sensor_mast_t2"))
	_d.on_event("shipment_sent")
	check(_d.flag("unlocked_greenhouse") and _d.flag("unlocked_sensor_mast_t2"), "chapter 4's gifts")
	check(_d.flag("greenhouse_gift"), "the older name, still read until #152 lands")


func test_the_label_shows_the_goal_and_hides_when_there_is_none() -> void:
	var label: Label = load("res://story/NextGoal.tscn").instantiate()
	tree.root.add_child(label)
	var before_chapter := GameState.chapter
	check_eq(label.text, "NEXT: land on Mars", "from the StoryDirector autoload")
	check(label.visible)
	GameState.story["landed"] = true
	await tree.process_frame
	await tree.process_frame
	check_eq(label.text, "NEXT: drive a surface run", "it follows the story")
	GameState.chapter = 7
	GameState.story["silence_defeated"] = true
	await tree.process_frame
	await tree.process_frame
	check(not label.visible, "hidden once the story is over")
	check_eq(GameState.chapter, 7, "it only reads")
	GameState.chapter = before_chapter
	label.queue_free()


func _to_chapter(n: int) -> void:
	_d.on_event("landed")
	if n >= 2:
		_run = {"kind": "prospect", "distance": 0.0}
		_d.on_event("run_finished")
	if n >= 3:
		_run = {"kind": "prospect", "distance": 6000.0}
		_d.on_event("run_finished")
