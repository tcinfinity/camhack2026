extends Node
## Mission flow: splash -> launch -> card -> globe (hub) -> run -> card ->
## mining -> card -> end card -> splash. Owner: A. New Game on the splash goes
## straight to the launch pad; Load goes to the hub (CB-002 §1). Finishing
## Mining marks the hub's site explored.
##
## Flags (after `--`):
##   --demo          shorter missions; cards continue by themselves
##   --mission=<id>  start at launch | run | mining (skips the splash)
##   --autoplay      attract / soak: the whole flow plays itself (New Game,
##                   DemoPilot flies Launch and drives Run, Mining uses its own
##                   --autoplay); prints a DEMO timing report at the end card
##   --soak          with --autoplay: quit at the end card (exit 1 if the run
##                   passes SOAK_LIMIT_S of game time). Used by tests/test_demo_soak.gd
##   --step=<step>   start at any step in STEPS, e.g. card:after_run (captures)
## (scenes/Intro.tscn, the opening-video stub, is no longer in the flow.)
## F1 skips the current step (a mission finishes with {"skipped": true}).

signal step_changed(step: String)

const STEPS: Array[String] = [
	"splash", "launch", "card:after_launch", "globe", "run", "card:after_run",
	"mining", "card:after_mining", "end",
]
const SCENES := {
	"launch": "res://missions/launch/Launch.tscn",
	"run": "res://missions/run/Run.tscn",
	"mining": "res://missions/mining/Mining.tscn",
}
const MISSIONS: Array[String] = ["launch", "run", "mining"]
const AUTOSAVE_AFTER: Array[String] = ["run", "mining", "dig"]
const SOAK_LIMIT_S := 300.0  # safety cap so a stuck soak run cannot hang CI

var step := ""
var _index := -1
var _mission: Mission = null
var _screen: Control = null
var _screens: CanvasLayer
var _started_at := 0.0  # wall clock of the first mission, for the end card
var _autoplay := false
var _scenes := {}  # mission id -> PackedScene, loaded ahead of time
var _site := Tuning.GLOBE_DEMO_SITE  # the site the globe launched
var _game_t := 0.0       # game seconds since start (sum of frame deltas)
var _step_game_t := 0.0
var _step_wall_t := 0.0
var _timings: Array[Array] = []
## Long frames per step (real time), for the DEMO report: a hitch is a frame
## longer than HITCH_MS; the worst one and when (seconds into the step).
const HITCH_MS := 100.0
var _hitches := 0
var _worst_ms := 0.0
var _worst_at := 0.0
var _last_frame_us := 0
var _slow: Array[String] = []  # frames over SLOW_MS this step: "+t s: ms"
const SLOW_MS := 50.0  # [step, game s, wall s]


func _ready() -> void:
	_screens = CanvasLayer.new()
	_screens.layer = 20  # above the HUD (10) and any mission UI
	add_child(_screens)
	Debug.skip_mission.connect(skip)
	_autoplay = GameState.has_arg("--autoplay")
	var start := GameState.arg_value("--mission")
	var at := STEPS.find(GameState.arg_value("--step"))
	_go(STEPS.find(start) if start in MISSIONS else maxi(at, 0))


## F1, and the flow test: finish the mission or continue past the screen.
func skip() -> void:
	if _mission != null:
		_mission.finish({"skipped": true})
	elif _screen != null:
		if _screen.has_method("proceed"):
			_screen.proceed()
		elif _screen.has_signal("start"):
			_screen.start.emit()
		elif _screen.has_signal("finished"):
			_screen.finished.emit()


func _process(delta: float) -> void:
	_game_t += delta
	_track_frame()
	if _autoplay and GameState.has_arg("--soak") and _game_t > SOAK_LIMIT_S:
		push_error("Main: soak run passed %.0f s of game time at step %s" % [SOAK_LIMIT_S, step])
		get_tree().quit(1)


