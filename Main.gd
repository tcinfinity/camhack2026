extends Node
## Mission flow (CB-002 §13): splash -> launch -> card -> dust-storm landing ->
## the base-arrival beat (once per game) -> hub (globe) -> loadout -> surface run or deep dig -> results (sieving) -> hub, and round again. New Game goes
## straight to the launch pad; Load goes to the hub. In --demo and --autoplay the
## dig's results lead to the end card instead, then the splash. --demo is cut
## for a 3 minute slot (DEMO_NEXT): the asteroid field -> landing -> surface run
## -> chase -> ridge cliffhanger -> a short cut of The Silence, ending on "To be
## continued" -> end card, with no card, base, hub, loadout, results or dig; in normal play the hub offers the chase from chapter 3 (the
## first Echo) until it is won. #232: at the end of the story the hub offers the
## final fight: loadout -> silence -> on a win the epilogue (and credits) -> hub;
## a wrecked rover gets the "Rover lost" page, any other loss goes back to the
## hub. A surface run is an
## endless prospecting run. Finishing a dig marks its site explored. Owner: A.
## The first surface run is the tutorial (CB-005 §2) and its results lead to the
## loadout for the first dig.
## After each of the first runs the hub says what it can now build (RunDebrief).
## A hard landing costs hull in Landing itself; a crash retries there. The
## authored story run (--mission=run) keeps its card. CB-005: every change goes
## through fx/Transition (_change), which swaps under black; _go is the swap.
##
## Flags (after `--`):
##   --demo          shorter missions; cards continue by themselves
##   --mission=<id>  start at launch | landing | run | dig | mining | silence (skips
##                   the splash; run is the authored story run, mining is off
##                   the flow)
##   --autoplay      attract / soak: the whole flow plays itself (New Game,
##                   DemoPilot flies Launch and drives the run; the landing, the
##                   dig and the loadout have their own --autoplay); prints a DEMO timing
##                   report at the end card
##   --full          with --autoplay: the full-game soak in normal play
##                   (tools/FullPlaythrough.gd makes the hub's choices; there is
##                   no end card, and the dig and cliffhanger lead to the hub)
##   --soak          with --autoplay: quit at the end card (exit 1 if the run
##                   passes SOAK_LIMIT_S of game time). Used by tests/test_demo_soak.gd
##   --step=<step>   start at any step in STEPS, e.g. results:dig (captures)
## (scenes/Intro.tscn, the opening-video stub, is no longer in the flow.)
## F1 skips the current step (a mission finishes with {"skipped": true}).

signal step_changed(step: String)

## The tour, in order (--demo takes fewer: DEMO_NEXT). Outside the demo the player
## chooses at the hub, so the run and dig parts repeat in any order.
const STEPS: Array[String] = [
	"splash", "launch", "card:after_launch", "landing", "arrival", "globe", "loadout", "run", "results:run",
	"chase", "cliffhanger", "end",
]
## Where --demo goes instead: from mission to mission, past the cards and the hub.
const DEMO_NEXT := {"launch": "landing", "landing": "run", "run": "chase",
		"chase": "cliffhanger", "cliffhanger": "silence", "silence": "end"}
## The missions --demo plays a shorter cut of (they read the "demo_cut" meta).
const DEMO_CUTS: Array[String] = ["launch", "silence"]
## Off the demo tour since CB-004, but still valid for --step.
const DIG_STEPS: Array[String] = ["dig", "results:dig"]
## Steps that are a cutscene: step -> story/cutscenes/<id>.json.
const CUTSCENE_STEPS := {"arrival": "base_arrival", "cliffhanger": "cliffhanger",
		"epilogue": "epilogue"}
