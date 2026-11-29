extends Mission
## Mining with blackout (build prompt §5.3). Levels 4a -> 4b -> 4c run inside this one
## mission. The TRUE rover lives in a MiningWorld and takes one action every
## Tuning.MINING_STEP_S; everything on screen comes from Link.displayed_state().
##
## Commands (all through Link.send): forward / turn_left / turn_right / drill for live
## driving, `program` for an upload, and the interrupts `abort` (stop now) and `retreat`
## (drive back to the base pad, replanning every step). Interrupts travel with the
## normal delay and pre-empt the running program when they arrive. Level files: see MiningWorld.gd.
## Solar conjunction (levels with a `rockfall` key, i.e. 4c): the countdown banner starts
## at the first upload, or at BLACKOUT_AT - WARN without one. Then Link.blackout, and
## ROCKFALL_AFTER seconds into it the rockfall lands on Mars: the level's `rockfall` cells
## plus one rock planted `rockfall_ahead` tiles in front of the TRUE rover. Earth only sees
## the rocks when telemetry carries them (key `fallen`), after the link returns.
##
## Live hazards (CB-001 §5.3): HazardDirector times them (warning lead >= delay + FEED_DELAY + 2 s).
## The warning is told to Earth at once (banner, marked tiles, tracked countdown); the
## strike lands on Mars at strike_at (MiningWorld.strike) and Earth sees what changed
## through telemetry (key `changes`), one delay later like everything else.
##
## Capture flags: --level=4a|4b|4c picks the start level, --autoplay uploads each
## level's solution program (--autoplay=starter: its starter program; --autoplay=<file>.json:
## that program), --hazard=quake|
## eruption|debris warns one on the 3x3 tiles three ahead of the rover at 0.5 s,
## --interrupt=abort|retreat sends that interrupt 6 s into the level, --warp=<seconds> simulates that much time before the first
## frame (so a mid-run state can be captured at once).

const MiningView := preload("res://missions/mining/MiningView.gd")
const CAPTURE_INTERRUPT_AT := 6.0  # --interrupt: seconds into the level
const LIVE_ACTIONS := {
	"move_up": "forward", "move_left": "turn_left", "move_right": "turn_right", "primary": "drill",
}

var _feed: FeedView
var _editor: BlockEditor
var _editor_frame: Control  # follows the feed's 16:9 rect, as the HUD does
var _objective_args: Array = []  # last values sent to HUD.set_objective
var _view: MiningView
var _world: MiningWorld
## Conjunction phase: "" none on this level | "waiting" | "warning" | "dark" | "over"
var _conj := ""
var _conj_timer := 0.0
var _level_time := 0.0
var _fallen: Array = []  # cell indices of rockfall rocks on Mars (telemetry key `fallen`)
var _seen_fallen := 0  # how many of them Earth has seen
var _hazards: HazardDirector
var _level_hazards: Array = []  # hazard defs from the level file not warned yet, by "at"
var _hazard_ui := {}  # hazard id -> {"handle": int, "strike_at": float, "type": String}
var _changes: Array = []  # tiles hazards changed on Mars, [[cell, tile], ...] (telemetry)
var _seen_changes := 0
var _shown_stunned := false
var _retreating := false
var _program_name := ""  # telemetry: the upload running, or "RETREAT" / "ABORTED"
var _interp := Interpreter.new()
var _level := {}
var _level_index := 0
var _live: Array[String] = []  # live-drive actions that have arrived, one per step
var _step_timer := 0.0
var _from_pos := Vector3.ZERO  # the true pose glides from here to the world's pose
var _from_yaw := 0.0
var _ending := ""  # "" playing | "won" | "hull" | "battery" | "done" (mission finished)
var _end_timer := 0.0
var _autoplay_timer := -1.0
var _shown_hull := 0
var _time := 0.0
var _crashes := 0
var _ore_total := 0
var _completed: Array[String] = []  # level ids won this run (for the sites, CB-001 §5.2)


func _ready() -> void:
	_feed = FeedView.new()
	add_child(_feed)
	_view = MiningView.new()
	_feed.world.add_child(_view)
	_add_editor()
	_hazards = HazardDirector.new()
	_hazards.manual = true  # advanced in _physics_process, in step with the rover
	_hazards.hazard_warned.connect(_on_hazard_warned)
	_hazards.hazard_struck.connect(_on_hazard_struck)
	add_child(_hazards)
	Link.command_arrived.connect(_on_command_arrived)
	Link.blackout_ended.connect(_on_blackout_ended)
	Audio.music("mining")
	var first: int = Tuning.pick(0, Tuning.MINING_DEMO_START_LEVEL)
	var wanted := Tuning.MINING_LEVELS.find(GameState.arg_value("--level"))
	_start_level(wanted if wanted >= 0 else first)
	Link.radio("mining_start")
	_warp(float(GameState.arg_value("--warp", "0")))


