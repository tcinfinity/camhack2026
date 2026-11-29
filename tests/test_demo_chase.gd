extends "res://tests/TestCase.gd"
## CB-004 §4: --demo goes run -> chase -> cliffhanger -> The Silence, and normal
## play reaches the chase from the hub once the first Echo chapter has started. A
## bare Mission stands in for the chase (the soak plays the real one) (WS-1).

var _main: Node
var _demo := false
var _saved := {}


func before() -> void:
	_demo = GameState.demo_mode
	_saved = SaveGame.snapshot()
	GameState.demo_mode = true
	SaveGame.new_game()
	_main = load("res://Main.tscn").instantiate()
	tree.root.add_child(_main)
	var mission := Mission.new()
	mission.name = "Chase"
	var scene := PackedScene.new()
	scene.pack(mission)
	mission.free()
	_main._scenes["chase"] = scene


## No await here: the runner does not wait for after().
func after() -> void:
	_main.free()  # skips any cutscene it started
	tree.paused = false
	GameState.demo_mode = _demo
	GameState.results = {}
	SaveGame.restore(_saved)
	Link.reset(0.0)
	HUD.clear()
	HUD.set_mode("")


func _frames(n: int) -> void:
	for i in n:
		await tree.process_frame


func _go(step: String) -> void:
	await _frames(3)
	_main._go(step)
	await _frames(3)


## The hub plays the chapter cutscenes over itself (#188): see them off, as a
## player must before reaching the hub's buttons.
func _dismiss_cutscenes() -> void:
	for i in 4:
		Cutscene.skip_all()
		await _frames(4)


func _skip() -> void:
	_main.skip()
	await _frames(8)


func _finish_chase(reason: String) -> void:
	_main._mission.finish({"kind": "chase", "reason": reason, "time": 35.0, "hits": 0})
	await _frames(5)


func _chase_button() -> Button:
	return _main._screen.find_child("Chase", true, false)


func test_the_demo_goes_chase_then_cliffhanger_then_the_silence() -> void:
	await _go("chase")
	await _finish_chase("destroyed")
	check_eq(_main.step, "cliffhanger", "no back-safe page")
	check(tree.root.get_node_or_null("Cutscene_cliffhanger_demo") != null, "the cutscene is up")
	await _skip()
	check_eq(_main.step, "silence", "the fight is the end")
	check(_main.mission().has_meta("demo_cut"), "the short cut of it")
	check(not tree.paused, "unpaused")
	await _skip()
	check_eq(_main.step, "end", "then the end card")
	var rows := ""
	for l: Label in _main.find_children("*", "Label", true, false):
		rows += l.text + "\n"
	check(StoryCards.lines("end")[0] in rows, "the closing lines")
	check(not "CHASE" in rows and not "WALL CLOCK" in rows, "no stats table on the demo's end card")


func test_the_demo_ends_with_the_cliffhanger_even_if_it_got_away() -> void:
	for reason: String in ["escaped", "caught"]:
		await _go("chase")
		await _finish_chase(reason)
		check_eq(_main.step, "cliffhanger")
		check(tree.root.get_node_or_null("Cutscene_cliffhanger_away_demo") != null,
			reason + ": the one with no wreck")
		check(tree.root.get_node_or_null("Cutscene_cliffhanger_demo") == null, reason)
		await _skip()
		check_eq(_main.step, "silence", reason)


## #215 5: the road and the sounds are made ahead of the chase (while the results
## are up; in --demo, which has none, during the landing).
func test_the_chase_is_got_ready_ahead() -> void:
	ChaseArena._mesh = null
	ChaseArena._arrays = []
	ChaseSfx._streams.clear()
	await _go("landing")
	var warm: Node = _main.find_child("ChaseWarm", true, false)
	check(warm != null, "nothing warming")
	if warm == null:
		return
	var drawn: Array = warm.find_children("*", "Node3D", true, false)
	for kind: String in ["Pursuer", "ChaseBlast", "ChaseHit", "ChaseStrikeMarker"]:
		check(drawn.any(func(n: Node) -> bool:
			return (n.get_script() as Script) != null and n.get_script().get_global_name() == kind),
			kind + " is not drawn ahead of time")
	warm.finish()
	check(not ChaseArena._arrays.is_empty() or ChaseArena._mesh != null, "the road")
	for id: String in ChaseSfx.IDS:
		check(ChaseSfx._streams.has(id), id + " is not made")


func test_the_hub_offers_the_chase_from_the_first_echo_chapter() -> void:
	GameState.demo_mode = false
	await _go("globe")
	check(_chase_button() == null, "chapter 1")
	GameState.chapter = 3
	await _go("globe")
	await _dismiss_cutscenes()
	_chase_button().pressed.emit()
	await _frames(3)
	check_eq(_main.step, "chase")
	await _finish_chase("destroyed")
	check_eq(_main.step, "results:chase", "home safe first")
	check(_main._screen is ResultsScreen and _main._screen.find_child("ChaseTalk", true, false) != null,
		"the back-safe page, with Houston")
	await _skip()
	check_eq(_main.step, "cliffhanger")
	await _skip()
	check_eq(_main.step, "globe", "back to the hub")
	check(_chase_button() == null, "won: not offered again")


func test_a_lost_chase_returns_to_the_hub_to_try_again() -> void:
	GameState.demo_mode = false
	StoryDirector.set_flag("landed")  # else the hub's landing restarts chapter 1
	GameState.chapter = 3
	await _go("chase")
	await _finish_chase("caught")
	check_eq(_main.step, "globe")
	check(_chase_button() != null)


func test_the_demo_hub_never_offers_it() -> void:
	GameState.chapter = 3
	await _go("globe")
	check(_chase_button() == null)


func test_normal_play_goes_from_the_results_to_the_hub() -> void:
	GameState.demo_mode = false
	await _go("results:run")
	await _skip()
	check_eq(_main.step, "globe")