const SCENES := {
	"chase": "res://missions/chase/Chase.tscn",
	"launch": "res://missions/launch/Launch.tscn",
	"landing": "res://missions/landing/Landing.tscn",
	"run": "res://missions/run/Run.tscn",
	"dig": "res://missions/dig/Dig.tscn",
	"mining": "res://missions/mining/Mining.tscn",
	"silence": "res://bosses/silence/SilenceArena.tscn",
}
const PresentMode := preload("res://scenes/PresentMode.gd")
const RunDebrief := preload("res://story/RunDebrief.gd")
const EchoDebrief := preload("res://story/EchoDebrief.gd")
const ChaseTalk := preload("res://story/ChaseTalk.gd")
const ChaseWarm := preload("res://missions/chase/ChaseWarm.gd")
const DigReport := preload("res://scenes/DigReport.gd")
const LOADOUT := "res://scenes/Loadout.tscn"
const RESULTS := "res://scenes/Results.tscn"
const MISSIONS: Array[String] = ["launch", "landing", "run", "chase"]  # the demo's
const AUTOSAVE_AFTER: Array[String] = ["run", "mining", "dig", "silence"]
const DEMO_END_LINE_SIZE := 36  # the closing lines, read from the back of a room
const SKIP_FRAMES := 3  # a skipped screen's signal arrives within these
const SOAK_LIMIT_S := 600.0  # safety cap so a stuck soak run cannot hang CI
const FULL_SOAK_LIMIT_S := 14400.0  # the same for --full: four hours of game

var step := ""
var _kind := "run"  # "run" | "dig" | "silence": what the hub sent to the loadout
var _show_checklist := false  # turned back from the fight: reopen the list
var _to_debrief := {}  # the result of the run or dig the hub has yet to talk about
var _recap := false  # a save was just continued: say where it had got to
var _mission_t := 0.0  # game seconds in the current mission
var _mission: Mission = null
var _done_mission: Mission = null  # finished, still on screen until the swap
var transition: Transition
var _skipped_at := -10  # process frame of the last dev skip
var _screen: Control = null
var _screens: CanvasLayer
var _leaving := false  # on the way back to the main menu from the Esc menu
var _started_at := 0.0  # wall clock of the first mission, for the end card
var _autoplay := false
var _full := false  # --autoplay --full: normal play, tools/FullPlaythrough chooses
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
	transition = Transition.new()
	add_child(transition)
	Debug.skip_mission.connect(_on_debug_skip)
	Cutscene.cutscene_finished.connect(_on_cutscene_finished)
	Controls.settings_menu.host = self
	if GameState.has_arg("--present"):  # the live pitch runs its own flow
		add_child(PresentMode.new())
		return
	_autoplay = GameState.has_arg("--autoplay")
	_full = _autoplay and GameState.has_arg("--full") and not GameState.demo_mode
	if _full:
		var driver: Node = load("res://tools/FullPlaythrough.gd").new()
		driver.main = self
		add_child(driver)
	var start := GameState.arg_value("--mission")
	if start not in SCENES:
		start = GameState.arg_value("--step")
		if start not in STEPS and start not in DIG_STEPS and start != "results:chase":
			start = "splash"
	if start == "dig" or start == "results:dig":
		_kind = "dig"
	get_tree().process_frame.connect(_count_cutscene_time)
	if start in CUTSCENE_STEPS:  # its player cannot join the tree while we are
		_go.call_deferred(start)
	else:
		_go(start)


## A cutscene this flow started does not outlive it (it would leave the tree
## paused). Disconnected first, so quitting mid-way does not save it as seen.
func _exit_tree() -> void:
	if Controls.settings_menu.host == self:
		Controls.settings_menu.host = null
	SaveGame.watch(false)
	Cutscene.cutscene_finished.disconnect(_on_cutscene_finished)
	Cutscene.skip_all()


## True wherever the Esc menu should offer the main menu: anywhere but there.
func can_return_to_title() -> bool:
	var pitch := _pitch()
	if pitch != null:
		return pitch.section() != "splash"
	return not _leaving and step not in ["", "splash"]


## True if leaving now would throw a mission away, so the menu asks first.
func mission_running() -> bool:
	var pitch := _pitch()
	return (pitch.mission() if pitch != null else _mission) != null


