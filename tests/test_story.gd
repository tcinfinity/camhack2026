extends "res://tests/TestCase.gd"
## Chapters and story flags (CB-003 §7.2): story/chapters.json and the
## StoryDirector logic. Buildings, readiness and the run are faked.

const Logic := preload("res://story/StoryLogic.gd")

var _story := {}
var _d: StoryLogic
var _started: Array[int] = []
var _tiers := {}
var _ready_for := false
var _run := {"kind": "prospect", "distance": 0.0}


func before() -> void:
	_story = GameState.story.duplicate(true)
	GameState.story = {}
	_d = Logic.new()
	_d.tier_of = func(id: String) -> int: return _tiers.get(id, 0)
	_d.ready_for = func(_boss: String) -> bool: return _ready_for
	_d.last_run = func() -> Dictionary: return _run
	_d.chapter_started.connect(func(n: int) -> void: _started.append(n))


func after() -> void:
	_d.free()
	GameState.story = _story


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


func test_landing_and_the_story_run_open_chapters_1_and_2() -> void:
	_d.on_event("landed")
	check_eq(_d.chapter(), 1)
	check(_d.flag("unlocked_workshop") and _d.flag("unlocked_refinery"))
	check_eq(_d.next_goal(), "NEXT: drive the story run")
	_run = {"kind": "dig", "distance": 0.0}
	_d.on_event("run_finished")
	check_eq(_d.chapter(), 1, "a dig is not the story run")
	_run = {"kind": "story", "distance": 900.0}
	_d.on_event("run_finished")
	check_eq(_d.chapter(), 2)
	check_eq(_started, [1, 2] as Array[int], "each announced once")


func test_distance_adds_up_across_runs() -> void:
	_to_chapter(2)
	_run = {"kind": "prospect", "distance": 3000.0}
	_d.on_event("run_finished")
	check_eq(_d.chapter(), 2, "not far enough yet")
	_d.on_event("run_finished")
	check_eq(_d.chapter(), 3, "6 km in total")


func test_the_whole_arc() -> void:
	_to_chapter(3)
	_d.on_event("shipment_sent")
	check_eq(_d.chapter(), 4)
	_tiers["armoury"] = 1
	_d.on_event("building_built")
	check_eq(_d.chapter(), 5)
	_d.on_event("boss_defeated")
	check_eq(_d.chapter(), 6, "the boss of chapter 5 is The Mirror")
	check(_d.flag("mirror_defeated"))
	_tiers["command_hab"] = 3
	_d.on_event("building_built")
	check_eq(_d.chapter(), 6, "the readiness list is not complete")
	_ready_for = true
	_d.on_event("shipment_arrived")
	check_eq(_d.chapter(), 7)
	check_eq(_d.next_goal(), "NEXT: face The Silence")
	_d.on_event("boss_defeated")
	check(_d.flag("silence_defeated"))
	check_eq(_d.next_goal(), "", "nothing left")
	check_eq(_started, [1, 2, 3, 4, 5, 6, 7] as Array[int])


func test_things_done_early_count_when_their_chapter_comes() -> void:
	_tiers["armoury"] = 1
	_d.on_event("shipment_sent")
	check_eq(_d.chapter(), 0, "chapters stay in order")
	_to_chapter(3)
	check_eq(_d.chapter(), 5, "shipment and Armoury were already done")


func test_chapter_survives_a_save_round_trip() -> void:
	_to_chapter(3)
	GameState.story = JSON.parse_string(JSON.stringify(GameState.story))  # numbers come back as floats
	check_eq(_d.chapter(), 3)
	_d.on_event("shipment_sent")
	check_eq(_d.chapter(), 4)


func _to_chapter(n: int) -> void:
	_d.on_event("landed")
	if n >= 2:
		_run = {"kind": "story", "distance": 0.0}
		_d.on_event("run_finished")
	if n >= 3:
		_run = {"kind": "prospect", "distance": 6000.0}
		_d.on_event("run_finished")
