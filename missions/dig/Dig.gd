extends Mission
## The deep dig (CB-002 §5, CONTRACTS §13, docs/design/10). The TRUE bot lives in a
## DigWorld and runs its uploaded program; Earth sees only what sonar has mapped, one
## delay late, beside the program editor.
##
## Commands (through Link.send): `program` (upload) and `use` (a consumable by hand).
## Below the radio shadow neither reaches the bot: it is counted in the telemetry key
## `missed` and nothing else happens.
##
## Telemetry: the sonar picture (DigWorld.survey(), plus `seq`, `at` and the running
## interpreter as `run`) is under `map`, a new one per ping, echo or upload.
##
## The dig ends when the program is over with the bot home, with or without ore
## ("returned"), when the bot is lost ("destroyed" | "battery"), or after
## DIG_STRANDED_S below the shadow with nothing left to run. Mars decides; Earth sees
## it a delay later, then finish() gets RunState's result plus `resources`
## {id: units banked}, `ore` (their sum), `hits` and `time`. Dug ore is not paid into
## Economy here: that is the results screen's job.
##
## Levels: DigSites.level(<site>) (--site=<id>). What is dug, mapped and extracted is
## kept per site in GameState.story["digs"] (so it is saved), except in --demo, which
## always plays the untouched DEFAULT_SITE map. Capture flags: --autoplay
## uploads the level's program; --warp=<seconds> simulates that long first.

const DigMapView := preload("res://missions/dig/DigMapView.gd")
const DigSites := preload("res://missions/dig/DigSites.gd")
const DigTeach := preload("res://missions/dig/DigTeach.gd")
const DEFAULT_SITE := "ash_ridge"
const EDITOR_MARGIN := 32.0

var _level := {}
var _site := DEFAULT_SITE
var _world: DigWorld
var _interp := Interpreter.new()
var _editor: BlockEditor
var _view: DigMapView
var _teach: DigTeach  # null except on the first dig (CB-005)

# Mars side
var _map := {}  # the latest sonar picture; never changed once made
var _map_seq := 0
var _map_due := false
var _program_name := ""
var _missed := 0
var _unused := 0  # consumables that arrived with nothing to use them on
var _echo_log: Array = []  # what probes and digging found, in order
var _explosions := 0
var _time := 0.0
var _over := ""  # "" | "returned" | "destroyed" | "battery"
var _end_timer := 0.0
var _stranded_t := 0.0
var _autoplay_timer := -1.0

# Earth side
var _sent := {}  # {name, program}: uploaded, not yet seen running
var _simulated: Array = []  # the program last dry-run
var _preview := {}  # DigSim.run() result behind the cyan path
var _seen_missed := 0
var _seen_unused := 0
var _seen_echoes := 0
var _seen_hull := 0
var _seen_lost := ""
var _probes := 0  # echo probes carried into the dig


func _ready() -> void:
	var site := GameState.arg_value("--site", RunState.site_id if RunState.active else DEFAULT_SITE)
	if not GameState.sites.has(site):
		site = DEFAULT_SITE
	_site = site
	_level = DigSites.level(DEFAULT_SITE if GameState.demo_mode else site)
	var from_loadout := RunState.active and RunState.kind == "dig"
	_world = DigWorld.new(_definition(from_loadout))
	if not from_loadout:
		RunState.begin("dig", site, _world.cargo_max)
	_world.run_state = RunState
	if not GameState.demo_mode:
		_world.recall(GameState.story.get("digs", {}).get(_site, {}))
	finished.connect(func(_result: Dictionary) -> void: _remember())  # before Main saves
	_probes = int(_world.consumables.get("echo_probe", 0))
	_add_screen()
	Link.reset(Tuning.DIG_DELAY)
	Link.set_craft(self)
	Link.command_arrived.connect(_on_command_arrived)
	HUD.clear()
	HUD.set_mode("dig")
	HUD.set_program_name("")
	Audio.music("mining")
	_world.ping()  # the first sweep, before the dig starts
	_take_map()
	_seen_hull = _world.hull
	_view.show_picture(_map)
	_editor.set_program(_level.get("program", []))
	_autoplay_timer = Tuning.DIG_AUTOPLAY_AFTER_S if GameState.has_arg("--autoplay") else -1.0
	Link.radio("dig_start")
	if DigTeach.wanted(GameState.story, GameState.demo_mode) or GameState.has_arg("--dig-teach"):
		_teach = DigTeach.new(_view, _editor)
	_warp(float(GameState.arg_value("--warp", "0")))