## The Esc menu's "Save and return to main menu". Between missions the game is
## saved to its slot as it stands; out of a mission nothing is written, so the
## slot keeps the save made on leaving the hub. --demo writes nothing, and
## --present goes back to its own title.
func return_to_title() -> void:
	if not can_return_to_title():
		return
	var pitch := _pitch()
	if pitch != null:
		transition.play(pitch.to_title)
		return
	transition.finish()  # a wipe under way lands first
	var between := step in ["arrival", "globe", "loadout", "epilogue"] or step.begins_with("results:")
	if between and _mission == null and not GameState.demo_mode:
		SaveGame.autosave()
	SaveGame.stop_watching()
	_leaving = true
	if _mission != null:
		for c: Dictionary in _mission.finished.get_connections():
			_mission.finished.disconnect(c["callable"])
	for held: Node in [_mission, _screen]:
		if held != null:
			held.process_mode = Node.PROCESS_MODE_DISABLED
	transition.play(_swap_to_title)


## Under the wipe's black: everything the game had going is dropped.
func _swap_to_title() -> void:
	Cutscene.skip_all()
	# Closed as lost first, with no kind: a dig leaving the tree would otherwise
	# bank what is aboard.
	if RunState.active:
		RunState.finish("destroyed")
	RunState.kind = ""
	if _mission != null:
		_done_mission = _mission  # _go frees it, as after any mission
		_mission = null
	_kind = "run"
	_site = Tuning.GLOBE_DEMO_SITE
	_show_checklist = false
	_recap = false
	Audio.cues.stop()
	Audio.set_radio_location("menu")
	_go("splash")
	get_tree().paused = false  # a cutscene or teach beat leaving may have held it
	_leaving = false


## The --present flow while it runs, else null.
func _pitch() -> Node:
	for child in get_children():
		if child.get_script() == PresentMode:
			return child
	return null


## F1. Over a cutscene it is the cutscene's alone (it skips itself).
func _on_debug_skip() -> void:
	_skipped_at = Engine.get_process_frames()
	if not Cutscene.is_playing():
		skip()


## The card or hub page up now, or null in a mission.
func screen() -> Control:
	return _screen


## The mission under way, or null on a screen.
func mission() -> Mission:
	return _mission


## Game seconds since start, as the DEMO report counts them.
func game_time() -> float:
	return _game_t


## Finish the mission or continue past the screen, any cutscene over it included,
## with no wipe. A wipe still on its way in is only brought to its end.
func skip() -> void:
	_skipped_at = Engine.get_process_frames()
	var arriving := transition.is_covering()
	transition.finish()
	if arriving:
		return
	Cutscene.skip_all()
	if _mission != null:
		_mission.finish({"skipped": true})
	elif _screen is Globe:
		_screen.proceed(_hub_kind())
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
	_end_long_demo_run(delta)
	var limit := FULL_SOAK_LIMIT_S if _full else SOAK_LIMIT_S
	if _autoplay and GameState.has_arg("--soak") and _game_t > limit:
		push_error("Main: soak run passed %.0f s of game time at step %s" % [limit, step])
		get_tree().quit(1)


## Leaves this screen for step `to` through the wipe. The old screen is held
## still (it takes no input) until the swap under black.
func _change(to: String, still: Texture2D = null) -> void:
	if Engine.get_process_frames() - _skipped_at <= SKIP_FRAMES:
		transition.finish()
		_go(to)
		return
	if _screen != null:
		_screen.process_mode = Node.PROCESS_MODE_DISABLED
	transition.play(_go.bind(to), still)


## The swap itself, at once (start-up, and under the wipe's black).
func _go(to: String) -> void:
	_record_step()
	SaveGame.watch(to in ["globe", "loadout"])  # between missions: changes are saved
	Audio.stop_voice()  # nothing is said over into the next screen
	_clear_screen()
	if _done_mission != null:
		_done_mission.queue_free()
		_done_mission = null
	step = to
	step_changed.emit(step)
	# --demo has no page between some steps to do what a page did on the way.
	if GameState.demo_mode and step == "landing":
		if not has_node("ChaseWarm"):
			add_child(ChaseWarm.new())
		_mission_scene("chase")
	if GameState.demo_mode and step == "run" and not RunState.active:
		RunState.begin("prospect", _site, int(Loadout.stats().get("cargo", 8)))
	if step in SCENES:
		if GameState.demo_mode:
			_reset_between_missions()
		_start_mission(step)
		return
	_reset_between_missions()
	if step == "globe":
		_kind = _hub_kind()
	_preload_next_mission()
	match step:
		"splash":
			GameState.reset()  # before any choice: Load restores on top of this
			_to_debrief = {}
			_started_at = 0.0
			_show_splash()
		"globe":
			_show_globe()
		"loadout":
			_show_loadout()
		"arrival", "cliffhanger", "epilogue":
			Cutscene.play(_cutscene_of(step))  # _on_cutscene_finished moves on
		"results:run", "results:dig", "results:silence":
			_show_results(step.trim_prefix("results:"))
		"results:chase":
			_show_chase_home()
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


