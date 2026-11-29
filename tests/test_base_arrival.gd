extends "res://tests/TestCase.gd"
## The base-arrival beat: once, between the first successful landing and the hub,
## on the bare starting base, sending the player out on the first surface run.

const ID := "base_arrival"

var _main: Node
var _demo := false
var _saved := {}


func before() -> void:
	_demo = GameState.demo_mode
	_saved = SaveGame.snapshot()
	GameState.demo_mode = false
	SaveGame.new_game()


## The runner does not await this, so nothing here waits a frame.
func after() -> void:
	if _main != null:
		_main.free()  # its _exit_tree drops the cutscene
		_main = null
	GameState.demo_mode = _demo
	GameState.results = {}
	SaveGame.restore(_saved)
	Link.reset(0.0)
	HUD.clear()
	HUD.set_mode("")


func _frames(n: int) -> void:
	for i in n:
		await tree.process_frame


func _start(step: String) -> void:
	_main = load("res://Main.tscn").instantiate()
	tree.root.add_child(_main)
	await _frames(3)
	_main._go(step)
	await _frames(20)


## F1 through the current step.
func _skip() -> void:
	_main.skip()
	await _frames(5)


func test_the_beat_is_short_skippable_and_says_why_to_drive() -> void:
	var s := CutsceneScript.load_id(ID)
	check(s != null, "story/cutscenes/base_arrival.json")
	if s == null:
		return
	check(s.duration >= 12.0 and s.duration <= 16.0, "12-16 s (%.1f)" % s.duration)
	check(s.data.get("skippable", false), "skippable on the first viewing")
	check_eq(s.data.get("set"), "base", "on the base")
	var said := ""
	for c: Dictionary in s.data.get("radio", []):
		said += RadioLines.text(c["line"]).to_lower() + " "
	for words: String in ["not much", "for now", "base", "exploring", "materials", "rover",
			"regolith", "uplink pad", "home"]:
		check(words in said, "Houston says '%s'" % words)


func test_the_set_is_the_starting_base_and_a_lander() -> void:
	var base: Node3D = preload("res://cutscenes/sets/BaseSet.gd").build()
	tree.root.add_child(base)
	var world: Node3D = base.get_node("Base")
	for id: String in Buildings.ids():
		var start := int(Buildings.info(id).get("start_tier", 0))
		check_eq(world.state_of(id), "tier%d" % start if start > 0 else "empty", id)
	check(base.get_node_or_null("Lander") != null, "the lander that brought it all")
	base.queue_free()


func test_a_landing_leads_to_the_base_and_then_the_hub_with_the_next_goal() -> void:
	await _start("landing")
	await _skip()
	check_eq(_main.step, "arrival")
	check(Cutscene.is_playing(), "the beat is up")
	await _skip()
	check_eq(_main.step, "globe")
	check(not Cutscene.is_playing())
	check_eq(StoryDirector.next_goal(), "NEXT: drive a surface run")
	check(GameState.story.get("seen_cutscene_" + ID, false), "remembered")


func test_it_plays_only_once() -> void:
	GameState.story["seen_cutscene_" + ID] = true
	await _start("landing")
	await _skip()
	check_eq(_main.step, "globe")
	check(not Cutscene.is_playing())


func test_the_demo_hub_points_at_the_first_run() -> void:
	GameState.demo_mode = true
	await _start("globe")
	var shown := _main.find_children("*", "Label", true, false).filter(
			func(l: Label) -> bool: return l.text == "NEXT: drive a surface run" and l.is_visible_in_tree())
	check_eq(shown.size(), 1)