## Leaving early (F1, or the scene closed) closes the run the dig had open.
func _exit_tree() -> void:
	if not _finished:
		_remember()
	if RunState.active and RunState.kind == "dig":
		RunState.finish("returned")


func _remember() -> void:
	if GameState.demo_mode:
		return
	var digs: Dictionary = GameState.story.get("digs", {})
	digs[_site] = _world.memory()
	GameState.story["digs"] = digs


func level() -> Dictionary:
	return _level


func world() -> DigWorld:
	return _world


func editor() -> BlockEditor:
	return _editor


func view() -> DigMapView:
	return _view


func teach() -> DigTeach:
	return _teach


## The level's world with the loadout's craft. Consumables are the loadout's; a dig
## opened without one (standalone, demo) gets the level's.
func _definition(from_loadout: bool) -> Dictionary:
	var def: Dictionary = _level["world"].duplicate(true)
	var stats := Loadout.stats()
	def["cargo_max"] = int(stats.get("cargo", 8))
	def["hull"] = int(stats.get("hull", 2))
	def["battery"] = float(stats.get("battery", Tuning.DIG_BATTERY_UNITS)) / Tuning.DIG_BATTERY_UNITS
	if not Loadout.consumables.is_empty():
		def["consumables"] = Loadout.consumables.duplicate()
	elif from_loadout and not GameState.demo_mode:
		def["consumables"] = {}
	if GameState.demo_mode:
		def["time_scale"] = Tuning.DIG_TIME_SCALE_DEMO
		def["sonar_s"] = Tuning.DIG_SONAR_PERIOD_DEMO_S
		def["consumables"]["echo_probe"] = maxi(int(def["consumables"].get("echo_probe", 0)), 1)
	return def


func _add_screen() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5  # below the HUD (10)
	add_child(layer)
	_view = DigMapView.new()
	_view.title = str(_level.get("title", "DEEP DIG"))
	layer.add_child(_view)
	_editor = BlockEditor.new("dig")
	_editor.anchor_left = 1.0
	_editor.anchor_right = 1.0
	_editor.anchor_bottom = 1.0
	_editor.offset_left = -HudStyle.INSET - Tuning.HUD_DIG_EDITOR_WIDTH
	_editor.offset_right = -HudStyle.INSET
	_editor.offset_top = EDITOR_MARGIN
	_editor.offset_bottom = -EDITOR_MARGIN
	_editor.upload_requested.connect(upload)
	_editor.simulate_requested.connect(simulate)
	_editor.consumable_requested.connect(use_consumable)
	layer.add_child(_editor)


func _warp(seconds: float) -> void:
	var dt := 1.0 / Engine.physics_ticks_per_second
	for i in int(seconds / dt):
		Link.advance(dt)
		_physics_process(dt)
		_process(dt)


# --- Earth: commands ------------------------------------------------------------

## Sends a program to the bot as one packet. The block editor calls this.
func upload(program: Array, program_name: String) -> void:
	Link.send({"type": "program", "name": program_name, "program": program,
		"size_bytes": JSON.stringify(program).length()})
	_sent = {"name": program_name, "program": program.duplicate(true)}
	_simulated = []
	_editor.show_note("")
	HUD.set_program_name(program_name)
	Audio.sfx("upload")
	_refresh_preview()


func use_consumable(item: String) -> void:
	Link.send({"type": "use", "item": item, "label": item.replace("_", " ").to_upper()})
	Audio.sfx("upload")


## "Simulate on mapped area": a dry run against what Earth has been sent, drawn as
## the preview path. It sends nothing and reveals nothing.
func simulate() -> void:
	_simulated = _editor.program.duplicate(true)
	var sim := DigSim.from_survey(_view.survey)
	_preview = sim.run_program(_simulated)
	_view.path = _preview["path"]
	var ending: String = {"end": "program ends", "unmapped": "reaches unmapped rock",
		"lost": "bot lost", "battery": "battery empty", "limit": "never finishes"}[_preview["end"]]
	_editor.show_note("DRY RUN · %s after %d s · %d ore aboard · battery %d%%"
		% [ending, roundi(_preview["seconds"]), _preview["cargo"], roundi(_preview["charge"] * 100.0)],
		HudStyle.CYAN)


# --- Mars ------------------------------------------------------------------------

