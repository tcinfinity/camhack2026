extends Mission
## Mining with blackout (build prompt §5.3). Levels 4a -> 4b -> 4c run inside this one
## mission. The TRUE rover lives in a MiningWorld and takes one action every
## Tuning.MINING_STEP_S; everything on screen comes from Link.displayed_state().
##
## Commands (all through Link.send): forward / turn_left / turn_right / drill for live
## driving, and `program` for an upload. Level files: see MiningWorld.gd.
## Solar conjunction (levels with a `rockfall` key, i.e. 4c): the countdown banner starts
## at the first upload, or at BLACKOUT_AT - WARN without one. Then Link.blackout, and
## ROCKFALL_AFTER seconds into it the rockfall lands on Mars: the level's `rockfall` cells
## plus one rock planted `rockfall_ahead` tiles in front of the TRUE rover. Earth only sees
## the rocks when telemetry carries them (key `fallen`), after the link returns.
##
## Capture flags: --level=4a|4b|4c picks the start level, --autoplay uploads each
## level's solution program (--autoplay=starter: its starter program), --warp=<seconds> simulates that much time before the first
## frame (so a mid-run state can be captured at once).

const MiningView := preload("res://missions/mining/MiningView.gd")
const LIVE_ACTIONS := {
	"move_up": "forward", "move_left": "turn_left", "move_right": "turn_right", "primary": "drill",
}

var _feed: FeedView
var _editor: BlockEditor
var _view: MiningView
var _world: MiningWorld
## Conjunction phase: "" none on this level | "waiting" | "warning" | "dark" | "over"
var _conj := ""
var _conj_timer := 0.0
var _level_time := 0.0
var _fallen: Array = []  # cell indices of rockfall rocks on Mars (telemetry key `fallen`)
var _seen_fallen := 0  # how many of them Earth has seen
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


func _ready() -> void:
	_feed = FeedView.new()
	add_child(_feed)
	_view = MiningView.new()
	_feed.world.add_child(_view)
	_add_editor()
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


func world() -> MiningWorld:
	return _world


func view() -> MiningView:
	return _view


func editor() -> BlockEditor:
	return _editor


## restart: the same level again after a loss (keeps the player's program).
func _start_level(index: int, restart := false) -> void:
	_conj = ""  # before Link.reset, which ends any blackout
	_level_index = index
	_level = MiningWorld.load_level(Tuning.MINING_LEVELS[index])
	_world = MiningWorld.new(_level)
	_interp = Interpreter.new()
	_live.clear()
	_ending = ""
	_step_timer = 0.0
	_from_pos = MiningView.cell_to_world(_world.pos)
	_from_yaw = MiningView.dir_to_yaw(_world.dir)
	_shown_hull = _world.hull
	_level_time = 0.0
	_fallen = []
	_seen_fallen = 0
	_autoplay_timer = Tuning.MINING_AUTOPLAY_AFTER_S if GameState.has_arg("--autoplay") else -1.0
	Link.reset(Tuning.MINING_DELAY)
	Link.set_craft(self)
	HUD.clear()
	HUD.set_mode("mining")
	HUD.set_hints("W/A/D drive · SPACE drill")
	HUD.set_telemetry_anchor(_view.rover)
	HUD.set_program_name("")
	HUD.notify("LEVEL %s · %s" % [str(_level.get("id", "")).to_upper(), _level.get("title", "")],
		"info", 6.0, _level.get("hint", ""))
	_view.build(_world)
	if not restart and _level.has("starter"):
		_editor.set_program(_level["starter"])
	if _level.has("rockfall"):
		_conj = "waiting"


## The block editor fills the right third, under the link panel and above the radio line.
func _add_editor() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5  # above the feed, below the HUD (10)
	add_child(layer)
	_editor = BlockEditor.new()
	_editor.anchor_left = 1.0
	_editor.anchor_right = 1.0
	_editor.anchor_bottom = 1.0
	_editor.offset_left = -HudStyle.INSET - Tuning.MINING_EDITOR_WIDTH
	_editor.offset_right = -HudStyle.INSET
	_editor.offset_top = Tuning.MINING_EDITOR_TOP
	_editor.offset_bottom = -Tuning.MINING_EDITOR_BOTTOM
	_editor.upload_requested.connect(upload)
	layer.add_child(_editor)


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
		"program_state": _interp.state,
		"fallen": _fallen.duplicate(),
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
		_interp.load_program(cmd.get("program", []), _world)
	elif type in LIVE_ACTIONS.values():
		_live.append(type)


func _physics_process(delta: float) -> void:
	_time += delta
	if _ending == "done":
		return
	_level_time += delta
	_tick_conjunction(delta)
	if _ending != "":
		_tick_ending(delta)
		return
	if _autoplay_timer >= 0.0:
		_autoplay_timer -= delta
		if _autoplay_timer < 0.0:
			var key := "starter" if GameState.arg_value("--autoplay") == "starter" else "solution"
			_editor.set_program(_level.get(key, []))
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
	if not _live.is_empty():
		_world.act(_live.pop_front())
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
	_end_timer = Link.delay + Tuning.MINING_RESULT_HOLD_S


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
	if _level_index + 1 < Tuning.MINING_LEVELS.size():
		_start_level(_level_index + 1)
	else:
		GameState.hull = _world.hull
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
	_view.show_ghost(get_true_state(), Debug.show_ghost)
	_editor.show_telemetry(seen.get("active_block", []), seen.get("program_state", "idle"))
	var hull: int = seen.get("hull", _world.hull)
	if hull < _shown_hull:
		HUD.notify("COLLISION", "hazard", 3.0, "hull −%d" % (_shown_hull - hull))
		Audio.sfx("impact")
	_shown_hull = hull
	HUD.set_status({
		"hull": hull, "hull_max": Tuning.HULL_MAX, "battery": seen.get("battery", 1.0),
		"ore": seen.get("ore", 0), "ore_goal": _world.goal,
	})
