extends "res://tests/TestCase.gd"
## After each of the first runs the hub says what was banked and what it can
## now build (or how far short the next building is).

const Debrief := preload("res://story/RunDebrief.gd")
const Sieve := preload("res://data/Sieve.gd")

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
		_main.free()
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


## What the results screen earns, then the debrief for it.
func _run(banked: int) -> Dictionary:
	Economy.earn(Sieve.process(banked, "deep_canyon", 0))
	return Debrief.take({"banked": banked, "site_id": "deep_canyon"})


func test_a_small_haul_says_how_far_short_the_workshop_is() -> void:
	var d := _run(10)
	check_eq(d.get("line"), "debrief_short_1")
	check_eq(d.get("banked"), "Banked: +6 iron · +2 ice · +2 lumenite")
	check_eq(d.get("build"), "Next build: Workshop · 24 more iron")


func test_enough_in_store_names_the_building_and_what_it_opens() -> void:
	Economy.earn({"iron": 30})
	var d := _run(10)
	check_eq(d.get("line"), "debrief_ready_workshop")
	check_eq(d.get("build"), "Ready to build: Workshop (BASE tab) · Prospector chassis and the trench shovel")


func test_with_the_workshop_started_it_moves_to_the_refinery() -> void:
	Economy.earn({"iron": 60, "ice": 20})
	Buildings.build("workshop")
	check_eq(_run(10).get("line"), "debrief_ready_refinery")


func test_nothing_banked_says_to_bank() -> void:
	var d := _run(0)
	check_eq(d.get("line"), "debrief_nothing")
	check_eq(d.get("banked"), "Banked: nothing")


func test_only_the_first_three_runs() -> void:
	var lines := []
	for i in 4:
		lines.append(Debrief.take({"banked": 1, "site_id": "deep_canyon"}).get("line", ""))
	check_eq(lines, ["debrief_short_1", "debrief_short_2", "debrief_short_3", ""])


func test_every_line_is_written() -> void:
	for id: String in Debrief.line_ids():
		check(RadioLines.text(id) != id, "radio.json has " + id)


func test_the_hub_after_a_run_shows_it_once() -> void:
	_main = load("res://Main.tscn").instantiate()
	tree.root.add_child(_main)
	await _frames(3)
	GameState.story["seen_cutscene_first_solkin"] = true
	_main._go("globe")
	await _frames(3)
	check(_main.find_child("RunDebrief", true, false) == null, "nothing before a run")
	_main._screen.select("deep_canyon")
	_main._screen.confirm("run")
	await _frames(3)
	_main._screen.confirm()
	await _frames(3)
	RunState.scoop(8)
	_main._mission.finish(RunState.finish("returned"))
	await _frames(3)
	_main.skip()  # past the results
	await _frames(5)
	var shown: Node = _main.find_child("RunDebrief", true, false)
	check(shown != null and shown.visible, "on the hub")
	_main._go("globe")
	await _frames(3)
	check(_main.find_child("RunDebrief", true, false) == null, "not again")