## The cutscene of step `at`, or "". A chase that got away has no wreck to show.
func _cutscene_of(at: String) -> String:
	var id: String = CUTSCENE_STEPS.get(at, "")
	if at == "cliffhanger" and GameState.results.get("chase", {}).get("reason", "") in ["escaped", "caught"]:
		id = "cliffhanger_away"
	if GameState.demo_mode and at == "cliffhanger":
		id += "_demo"
	return id


## The step that follows `from`. The splash's Load and the loadout's Back go
## elsewhere (see their screens).
func _after(from: String) -> String:
	if GameState.demo_mode and from in DEMO_NEXT:
		return DEMO_NEXT[from]
	match from:
		"splash":
			return "launch"
		"card:after_launch":
			return "landing"
		"landing":  # the first time, the base before its hub (CB-002 §1.4)
			return "globe" if StoryDirector.flag("seen_cutscene_" + CUTSCENE_STEPS["arrival"]) else "arrival"
		"arrival":
			return "globe"
		"globe":
			return "loadout"
		"loadout":
			return _kind
		"results:run":
			# the tutorial run ends at a cave: straight on to the first dig
			return "loadout" if GameState.results.get("run", {}).get("tutorial", false) else "globe"
		"card:after_run", "card:after_mining":
			return "globe"
		"chase":  # a win drives home first
			if GameState.results.get("chase", {}).get("reason", "") == "destroyed":
				return "results:chase"
			return "globe"
		"results:chase":
			return "cliffhanger"
		"cliffhanger":
			return "end" if GameState.demo_mode or (_autoplay and not _full) else "globe"
		"results:dig":
			return "end" if GameState.demo_mode or (_autoplay and not _full) else "globe"
		"silence":
			var fight: Dictionary = GameState.results.get("silence", {})
			if fight.get("won", false):
				return "epilogue"
			# only a wreck loses the craft; otherwise the rover drove home
			return "results:silence" if fight.get("reason", "") == "wrecked" else "globe"
		"results:silence", "epilogue":
			return "globe"
		"end":
			return "splash"
	# A dig left running with nothing banked has nothing to sieve: straight to the hub.
	var left: Dictionary = GameState.results.get(from, {})
	if from == "dig" and left.get("background", false) and int(left.get("ore", 0)) == 0:
		return "globe"
	# A mission: prospecting runs and digs are sieved, the rest have story cards.
	if from == "dig" or (from == "run" and GameState.results.get("run", {}).get("kind", "") != "story"):
		return "results:" + from
	return "card:after_" + from


func _next() -> void:
	_change(_after(step))


func _show(screen: Control, done_signal: String) -> void:
	_screen = screen
	_screens.add_child(screen)
	screen.connect(done_signal, _next, CONNECT_ONE_SHOT | CONNECT_DEFERRED)


func _clear_screen() -> void:
	if _screen != null:
		_screen.queue_free()
		_screen = null


## A cutscene pauses the tree, which stops _process, so a cutscene step's time
## is added here.
func _count_cutscene_time() -> void:
	if step in CUTSCENE_STEPS and get_tree().paused:
		_game_t += get_process_delta_time()