## Link snapshots this about ten times a second (CONTRACTS §1).
func get_true_state() -> Dictionary:
	return {
		"depth": _world.depth_m(), "hull": _world.hull, "battery": _world.battery(),
		"cargo": _world.cargo_total(), "banked": _banked_total(), "minerals": _minerals(),
		"action": _world.action_type(), "progress": _world.progress(),
		"active_block": _interp.active_path.duplicate(), "program_state": _interp.state,
		"program_name": _program_name, "missed": _missed, "echo_log": _echo_log,
		"unused": _unused, "lost": _world.lost_reason, "map": _map,
	}


func _on_command_arrived(cmd: Dictionary) -> void:
	if _over != "":
		return
	if _world.in_shadow():
		_missed += 1
		return
	match str(cmd.get("type", "")):
		"program":
			_program_name = str(cmd.get("name", ""))
			_interp.load_program(cmd.get("program", []), _world)
			_stranded_t = 0.0
		"use":
			if not _world.use(str(cmd.get("item", ""))):
				_unused += 1
		_:
			return
	_map_due = true


func _physics_process(delta: float) -> void:
	if _finished:
		return
	_time += delta
	if _over != "":
		_tick_ending(delta)
		return
	if _autoplay_timer >= 0.0:
		_autoplay_timer -= delta
		if _autoplay_timer < 0.0:
			_editor.upload()
	for event: Dictionary in _world.advance(delta):
		match event["type"]:
			"ping", "banked":
				_map_due = true
			"echo":
				_echo_log = _echo_log + [event["contents"]]
				_map_due = true
			"explosion":
				_explosions += 1
	# One action at a time: the next block starts when the last one is done.
	if not _world.lost and not _world.busy() and _interp.state == "running":
		_interp.step()
	if _map_due:
		_take_map()
	_check_end(delta)


func _take_map() -> void:
	_map_due = false
	_map_seq += 1
	_map = _world.survey()
	_map["seq"] = _map_seq
	_map["at"] = Link.now
	_map["run"] = _interp.fork(null) if _interp.state == "running" else null


## Everything mined so far, aboard and banked, by mineral.
func _minerals() -> Dictionary:
	var out: Dictionary = _world.banked.duplicate()
	for res: String in _world.cargo:
		out[res] = int(out.get(res, 0)) + int(_world.cargo[res])
	return out


## CB-005: the first lumenite Earth sees. The base reads the flag to open building.
func _discover(minerals: Dictionary) -> void:
	if int(minerals.get("lumenite", 0)) <= 0 or GameState.story.get("lumenite_found", false):
		return
	GameState.story["lumenite_found"] = true
	_view.discover("lumenite")
	Audio.sfx("chime")
	Link.radio("dig_lumenite_found")


func _banked_total() -> int:
	var n := 0
	for res: String in _world.banked:
		n += _world.banked[res]
	return n


func _check_end(delta: float) -> void:
	if _world.lost:
		_end("battery" if _world.lost_reason == "battery" else "destroyed")
		return
	if _interp.state != "done" or _world.busy():
		_stranded_t = 0.0
		return
	if _world.at_shaft():  # empty-handed too: a mined-out site has no other way out
		_end("returned")
	elif _world.in_shadow():
		_stranded_t += delta  # nothing can reach it to say what to do next
		if _stranded_t >= Tuning.DIG_STRANDED_S:
			_world.lost_reason = "stranded"
			_end("destroyed")


## Decided on Mars now; Earth sees it one delay later.
func _end(reason: String) -> void:
	_over = reason
	_interp.stop()
	_take_map()
	_end_timer = Tuning.FEED_DELAY + Tuning.DIG_RESULT_HOLD_S


func _tick_ending(delta: float) -> void:
	var before := _end_timer
	_end_timer -= delta
	var hold := Tuning.DIG_RESULT_HOLD_S
	if before > hold and _end_timer <= hold:
		if _over == "returned":
			_view.show_news("BOT AT THE SHAFT", "%d units aboard" % _banked_total(), "pickup", hold)
			Link.radio("dig_home")
		else:
			_view.show_news("BOT LOST", "cargo left underground", "hazard", hold)
			Audio.sfx("alarm")
	if _end_timer > 0.0:
		return
	_discover(_world.banked)  # in case the bot was home before the picture was
	var result := RunState.finish(_over)
	if _over != "returned":
		Loadout.on_craft_lost()
	result.merge({"resources": _world.banked.duplicate(), "ore": _banked_total(),
		"hits": _explosions, "time": _time})
	finish(result)