func _go(i: int) -> void:
	_record_step()
	_clear_screen()
	_index = i % STEPS.size()
	step = STEPS[_index]
	step_changed.emit(step)
	if step in MISSIONS:
		_start_mission(step)
		return
	_reset_between_missions()
	_preload_next_mission()
	match step:
		"splash":
			GameState.reset()  # before any choice: Load restores on top of this
			_started_at = 0.0
			_show_splash()
		"globe":
			_show_globe()
		"end":
			_show(_end_card(), "continued")
			if _autoplay:
				_report()
		_:
			var card_id := step.trim_prefix("card:")
			var mission := card_id.trim_prefix("after_")
			var result: Dictionary = GameState.results.get(mission, {})
			var card := StoryCard.new()
			# A mission may name its own end card ("title"), as Launch does.
			var header: String = result.get("title", "%s COMPLETE" % Strings.MISSION_NAMES[mission])
			card.setup(header.to_upper(), StoryCard.stats_text(result), card_id)
			_show(card, "continued")


func _next() -> void:
	_go(_index + 1)


func _show(screen: Control, done_signal: String) -> void:
	_screen = screen
	_screens.add_child(screen)
	screen.connect(done_signal, _next, CONNECT_ONE_SHOT | CONNECT_DEFERRED)


func _clear_screen() -> void:
	if _screen != null:
		_screen.queue_free()
		_screen = null


func _start_mission(id: String) -> void:
	if _started_at <= 0.0:
		_started_at = Time.get_ticks_msec() / 1000.0
	GameState.unlock(id)
	_mission = _mission_scene(id).instantiate()
	_mission.finished.connect(_on_finished.bind(id), CONNECT_ONE_SHOT | CONNECT_DEFERRED)
	add_child(_mission)
	if _autoplay and id in ["launch", "run"]:
		var pilot := DemoPilot.new()
		pilot.name = "DemoPilot"
		pilot.mission = _mission
		pilot.kind = id
		_mission.add_child(pilot)  # freed with the mission


func _on_finished(result: Dictionary, id: String) -> void:
	GameState.results[id] = result
	if id in AUTOSAVE_AFTER:
		SaveGame.autosave.call_deferred()  # after the site / economy updates below
	if id == "mining" and not result.get("skipped", false):
		GameState.set_site_state(_site, "explored")
		GameState.set_site_explored(_site, 1.0)
	_mission.queue_free()
	_mission = null
	_next()


## Missions leave Link, HUD and music running; cards start from a clean slate.
func _reset_between_missions() -> void:
	Link.reset(0.0)
	Link.downlink_scale = 1.0  # reset() leaves it alone; each mission sets its own
	HUD.clear()
	HUD.set_mode("")
	Audio.music("menu")   # the soundtrack carries the cards and the hub


func _end_card() -> StoryCard:
	var rows := []
	var total_time := 0.0
	for id in MISSIONS:
		var r: Dictionary = GameState.results.get(id, {})
		rows.append([Strings.MISSION_NAMES[id].to_upper(), StoryCard.stats_text(r) if not r.is_empty() else "—"])
		total_time += float(r.get("time", 0.0))
	rows.append(["ORE CARRIED", "%d" % GameState.ore])
	if _started_at > 0.0:
		rows.append(["WALL CLOCK", StoryCard.time_text(Time.get_ticks_msec() / 1000.0 - _started_at)])
	_started_at = 0.0
	var card := StoryCard.new()
	card.setup("END OF TRANSMISSION", "MISSION TIME " + StoryCard.time_text(total_time), "end", rows)
	return card


## Closes the timing of the step that just ended.
func _record_step() -> void:
	var wall := Time.get_ticks_msec() / 1000.0
	if step != "":
		_timings.append([step, _game_t - _step_game_t, wall - _step_wall_t, _hitches, _worst_ms, _worst_at, " ".join(_slow)])
	_slow.clear()
	_hitches = 0
	_worst_ms = 0.0
	_worst_at = 0.0
	_step_game_t = _game_t
	_step_wall_t = wall