## Jumps to a level by id ("4a" | "4b" | "4c"), as on entering it.
func start_level(id: String) -> void:
	_start_level(maxi(Tuning.MINING_LEVELS.find(id), 0))


## Starts a level from data (tests: a level with extra hazards).
func start_level_data(level: Dictionary) -> void:
	_start_level(maxi(Tuning.MINING_LEVELS.find(str(level.get("id", ""))), 0), false, level)


func hazards() -> HazardDirector:
	return _hazards


## HUD track handle of a warned hazard's area, or -1.
func hazard_track(id: int) -> int:
	return _hazard_ui.get(id, {}).get("handle", -1)


func world() -> MiningWorld:
	return _world


func view() -> MiningView:
	return _view


func editor() -> BlockEditor:
	return _editor


## restart: the same level again after a loss (keeps the player's program).
## data: the level to play instead of the file (tests).
func _start_level(index: int, restart := false, data := {}) -> void:
	_conj = ""  # before Link.reset, which ends any blackout
	_level_index = index
	_level = data if not data.is_empty() else MiningWorld.load_level(Tuning.MINING_LEVELS[index])
	_world = MiningWorld.new(_level)
	_interp = Interpreter.new()
	_retreating = false
	_program_name = ""
	_live.clear()
	_ending = ""
	_step_timer = 0.0
	_from_pos = MiningView.cell_to_world(_world.pos)
	_from_yaw = MiningView.dir_to_yaw(_world.dir)
	_shown_hull = _world.hull
	_level_time = 0.0
	_fallen = []
	_seen_fallen = 0
	_reset_hazards()
	_autoplay_timer = Tuning.MINING_AUTOPLAY_AFTER_S if GameState.has_arg("--autoplay") else -1.0
	Link.reset(Tuning.MINING_DELAY)
	Link.set_craft(self)
	HUD.clear()
	HUD.set_mode("mining")
	HUD.set_hints("W/A/D drive · SPACE drill")
	HUD.set_telemetry_anchor(_view.rover)
	HUD.set_program_name("")
	_objective_args = []  # HUD.clear() dropped the objective; resend it
	HUD.notify("LEVEL %s · %s" % [str(_level.get("id", "")).to_upper(), _level.get("title", "")],
		"info", 6.0, _level.get("hint", ""))
	_view.build(_world)
	if not restart and _level.has("starter"):
		_editor.set_program(_level["starter"])
	if _level.has("rockfall"):
		_conj = "waiting"


## The block editor fills the right third, under the link panel and above the radio line,
## inside the feed's 16:9 rect like the HUD (so on a 16:10 screen it stays off the bars
## and lines up with the HUD blocks).
func _add_editor() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5  # above the feed, below the HUD (10)
	add_child(layer)
	_editor_frame = Control.new()
	_editor_frame.name = "EditorFrame"
	_editor_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_editor_frame)
	_feed.resized.connect(_fit_editor)
	_editor = BlockEditor.new()
	_editor.anchor_left = 1.0
	_editor.anchor_right = 1.0
	_editor.anchor_bottom = 1.0
	_editor.offset_left = -HudStyle.INSET - Tuning.MINING_EDITOR_WIDTH
	_editor.offset_right = -HudStyle.INSET
	_editor.offset_top = Tuning.MINING_EDITOR_TOP
	_editor.offset_bottom = -Tuning.MINING_EDITOR_BOTTOM
	_editor.upload_requested.connect(upload)
	_editor.interrupt_requested.connect(send_interrupt)
	_editor_frame.add_child(_editor)
	_fit_editor()


## Matches the editor's frame to the feed's 16:9 rect (FeedView._feed_rect, as HUD uses).
func _fit_editor() -> void:
	var r: Rect2 = _feed._feed_rect()
	_editor_frame.position = r.position
	_editor_frame.size = r.size


func level_id() -> String:
	return _level.get("id", "")


func _warp(seconds: float) -> void:
	var dt := 1.0 / Engine.physics_ticks_per_second
	for i in int(seconds / dt):
		Link.advance(dt)
		_physics_process(dt)