func _start_mission(id: String) -> void:
	_mission_t = 0.0
	if _started_at <= 0.0:
		_started_at = Time.get_ticks_msec() / 1000.0
	GameState.unlock(id)
	_mission = _mission_scene(id).instantiate()
	_mission.finished.connect(_on_finished.bind(id), CONNECT_ONE_SHOT | CONNECT_DEFERRED)
	if id == "run" and RunState.kind == "prospect" and RunTutorial.wanted(GameState.story):
		_mission.set_meta("tutorial", true)
	if GameState.demo_mode and id in DEMO_CUTS:
		_mission.set_meta("demo_cut", true)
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
	var survived: bool = result.get("reason", "returned") == "returned"
	if id == "dig":
		_use_up_consumables(_mission)
	if id in ["dig", "mining"] and survived and not result.get("skipped", false):
		GameState.set_site_state(_site, "explored")
		GameState.set_site_explored(_site, 1.0)
	if id in ["dig", "mining"] and not result.get("skipped", false):
		GameState.story["mining_complete"] = true
	if id == "silence" and result.get("won", false):
		GameState.story["game_complete"] = true
	if id == "run" and result.get("tutorial", false):
		_kind = "dig"
	if id == "run" and RunState.kind == "prospect":
		_add_deposit(_site)
		_survey(float(result.get("distance", 0.0)))
	# A skipped mission (F1) or the story run leaves its run open.
	if RunState.active:
		RunState.finish("returned")
	if id == "chase" and result.get("reason", "") == "destroyed" and not GameState.demo_mode:
		GameState.story["chase_won"] = true
		SaveGame.autosave.call_deferred()
	if id in ["run", "dig"] and not result.get("skipped", false):
		_advance_one_run()
		# (a dig left running with nothing up has nothing to debrief yet)
		if not GameState.demo_mode and not (result.get("background", false) and int(result.get("ore", 0)) == 0):
			_to_debrief = result
	if id == "chase" and not result.get("skipped", false) and not GameState.demo_mode:
		StoryDirector.on_event("chase_finished")  # the first Echo: debriefed at the hub
	# Frozen, not freed: the wipe brushes in over its last picture.
	_done_mission = _mission
	_done_mission.process_mode = Node.PROCESS_MODE_DISABLED
	_mission = null
	_next()


## CB-003: one run or dig is over. Canisters move a run on, construction gets
## closer and the story hears of it. Not in --demo, which stays as it was.
func _advance_one_run() -> void:
	if GameState.demo_mode:
		return
	Shipments.advance()
	Buildings.complete_pending()
	WaterPlant.after_run()
	AutoDig.resolve_after_run()  # the hub reports it
	StoryDirector.on_event("run_finished")


## What the dig spent is gone; the rest is still owned. A lost bot has already
## taken everything with it (Loadout.on_craft_lost empties the selection).
func _use_up_consumables(dig: Mission) -> void:
	var left: Dictionary = dig.world().consumables
	var used := {}
	for item: String in Loadout.consumables:
		used[item] = int(Loadout.consumables[item]) - int(left.get(item, 0))
	Loadout.use_up(used)


## A surface run finds the deep deposit under its site, so the hub can offer a
## dig there (CB-002 §5.1).
func _add_deposit(site_id: String) -> void:
	var deposits: Array = GameState.story.get("deposits", [])
	if site_id not in deposits:
		GameState.story["deposits"] = deposits + [site_id]


## A prospecting run surveys the prospects already found, then may find one.
func _survey(distance: float) -> void:
	SiteRegistry.add_survey_distance(distance)
	SiteRegistry.roll_discovery(_site, 0.0, distance)


## What the hub suggests (and F1 and --autoplay take): a run first, then a dig.
func _hub_kind() -> String:
	return "dig" if GameState.results.has("run") and Globe.has_deposit(_site) else "run"


## --autoplay: nobody sends RETURN outside --demo, so make sure the run ends.
func _end_long_demo_run(delta: float) -> void:
	if _mission == null or step != "run" or not _autoplay or _full:
		return
	if _mission.has_method("is_tutorial") and _mission.is_tutorial():
		return  # it ends itself, at the cave
	_mission_t += delta
	if _mission_t < Tuning.PROSPECT_DEMO_END_S or not RunState.active or RunState.kind != "prospect":
		return
	var result := RunState.finish("returned")
	result.merge({"time": _mission_t, "ore": GameState.ore})
	_mission.finish(result)