## --autoplay: one line per step and a total, then (--soak) quit.
func _report() -> void:
	var game_total := 0.0
	var wall_total := 0.0
	for t: Array in _timings:
		if t[0] == "splash":
			continue  # waiting on the splash is not part of the run
		game_total += t[1]
		wall_total += t[2]
		print("DEMO step %-18s game %6.1f s  wall %6.1f s  hitches %d  worst %.0f ms at +%.1f s  slow: %s"
				% [t[0], t[1], t[2], t[3], t[4], t[5], t[6]])
	for id in MISSIONS:
		var r: Dictionary = GameState.results.get(id, {})
		print("DEMO result %-7s %s" % [id, JSON.stringify(r)])
	print("DEMO site %s %s %.2f" % [_site, GameState.site_state(_site), GameState.site_explored(_site)])
	print("DEMO total game %.1f s  wall %.1f s" % [game_total, wall_total])
	_timings.clear()
	if GameState.has_arg("--soak"):
		get_tree().quit.call_deferred(0)


## New Game (SaveGame already made a fresh state) goes on to the launch pad;
## Load (SaveGame already restored) goes to the hub. The splash presses New Game
## itself under --autoplay.
func _show_splash() -> void:
	var splash: Splash = load("res://scenes/Splash.tscn").instantiate()
	_screen = splash
	_screens.add_child(splash)
	splash.new_game.connect(_next, CONNECT_ONE_SHOT | CONNECT_DEFERRED)
	splash.continue_game.connect(func() -> void:
		GameState.results = {}
		_go(STEPS.find("globe")), CONNECT_ONE_SHOT | CONNECT_DEFERRED)


## The globe: a site's LAUNCH starts the missions. Under --autoplay it is a
## short opening shot that picks the demo site by itself.
func _show_globe() -> void:
	SaveGame.autosave()  # the hub (CB-002 §1.1)
	var globe: Globe = load("res://scenes/Globe.tscn").instantiate()
	_screen = globe
	_screens.add_child(globe)
	globe.launch.connect(func(site_id: String, _kind: String) -> void:
		_site = site_id  # the current flow runs the missions in order either way
		_next(), CONNECT_ONE_SHOT | CONNECT_DEFERRED)
	if _autoplay:
		var tree := get_tree()
		tree.create_timer(Tuning.GLOBE_AUTO_SELECT_S).timeout.connect(func() -> void:
			if is_instance_valid(globe) and globe.select(Tuning.GLOBE_DEMO_SITE):
				tree.create_timer(Tuning.GLOBE_AUTO_LAUNCH_S).timeout.connect(func() -> void:
					if is_instance_valid(globe):
						globe.confirm()))


func _track_frame() -> void:
	var now_us := Time.get_ticks_usec()
	if _last_frame_us > 0:
		var ms := (now_us - _last_frame_us) / 1000.0
		if ms > HITCH_MS:
			_hitches += 1
		if ms > SLOW_MS and _slow.size() < 8:
			_slow.append("+%.1fs:%.0fms" % [_game_t - _step_game_t, ms])
		if ms > _worst_ms:
			_worst_ms = ms
			_worst_at = _game_t - _step_game_t
	_last_frame_us = now_us


## When a screen (globe, card) appears, load the next mission's scene now,
## while nothing moves, so the mission's start hitch is only its own _ready
## (measured: cold loads of 37 / 115 / 69 ms for launch / run / mining).
## A plain load: Godot 4.7's threaded loader leaks task objects at quit.
func _preload_next_mission() -> void:
	for j in range(_index + 1, STEPS.size()):
		if STEPS[j] in MISSIONS:
			var id := STEPS[j]
			if not _scenes.has(id):
				_scenes[id] = load(SCENES[id])
			return


## The mission's scene, preloaded when possible.
func _mission_scene(id: String) -> PackedScene:
	if not _scenes.has(id):
		_scenes[id] = load(SCENES[id])
	return _scenes[id]