## Sends a program to the rover as one packet. The block editor calls this.
func upload(program: Array, program_name: String) -> void:
	Link.send({
		"type": "program", "name": program_name, "program": program,
		"size_bytes": JSON.stringify(program).length(),
	})
	HUD.set_program_name(program_name)
	Audio.sfx("upload")
	if _conj == "waiting":
		_start_countdown()


## "abort" | "retreat": sent like any command, with the normal delay.
func send_interrupt(type: String) -> void:
	Link.send({"type": type, "label": type.to_upper()})
	Audio.sfx("upload")


## Link snapshots this about ten times a second (CONTRACTS §1).
func get_true_state() -> Dictionary:
	var k := smoothstep(0.0, 1.0, clampf(_step_timer / Tuning.MINING_STEP_S, 0.0, 1.0))
	return {
		"position": _from_pos.lerp(MiningView.cell_to_world(_world.pos), k),
		"rotation": lerp_angle(_from_yaw, MiningView.dir_to_yaw(_world.dir), k),
		"hull": _world.hull,
		"battery": _world.battery(),
		"ore": _world.ore,
		"drilled": _world.drilled.duplicate(),
		"active_block": _interp.active_path.duplicate(),
		"program_state": "running" if _retreating else _interp.state,
		"program_name": _program_name,
		"fallen": _fallen.duplicate(),
		"changes": _changes.duplicate(),
		"stunned": _world.stunned > 0,
	}


func _unhandled_input(event: InputEvent) -> void:
	if _ending != "":
		return
	for action: String in LIVE_ACTIONS:
		if event.is_action_pressed(action):
			Link.send({"type": LIVE_ACTIONS[action]})


func _on_command_arrived(cmd: Dictionary) -> void:
	if _ending != "":
		return
	var type: String = cmd.get("type", "")
	if type == "program":
		_retreating = false
		_program_name = str(cmd.get("name", ""))
		_interp.load_program(cmd.get("program", []), _world)
	elif type == "abort" or type == "retreat":
		_interp.stop()
		_live.clear()
		_retreating = type == "retreat"
		_program_name = "RETREAT" if _retreating else "ABORTED"
	elif type in LIVE_ACTIONS.values():
		_live.append(type)


func _physics_process(delta: float) -> void:
	_time += delta
	if _ending == "done":
		return
	var before := _level_time
	_level_time += delta
	if before < CAPTURE_INTERRUPT_AT and _level_time >= CAPTURE_INTERRUPT_AT \
			and GameState.arg_value("--interrupt") in ["abort", "retreat"]:
		send_interrupt(GameState.arg_value("--interrupt"))
	_tick_conjunction(delta)
	# Earth hears a warning at once, so none is given while the link is down: it waits.
	while not _level_hazards.is_empty() and not Link.is_blackout() \
			and _level_time >= float(_level_hazards[0].get("at", 0.0)):
		_hazards.schedule(_hazard_def(_level_hazards.pop_front()))
	_hazards.advance()
	if _ending != "":
		_tick_ending(delta)
		return
	if _autoplay_timer >= 0.0:
		_autoplay_timer -= delta
		if _autoplay_timer < 0.0:
			var arg := GameState.arg_value("--autoplay")
			var program: Variant = JSON.parse_string(FileAccess.get_file_as_string(arg)) \
				if arg.ends_with(".json") else _level.get("starter" if arg == "starter" else "solution", [])
			_editor.set_program(program if program is Array else [])
			_editor.upload()
	_step_timer += delta
	if _step_timer >= Tuning.MINING_STEP_S:
		_step_timer -= Tuning.MINING_STEP_S
		_step()


## One 0.5 s step of the TRUE rover: a live command if one has arrived, else the program.
func _step() -> void:
	_from_pos = MiningView.cell_to_world(_world.pos)
	_from_yaw = MiningView.dir_to_yaw(_world.dir)
	var hull_before := _world.hull
	if _world.stunned > 0:
		_world.stunned -= 1  # caught in a quake: this step is lost
		return
	if not _live.is_empty():
		_world.act(_live.pop_front())
	elif _retreating:
		var op := _world.route_step(_world.base)
		if op == "":
			_retreating = false  # home, or no way through
		else:
			_world.act(op)
	else:
		_interp.step()
	if _world.hull < hull_before:
		_crashes += 1
		_live.clear()
	if _world.is_won():
		_end("won")
	elif _world.hull <= 0:
		_end("hull")
	elif _world.battery() <= 0.0:
		_end("battery")