## Missions leave Link, HUD and music running; cards start from a clean slate.
func _reset_between_missions() -> void:
	Link.reset(0.0)
	HUD.clear()
	HUD.set_mode("")
	Audio.music("menu")   # the soundtrack carries the cards and the hub


## The demo ends on the title and the two closing lines alone: a stats table
## would only advertise the clock.
func _end_card() -> StoryCard:
	if GameState.demo_mode:
		_started_at = 0.0
		var bare := StoryCard.new()
		bare.setup("END OF TRANSMISSION", "", "end")
		for l: Label in bare.find_children("*", "Label", true, false):
			if l.text in StoryCards.lines("end"):
				l.label_settings.font_size = DEMO_END_LINE_SIZE
			elif l.text.to_upper() == "INCOMING TRANSMISSION":
				l.visible = false
		return bare
	var rows := []
	var total_time := 0.0
	for id in _tour_missions():
		var r: Dictionary = GameState.results.get(id, {})
		rows.append([str(Strings.MISSION_NAMES.get(id, id.capitalize())).to_upper(), StoryCard.stats_text(r) if not r.is_empty() else "—"])
		total_time += float(r.get("time", 0.0))
	rows.append(["ORE CARRIED", "%d" % GameState.ore])
	if _started_at > 0.0:
		rows.append(["WALL CLOCK", StoryCard.time_text(Time.get_ticks_msec() / 1000.0 - _started_at)])
	_started_at = 0.0
	var card := StoryCard.new()
	card.setup("END OF TRANSMISSION", "MISSION TIME " + StoryCard.time_text(total_time), "end", rows)
	return card


## What the end card lists: --autoplay outside --demo still tours the dig.
func _tour_missions() -> Array[String]:
	var out := MISSIONS.duplicate()
	if not GameState.demo_mode:
		out[out.find("chase")] = "dig"
	return out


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
	for id in _tour_missions():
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
		_recap = true
		_change("globe"), CONNECT_ONE_SHOT | CONNECT_DEFERRED)


## The hub: a site's surface run or deep dig goes to the loadout. Under
## --autoplay it is a short shot that picks the demo site by itself.
func _show_globe() -> void:
	StoryDirector.on_event("landed")  # safe to repeat: covers a skipped landing and old saves
	var debrief := {} if _to_debrief.is_empty() else RunDebrief.take(_to_debrief)
	_to_debrief = {}
	SaveGame.autosave()  # the hub (CB-002 §1.1)
	var globe: Globe = load("res://scenes/Globe.tscn").instantiate()
	_screen = globe
	_screens.add_child(globe)
	globe.chase.connect(func() -> void: _change("chase"), CONNECT_ONE_SHOT | CONNECT_DEFERRED)
	globe.face_silence.connect(func() -> void:
		_site = Bosses.def(Bosses.FINAL).site
		_kind = "silence"
		_next(), CONNECT_DEFERRED)
	if _show_checklist:
		_show_checklist = false
		globe.open_silence()
	globe.launch.connect(func(site_id: String, kind: String) -> void:
		_site = site_id
		_kind = kind
		_next(), CONNECT_ONE_SHOT | CONNECT_DEFERRED)
	if _recap and not GameState.demo_mode and not _autoplay:
		Cutscene.play("recap")  # before any chapter cutscene still unseen
	_recap = false
	_play_chapter_cutscenes()
	var digs := [] if GameState.demo_mode else AutoDig.take_reports()
	if not digs.is_empty():
		globe.add_child(DigReport.new(digs))
	if not debrief.is_empty():
		globe.add_child(RunDebrief.new(debrief))
	# Both sit at the bottom centre, so the Echo waits while a run is talked about.
	var echo := {} if GameState.demo_mode or not debrief.is_empty() else EchoDebrief.take()
	if not echo.is_empty():
		globe.add_child(EchoDebrief.new(echo))
		SaveGame.autosave()
	if _autoplay and not _full:
		var kind := _kind
		var tree := get_tree()
		tree.create_timer(Tuning.GLOBE_AUTO_SELECT_S).timeout.connect(func() -> void:
			if is_instance_valid(globe) and globe.select(Tuning.GLOBE_DEMO_SITE):
				tree.create_timer(Tuning.GLOBE_AUTO_LAUNCH_S).timeout.connect(func() -> void:
					if is_instance_valid(globe):
						globe.confirm(kind)))


