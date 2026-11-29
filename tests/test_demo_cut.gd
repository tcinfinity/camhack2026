extends "res://tests/TestCase.gd"
## The --demo cut to fit a 3 minute slot: no card, hub, loadout or results pages,
## a short base arrival and a cliffhanger that names nobody new. Normal play
## keeps every step.

const MainScript := preload("res://Main.gd")

var _demo := false
var _main: Node


func before() -> void:
	_demo = GameState.demo_mode
	GameState.results = {}
	_main = MainScript.new()  # never in the tree: only its flow is asked


func after() -> void:
	_main.free()
	GameState.demo_mode = _demo
	GameState.results = {}


func test_the_demo_goes_straight_from_mission_to_mission() -> void:
	GameState.demo_mode = true
	GameState.results["run"] = {"kind": "prospect"}
	check_eq(_main._after("launch"), "landing", "no card")
	check_eq(_main._after("landing"), "arrival")
	check_eq(_main._after("arrival"), "run", "no globe or loadout")
	check_eq(_main._after("run"), "chase", "no sieving")
	for reason: String in ["destroyed", "escaped", "caught"]:
		GameState.results["chase"] = {"reason": reason}
		check_eq(_main._after("chase"), "cliffhanger", reason)


func test_normal_play_keeps_every_step() -> void:
	GameState.demo_mode = false
	GameState.results["run"] = {"kind": "prospect"}
	GameState.results["chase"] = {"reason": "destroyed"}
	check_eq(_main._after("launch"), "card:after_launch")
	check_eq(_main._after("arrival"), "globe")
	check_eq(_main._after("run"), "results:run")
	check_eq(_main._after("chase"), "results:chase")


func test_the_demo_plays_its_own_cutscene_variants() -> void:
	GameState.demo_mode = true
	check_eq(_main._cutscene_of("arrival"), "base_arrival_demo")
	check_eq(_main._cutscene_of("cliffhanger"), "cliffhanger_demo")
	GameState.results["chase"] = {"reason": "escaped"}
	check_eq(_main._cutscene_of("cliffhanger"), "cliffhanger_away_demo")
	GameState.demo_mode = false
	check_eq(_main._cutscene_of("arrival"), "base_arrival")
	check_eq(_main._cutscene_of("cliffhanger"), "cliffhanger_away")


func test_the_demo_base_arrival_is_about_6_s() -> void:
	var s := CutsceneScript.load_id("base_arrival_demo")
	check(s != null and s.duration >= 5.0 and s.duration <= 7.0, "base_arrival_demo")


func test_the_demo_cliffhangers_do_not_name_the_solkin() -> void:
	for id: String in ["cliffhanger_demo", "cliffhanger_away_demo"]:
		var s := CutsceneScript.load_id(id)
		check(s != null, id)
		if s == null:
			continue
		var said := ""
		for cue: Dictionary in s.data.get("radio", []):
			said += RadioLines.text(cue["line"]) + " "
			check(VoiceLines.has(RadioLines.text(cue["line"]), "radio:" + str(cue["line"])),
					str(cue["line"]) + " is recorded")
		for sub: Dictionary in s.data.get("subtitles", []):
			said += str(sub["text"]) + " "
		check(not said.contains("Solkin"), id + " names the Solkin")
		check(said.contains("taken someone"), id + " says what happened")


## The loadout used to start the run; the demo has none, so the arrival does.
func test_the_demo_arrival_starts_a_prospecting_run() -> void:
	var saved := SaveGame.snapshot()
	GameState.demo_mode = true
	SaveGame.new_game()
	var main: Node = load("res://Main.tscn").instantiate()
	tree.root.add_child(main)
	await tree.process_frame
	main._go("arrival")
	check(RunState.active, "a run is under way")
	check_eq(RunState.kind, "prospect")
	check_eq(RunState.site_id, Tuning.GLOBE_DEMO_SITE)
	main.free()  # skips the cutscene it started
	tree.paused = false
	for i in 2:  # ... whose player goes at the end of a frame, still taking keys
		await tree.process_frame
	RunState.finish("returned")
	SaveGame.restore(saved)
	Link.reset(0.0)
	HUD.clear()
	HUD.set_mode("")