## The level is decided on Mars now; Earth sees it one delay later, then we move on.
func _end(kind: String) -> void:
	_ending = kind
	_interp.stop()
	_end_timer = Tuning.FEED_DELAY + Tuning.MINING_RESULT_HOLD_S


func _tick_ending(delta: float) -> void:
	if Link.is_blackout():
		return  # Earth can't see the result yet; the hold resumes when the link is back
	var before := _end_timer
	_end_timer -= delta
	var hold: float = Tuning.MINING_RESULT_HOLD_S
	if before > hold and _end_timer <= hold:
		match _ending:
			"won":
				HUD.notify("LEVEL COMPLETE", "pickup", hold, "%d / %d collected" % [_world.ore, _world.goal])
			"hull":
				HUD.notify("ROVER LOST", "hazard", hold, "restarting level")
			"battery":
				HUD.notify("BATTERY EMPTY", "hazard", hold, "restarting level")
	if _end_timer > 0.0:
		return
	if _ending != "won":
		_start_level(_level_index, true)
		return
	GameState.ore += _world.ore
	_ore_total += _world.ore
	_completed.append(str(_level.get("id", "")))
	if _level_index + 1 < Tuning.MINING_LEVELS.size():
		_start_level(_level_index + 1)
	else:
		GameState.hull = _world.hull
		MiningSites.record_completed(_completed)  # Deep Canyon hosts 4c
		_ending = "done"
		finish({"ore": _ore_total, "hits": _crashes, "time": _time})


# --- Solar conjunction (4c) -------------------------------------------------

func _tick_conjunction(delta: float) -> void:
	match _conj:
		"waiting":
			var at: float = Tuning.pick(Tuning.MINING_BLACKOUT_AT, Tuning.MINING_BLACKOUT_AT_DEMO)
			if _level_time >= at - _warn_s():
				_start_countdown()
		"warning":
			_conj_timer -= delta
			if _conj_timer <= 0.0:
				_conj = "dark"
				_conj_timer = Tuning.MINING_ROCKFALL_AFTER
				HUD.clear_banner()  # the loss-of-signal screen takes over
				Link.blackout(Tuning.pick(Tuning.MINING_BLACKOUT_DURATION,
					Tuning.MINING_BLACKOUT_DURATION_DEMO))
		"dark":
			if _conj_timer > 0.0:
				_conj_timer -= delta
				if _conj_timer <= 0.0:
					_rockfall()


func _warn_s() -> float:
	return Tuning.pick(Tuning.MINING_BLACKOUT_WARN, Tuning.MINING_BLACKOUT_WARN_DEMO)


func _start_countdown() -> void:
	_conj = "warning"
	_conj_timer = _warn_s()
	HUD.banner("SOLAR CONJUNCTION IN", "critical", _conj_timer)
	Link.radio("mining_conjunction")


## On Mars, during the blackout. Rocks never land on the rover's own tile.
func _rockfall() -> void:
	var ahead := int(_level.get("rockfall_ahead", 0))
	if ahead > 0:
		# The planted rock: try the planned distance, then nearer, then further.
		for k in [ahead, ahead - 1, ahead + 1]:
			var p: Vector2i = _world.pos + MiningWorld.DIRS[_world.dir] * k
			if k > 0 and _world.tile(p) == MiningWorld.GROUND:
				_drop(p)
				break
	for c: Array in _level.get("rockfall", []):
		var p := Vector2i(int(c[0]), int(c[1]))
		if p != _world.pos and _world.tile(p) != MiningWorld.BASE:
			_drop(p)


func _drop(p: Vector2i) -> void:
	var cell := p.x + p.y * MiningWorld.SIZE
	if cell in _fallen:
		return
	_world.set_rock(p)
	_fallen.append(cell)


func _on_blackout_ended() -> void:
	# Once finished (F1 mid-blackout), Main's Link.reset ends the blackout while this
	# node still exists; a radio line sent now would land in the next step.
	if _finished:
		return
	if _conj == "dark":
		_conj = "over"
		if not _fallen.is_empty():
			Link.radio("mining_restored")