# --- Earth: the picture -----------------------------------------------------------

func _process(_delta: float) -> void:
	var seen := Link.displayed_state()
	var picture: Dictionary = seen.get("map", _view.survey)
	if picture.get("seq", 0) > _view.survey.get("seq", 0):
		var new_tiles := 0
		for i: int in picture["tiles"]:
			if not _view.survey["tiles"].has(i):
				new_tiles += 1
		_view.show_picture(picture)
		_view.new_tiles = new_tiles
		_refresh_preview()
	_view.live = seen
	_view.now = Link.now
	_view.ping_period = Tuning.pick(Tuning.DIG_SONAR_PERIOD_S, Tuning.DIG_SONAR_PERIOD_DEMO_S)
	# Where the bot probably is by now: as far down the preview as the picture is old.
	var running: bool = _view.survey.get("run") != null and not _preview.is_empty()
	_view.estimate = DigSim.pos_at(_preview["path"], Link.now - float(_view.survey["at"])) if running \
		else _view.survey["pos"]
	_show_news(seen)
	_editor.show_telemetry(seen.get("active_block", []), seen.get("program_state", "idle"),
		seen.get("program_name", ""))
	_editor.set_probes(maxi(_probes - (seen.get("echo_log", []) as Array).size(), 0))
	_editor.set_arrival(Link.delay
		+ JSON.stringify(_editor.program).length() / Tuning.BANDWIDTH_BYTES_PER_S)
	HUD.set_status({
		"hull": seen.get("hull", _seen_hull), "hull_max": int(Loadout.stats().get("hull", 2)),
		"battery": seen.get("battery", 1.0), "unbanked": seen.get("cargo", 0),
		"banked": seen.get("banked", 0), "cargo_max": _world.cargo_max,
		"depth": seen.get("depth", _view.survey["pos"].y * Tuning.DIG_TILE_M),
	})
	if _teach != null and not _finished:
		_teach.update(_delta, str(seen.get("program_state", "idle")) == "running")


## Messages for what the telemetry has just brought.
func _show_news(seen: Dictionary) -> void:
	if seen.is_empty():
		return
	_discover(seen.get("minerals", {}))
	if not _sent.is_empty() and seen.get("program_name", "") == _sent["name"]:
		_sent = {}
	var missed: int = seen.get("missed", 0)
	if missed > _seen_missed:
		_seen_missed = missed
		_sent = {}
		_view.show_news("NOT HEARD", "the bot is below the radio shadow", "hazard", 4.0)
		_editor.show_note("The bot is below the radio shadow: it did not hear that.", HudStyle.AMBER)
		_refresh_preview()
	var unused: int = seen.get("unused", 0)
	if unused > _seen_unused:
		_seen_unused = unused
		_view.show_news("NOTHING IN REACH", "kept for later", "info", 3.0)
	var echoes: Array = seen.get("echo_log", [])
	for i in range(_seen_echoes, echoes.size()):
		var found: String = echoes[i]
		_view.show_news("ECHO PROBE · %s" % {"rare": "RARE ORE", "void": "A VOID", "gas": "GAS"}.get(found, found),
			"", "powerup" if found == "rare" else "hazard", 4.0)
		Audio.sfx("powerup")
		if found == "rare":
			Link.radio("dig_echo_rare")
	_seen_echoes = echoes.size()
	var hull: int = seen.get("hull", _seen_hull)
	if hull < _seen_hull:
		_view.show_news("GAS EXPLOSION", "hull −%d" % (_seen_hull - hull), "hazard", 3.0)
		Audio.sfx("impact")
	_seen_hull = hull
	var lost: String = seen.get("lost", "")
	if lost != "" and _seen_lost == "":
		_seen_lost = lost
		Link.radio("dig_lost")


## The cyan path: the program the bot was running at the last ping, else the upload in
## flight, else the last dry run.
func _refresh_preview() -> void:
	var picture := _view.survey
	var running: Interpreter = picture.get("run")
	var sim := DigSim.from_survey(picture)
	if running != null:
		_preview = sim.run(running.fork(sim))
	elif not _sent.is_empty():
		_preview = sim.run_program(_sent["program"])
	elif not _simulated.is_empty():
		_preview = sim.run_program(_simulated)
	else:
		_preview = {}
	var path: Array[Dictionary] = []
	path.assign(_preview.get("path", []))
	_view.path = path