## CB-003 §7: a chapter's cutscene, once, over the hub. Not in --demo, nor when
## the flow plays itself.
func _play_chapter_cutscenes() -> void:
	if GameState.demo_mode or (_autoplay and not _full):
		return
	for id in StoryDirector.unseen_cutscenes():
		Cutscene.play(id)


## A cutscene step moves the flow on; at the hub, keep "seen" (and a reply given
## in a cutscene) across a quit.
func _on_cutscene_finished(id: String) -> void:
	if _leaving:
		return  # cut off for the main menu: the flow does not move on
	# The player is about to free itself: keep its last frame for the wipe.
	var still := _last_frame()
	if id == _cutscene_of(step):
		_change.call_deferred(_after(step), still)
	elif step == "globe":
		SaveGame.autosave()
		if still != null and Engine.get_process_frames() - _skipped_at > SKIP_FRAMES:
			transition.play(func() -> void: pass, still)  # back to the hub


## What is on screen now; null when no wipe will be drawn.
func _last_frame() -> Texture2D:
	if transition.instant or DisplayServer.get_name() == "headless":
		return null
	return ImageTexture.create_from_image(get_viewport().get_texture().get_image())


## Fitting out. LAUNCH (the screen pays) starts the run or dig; Back returns to
## the hub.
func _show_loadout() -> void:
	var screen: LoadoutScreen = load(LOADOUT).instantiate()
	screen.site_id = _site
	screen.kind = "run" if _kind == "silence" else _kind  # the fight takes a run's fit
	_screen = screen
	_screens.add_child(screen)
	screen.launch.connect(func(_id: String, _k: String) -> void:
		if _kind == "silence":
			if Bosses.can_enter(Bosses.FINAL):
				_next()
			else:  # something was taken off: the list says what
				_show_checklist = true
				_change("globe")
			return
		var run_kind := "dig" if _kind == "dig" else "prospect"
		RunState.begin(run_kind, _site, int(Loadout.stats().get("cargo", 8)))
		_next(), CONNECT_ONE_SHOT | CONNECT_DEFERRED)
	screen.back.connect(func() -> void: _change("globe"), CONNECT_ONE_SHOT | CONNECT_DEFERRED)


## The sieve: the screen earns the yields as it opens, so save once it has.
func _show_results(kind: String) -> void:
	var screen: ResultsScreen = load(RESULTS).instantiate()
	screen.result = GameState.results.get(kind, {})
	if kind == "silence":  # the arena's result says nothing of cargo or craft
		screen.result = {"kind": kind, "reason": "destroyed", "site_id": _site}
	screen.refinery_tier = Buildings.tier("refinery")
	_show(screen, "done")
	SaveGame.autosave()


## The chase was won: the "Back safe" page, with Houston on what that was. The
## chase carries no cargo, so it earns nothing.
func _show_chase_home() -> void:
	var screen: ResultsScreen = load(RESULTS).instantiate()
	screen.result = {"reason": "returned", "kind": "chase", "site_id": _site, "banked": 0, "lost": 0}
	_show(screen, "done")
	screen.add_child(ChaseTalk.new(screen))
	SaveGame.autosave()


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
	var next := step
	for i in 4:  # end -> splash -> launch is the longest way to a mission
		next = _after(next)
		if next in SCENES:
			_mission_scene(next)
			if next == "chase" and not has_node("ChaseWarm"):
				add_child(ChaseWarm.new())
			return


## The mission's scene, preloaded when possible.
func _mission_scene(id: String) -> PackedScene:
	if not _scenes.has(id):
		_scenes[id] = load(SCENES[id])
	return _scenes[id]