## Draws rockfall rocks as telemetry reveals them, with hazard brackets for a while.
func _show_fallen(seen: Array) -> void:
	if seen.size() <= _seen_fallen:
		return
	for i in range(_seen_fallen, seen.size()):
		var cell: int = seen[i]
		var rock := _view.drop_rock(Vector2i(cell % MiningWorld.SIZE, cell / MiningWorld.SIZE))
		if rock != null:
			var handle := HUD.track(rock, "hazard", "ROCKFALL", {"size": Vector3(1.0, 1.0, 1.0)})
			get_tree().create_timer(Tuning.MINING_ROCKFALL_TRACK_S).timeout.connect(
				HUD.untrack.bind(handle))
	HUD.notify("ROCKFALL DURING LOSS OF SIGNAL", "hazard", 5.0,
		"%d new rocks · one on the rover's route" % (seen.size() - _seen_fallen))
	Audio.sfx("impact")
	_seen_fallen = seen.size()


func _process(_delta: float) -> void:
	var seen := Link.displayed_state()
	if seen.is_empty():
		seen = {
			"position": MiningView.cell_to_world(_world.pos),
			"rotation": MiningView.dir_to_yaw(_world.dir),
			"hull": _world.hull, "battery": _world.battery(), "ore": 0,
		}
	_view.show_state(seen)
	_show_fallen(seen.get("fallen", []))
	_show_changes(seen.get("changes", []))
	_update_hazard_ui(bool(seen.get("stunned", false)))
	_view.show_ghost(get_true_state(), Debug.show_ghost)
	_editor.show_telemetry(seen.get("active_block", []), seen.get("program_state", "idle"),
		seen.get("program_name", ""))
	var hull: int = seen.get("hull", _world.hull)
	if hull < _shown_hull:
		HUD.notify("COLLISION", "hazard", 3.0, "hull −%d" % (_shown_hull - hull))
		Audio.sfx("impact")
	_shown_hull = hull
	_update_objective(int(seen.get("ore", 0)))
	HUD.set_status({
		"hull": hull, "hull_max": Tuning.HULL_MAX, "battery": seen.get("battery", 1.0),
		"ore": seen.get("ore", 0), "ore_goal": _world.goal,
	})


# --- Live hazards (CB-001 §5.3) ---------------------------------------------

const HAZARD_TEXT := {
	"quake": ["QUAKE WARNING", "QUAKE"],
	"eruption": ["ERUPTION · LAVA FLOW", "LAVA"],
	"debris": ["DEBRIS INBOUND", "DEBRIS"],
}


func _reset_hazards() -> void:
	_hazards.clear()
	for ui: Dictionary in _hazard_ui.values():
		HUD.untrack(ui["handle"])
	_hazard_ui.clear()
	_changes = []
	_seen_changes = 0
	_shown_stunned = false
	_view.shake(0.0)
	_level_hazards = _level.get("hazards", []).duplicate(true)
	var capture := GameState.arg_value("--hazard")
	if capture in HAZARD_TEXT:
		var centre := _world.pos + MiningWorld.DIRS[_world.dir] * 3
		var tiles: Array = []
		for dy in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				tiles.append([centre.x + dx, centre.y + dy])
		_level_hazards.append({"type": capture, "at": 0.5, "tiles": tiles})
	_level_hazards.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.get("at", 0.0)) < float(b.get("at", 0.0)))


## A level-file hazard ([x, y] pairs) as a HazardDirector def (Vector2i tiles).
static func _hazard_def(entry: Dictionary) -> Dictionary:
	var h := entry.duplicate(true)
	for key: String in ["tiles", "rocks"]:
		if h.has(key):
			var cells: Array = []
			for c: Variant in h[key]:
				cells.append(c if c is Vector2i else Vector2i(int(c[0]), int(c[1])))
			h[key] = cells
	return h


## Earth is told at once: banner, the area marked on the grid, a tracked countdown.
func _on_hazard_warned(h: Dictionary) -> void:
	_world.warnings.append(h)  # the rover's sensors know at once (CB-001 §5.3)
	var text: Array = HAZARD_TEXT.get(h["type"], [str(h["type"]).to_upper(), "HAZARD"])
	# No countdown on the banner: the one countdown is the area chip, from strike_at and
	# Link.now (the strike's own clock). The banner goes at the strike.
	HUD.banner(text[0], "danger")
	Audio.sfx("alarm")
	var marker := _view.mark_area(h["id"], h.get("tiles", []), h["type"])
	var handle := HUD.track(marker, "hazard", "%s · %d s" % [text[1], ceili(float(h["lead"]))],
		{"size": MiningView.area_size(h.get("tiles", []))})
	_hazard_ui[h["id"]] = {"handle": handle, "strike_at": h["strike_at"], "type": h["type"]}


