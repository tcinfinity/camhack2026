extends Mission
## Mining with blackout (build prompt §5.3). Levels 4a -> 4b -> 4c run inside this one
## mission. The TRUE rover lives in a MiningWorld and takes one action every
## Tuning.MINING_STEP_S; everything on screen comes from Link.displayed_state().
##
## Commands (all through Link.send): forward / turn_left / turn_right / drill for live
## driving, and `program` for an upload. Level files: see MiningWorld.gd.
## Capture flags: --level=4a|4b|4c picks the start level, --autoplay uploads each
## level's solution program, --warp=<seconds> simulates that much time before the first
## frame (so a mid-run state can be captured at once).

const MiningView := preload("res://missions/mining/MiningView.gd")
const LIVE_ACTIONS := {
	"move_up": "forward", "move_left": "turn_left", "move_right": "turn_right", "primary": "drill",
}

var _feed: FeedView
var _editor: BlockEditor
var _view: MiningView
var _world: MiningWorld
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
	var first: int = Tuning.pick(0, Tuning.MINING_DEMO_START_LEVEL)
	var wanted := Tuning.MINING_LEVELS.find(GameState.arg_value("--level"))
	_start_level(wanted if wanted >= 0 else first)
	Link.radio("mining_start")
	_warp(float(GameState.arg_value("--warp", "0")))


func _start_level(index: int) -> void:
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
	if _editor.program.is_empty() and _level.has("starter"):
		_editor.set_program(_level["starter"])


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
	if _ending != "":
		_tick_ending(delta)
		return
	if _autoplay_timer >= 0.0:
		_autoplay_timer -= delta
		if _autoplay_timer < 0.0:
			_editor.set_program(_level.get("solution", []))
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
		_start_level(_level_index)
		return
	GameState.ore += _world.ore
	_ore_total += _world.ore
	if _level_index + 1 < Tuning.MINING_LEVELS.size():
		_start_level(_level_index + 1)
	else:
		GameState.hull = _world.hull
		_ending = "done"
		finish({"ore": _ore_total, "hits": _crashes, "time": _time})


func _process(_delta: float) -> void:
	var seen := Link.displayed_state()
	if seen.is_empty():
		seen = {
			"position": MiningView.cell_to_world(_world.pos),
			"rotation": MiningView.dir_to_yaw(_world.dir),
			"hull": _world.hull, "battery": _world.battery(), "ore": 0,
		}
	_view.show_state(seen)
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
