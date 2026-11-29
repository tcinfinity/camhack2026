extends "res://tests/TestCase.gd"
## The --demo cuts of the two ends of the tour: the launch starts in the asteroid
## field with the delay already there, and The Silence is a short fight that
## cannot be lost and stops, mid-fight, on "To be continued".

const ARENA := preload("res://bosses/silence/SilenceArena.tscn")
const Fight := preload("res://bosses/silence/SilenceFight.gd")
const DT := 1.0 / 30.0

var _saved := {}
var _arena: Mission
var _result := {}


func before() -> void:
	_saved = SaveGame.snapshot()
	SaveGame.new_game()
	_result = {}


func after() -> void:
	if _arena != null:
		_arena.free()
		_arena = null
	Link.auto_step = true
	SaveGame.restore(_saved)
	Link.reset(0.0)
	HUD.clear()
	HUD.set_mode("")


func _open(autoplay: bool) -> void:
	Link.auto_step = false
	_arena = ARENA.instantiate()
	_arena.set_meta("demo_cut", true)
	_arena.autoplay = autoplay
	_arena.finished.connect(func(r: Dictionary) -> void: _result = r)
	tree.root.add_child(_arena)
	_arena.set_physics_process(false)
	_arena.set_process(false)
	_arena.find_child("DemoCut", false, false).set_physics_process(false)


## Plays the arena by hand; returns {seconds, phases seen, waves warned, hull_min}.
func _play(limit: float) -> Dictionary:
	var seen := {"seconds": 0.0, "phases": [], "waves": 0, "hull_min": 99}
	var volleys := {}
	var cut: Node = _arena.find_child("DemoCut", false, false)
	var from := Link.now
	while _result.is_empty() and Link.now - from < limit:
		Link.advance(DT)
		if not cut.is_done():
			_arena._physics_process(DT)
			cut._physics_process(DT)
		_arena._process(DT)
		cut._process(DT)
		var phase: int = _arena.fight.phase
		if phase not in seen["phases"]:
			seen["phases"].append(phase)
		for s in _arena.fight.hazards.strikes():
			if s["kind"] == "wave":
				volleys[s["t"]] = true
		seen["hull_min"] = mini(seen["hull_min"], _arena.fight.rover.hull)
	seen["seconds"] = Link.now - from
	seen["waves"] = volleys.size()
	return seen


func test_the_cut_shows_missiles_a_shockwave_and_sync_then_stops() -> void:
	_open(true)
	var seen := _play(80.0)
	check_eq(_result.get("reason"), "demo_cut", "stopped mid-fight")
	check(not _result.get("won", true), "not won")
	check_eq(seen["phases"], [Fight.BOMBARDMENT, Fight.SYNC], "no static or surge")
	check_eq(_arena.fight.nodes, 0, "Earth's missiles took the nodes")
	check(seen["waves"] >= 1, "a shockwave to jump")
	check(_arena.fight.core_hits > 0, "the core still stands")
	check(seen["seconds"] >= 24.0 and seen["seconds"] <= 46.0, "%.1f s" % seen["seconds"])


## A person who never touches a key still gets the ending.
func test_the_cut_cannot_be_lost() -> void:
	_open(false)
	var seen := _play(80.0)
	check_eq(_result.get("reason"), "demo_cut")
	check(seen["hull_min"] >= 1, "hull %d" % seen["hull_min"])
	check(Fight.SYNC in seen["phases"], "sync comes anyway")
	check(seen["seconds"] <= 50.0, "%.1f s" % seen["seconds"])


func test_the_demo_launch_starts_in_the_field_with_the_delay_on() -> void:
	var demo := GameState.demo_mode
	GameState.demo_mode = true
	var launch: Mission = load("res://missions/launch/Launch.tscn").instantiate()
	launch.set_meta("demo_cut", true)
	tree.root.add_child(launch)
	check_eq(launch._phase, "field", "no pad, ascent or burn")
	check_near(Link.delay, Tuning.LAUNCH_DELAY_FIELD, 0.01, "late from the first second")
	launch.free()
	GameState.demo_mode = demo


func _shown_words(cut: Node) -> String:
	var said := ""
	for l: Label in cut.find_children("*", "Label", true, false):
		var node: Node = l
		while node != cut and not node.is_queued_for_deletion():
			node = node.get_parent()
		if node == cut:
			said += l.text + "\n"
	return said


## The theme's turn is said in big words, briefly, without stopping the fight.
func test_in_sync_is_announced_large_then_cleared() -> void:
	_open(true)
	var cut: Node = _arena.find_child("DemoCut", false, false)
	check(_shown_words(cut) == "", "nothing over the bombardment: %s" % _shown_words(cut))
	_arena.fight.skip_to(Fight.SYNC)
	cut._physics_process(DT)
	check(StoryText.text("titles", "in_sync") in _shown_words(cut), "IN SYNC")
	cut._process(Tuning.SILENCE_DEMO_TITLE_S + 0.1)
	check(_shown_words(cut) == "", "and gone")