## On Mars at strike_at. Earth drops the marker now (it knows the time) and sees the
## result when telemetry carries it.
func _on_hazard_struck(h: Dictionary) -> void:
	_world.warnings = _world.warnings.filter(func(w: Dictionary) -> bool: return w["id"] != h["id"])
	var hull_before := _world.hull
	_changes.append_array(_world.strike(h))
	if _world.hull < hull_before:
		_crashes += 1
		_live.clear()
		if _world.hull <= 0 and _ending == "":
			_end("hull")
	var ui: Dictionary = _hazard_ui.get(h["id"], {})
	if not ui.is_empty():
		HUD.untrack(ui["handle"])
		_hazard_ui.erase(h["id"])
	_view.clear_area(h["id"])
	if _hazard_ui.is_empty() and _conj != "warning":  # never hide the conjunction countdown
		HUD.clear_banner()


## Countdown labels, the quake shake, and the stun notice.
func _update_hazard_ui(stunned: bool) -> void:
	var shake := 0.0
	for id: int in _hazard_ui:
		var ui: Dictionary = _hazard_ui[id]
		var left := maxf(float(ui["strike_at"]) - Link.now, 0.0)
		var text: Array = HAZARD_TEXT.get(ui["type"], ["", "HAZARD"])
		HUD.update_track(ui["handle"], "%s · %d s" % [text[1], ceili(left)])
		if ui["type"] == "quake" and left < Tuning.MINING_QUAKE_SHAKE_S:
			shake = maxf(shake, Tuning.MINING_QUAKE_SHAKE_M * (1.0 - left / Tuning.MINING_QUAKE_SHAKE_S))
	_view.shake(shake)
	if stunned and not _shown_stunned:
		HUD.notify("ROVER STUNNED", "hazard", 3.0, "caught in the quake · %d steps lost" % Tuning.MINING_QUAKE_STUN_STEPS)
	_shown_stunned = stunned


## Draws what hazards changed, as telemetry reveals it, with one tracked label per batch.
func _show_changes(seen: Array) -> void:
	if seen.size() <= _seen_changes:
		return
	var tiles: Array = []
	var lava := 0
	for i in range(_seen_changes, seen.size()):
		var change: Array = seen[i]
		var p := Vector2i(int(change[0]) % MiningWorld.SIZE, int(change[0]) / MiningWorld.SIZE)
		if _view.apply_change(p, change[1]) != null:
			tiles.append(p)
			if change[1] == MiningWorld.LAVA:
				lava += 1
	_seen_changes = seen.size()
	if tiles.is_empty():
		return
	var what := "LAVA" if lava == tiles.size() else "ROCKS"
	var handle := HUD.track(_view.area_marker(tiles), "hazard", "%s · %d TILES" % [what, tiles.size()],
		{"size": MiningView.area_size(tiles)})
	get_tree().create_timer(Tuning.MINING_ROCKFALL_TRACK_S).timeout.connect(HUD.untrack.bind(handle))
	HUD.notify("LAVA FLOW" if what == "LAVA" else "TERRAIN CHANGED", "hazard", 4.0,
		"%d tiles now impassable" % tiles.size())
	Audio.sfx("impact")


# --- Objective (CB-001 §4) -----------------------------------------------------

## MINE · <SITE>, the level's goal, ore as Earth has seen it, and on 4c the time to the
## conjunction until it begins. Sent to the HUD only when something changed.
func _update_objective(seen_ore: int) -> void:
	var site_id := MiningSites.site_for_level(str(_level.get("id", "")))
	var place: String = MiningSites.load_site(site_id).get("name", "") if site_id != "" \
		else str(_level.get("title", ""))
	var detail := "%d / %d ore" % [seen_ore, _world.goal]
	var left := -1.0
	match _conj:
		"waiting":
			left = Tuning.pick(Tuning.MINING_BLACKOUT_AT, Tuning.MINING_BLACKOUT_AT_DEMO) - _level_time
		"warning":
			left = _conj_timer
	if left >= 0.0:
		var secs := ceili(left)
		detail = "conjunction in %d:%02d" % [secs / 60, secs % 60]
	var text: String = _level.get("objective", "Drill %d deposit%s%s." % [_world.goal,
		"" if _world.goal == 1 else "s", ", then return to the base pad" if _world.must_return else ""])
	var args := ["MINE · " + place.to_upper(), text, float(seen_ore) / maxf(_world.goal, 1.0), detail]
	if args != _objective_args:
		_objective_args = args
		HUD.set_objective(args[0], args[1], args[2], args[3])
