extends Mission
## Run to the Mine (build prompt §5.2): a 3-lane runner under signal delay.
##
## The TRUE rover (RunRover) is simulated here and only ever changed by commands
## that arrive through Link. The rover on screen and the camera are drawn from
## Link.displayed_state(), so they are `delay` seconds old.
##
## Extra flags (after `--`): --run-level=01 picks levels/run_<id>.json,
## --run-start=<metres> starts further along the road, --run-send=jump,lane_left
## sends those commands one every Tuning.RUN_CAPTURE_SEND_S (both for captures).

const WORLD := preload("res://missions/run/RunWorld.tscn")
const LEVEL_PATH := "res://levels/run_%s.json"
const INPUT_COMMANDS := {
	"move_up": "speed_up", "move_down": "slow_down",
	"move_left": "lane_left", "move_right": "lane_right", "primary": "jump",
}
const ROAD_BEHIND_M := 45.0
const ROAD_BEYOND_M := 60.0
const MINE_SETBACK_M := 4.0   # the rover stops this far inside the entrance

var _level: RunLevel
var _rover := RunRover.new()
var _end := 0.0
var _start_pose := Vector3.ZERO
var _rover_view: Node3D
var _camera: Camera3D
var _markers: RunMarkers
var _pitch := 0.0
## Slope changes ahead: {at, from, to}; each is announced once.
var _slope_changes: Array[Dictionary] = []
var _next_slope_change := 0


func _ready() -> void:
	_level = RunLevel.load_file(LEVEL_PATH % GameState.arg_value("--run-level", "01"))
	if _level == null:
		set_process(false)
		set_physics_process(false)
		return
	_end = minf(_level.length, Tuning.pick(Tuning.RUN_LENGTH_M, Tuning.RUN_LENGTH_DEMO_M))
	_rover.end_distance = _end
	_rover.level = _level
	_rover.distance = clampf(float(GameState.arg_value("--run-start", "0")), 0.0, _end)
	_start_pose = _rover.get_true_state()["position"]
	_build_world()
	_find_slope_changes()

	Link.reset(Tuning.RUN_DELAY_START)
	Link.set_craft(self)
	Link.ramp_delay(Tuning.RUN_DELAY_END, _end / Tuning.RUN_SPEEDS[Tuning.RUN_START_STEP])
	Link.command_arrived.connect(_on_command_arrived)
	HUD.clear()
	HUD.set_mode("run")
	HUD.set_hints("W/S speed · A/D lane · SPACE jump")
	HUD.set_telemetry_anchor(_rover_view)
	Link.radio("run_start")
	Audio.music("run")
	_draw_displayed(0.0)
	_update_status({})
	_send_scripted(GameState.arg_value("--run-send"))


func _send_scripted(list: String) -> void:
	for type in list.split(",", false):
		await get_tree().create_timer(Tuning.RUN_CAPTURE_SEND_S).timeout
		Link.send({"type": type})


func _build_world() -> void:
	var feed := FeedView.new()
	add_child(feed)
	var world: Node3D = WORLD.instantiate()
	feed.world.add_child(world)
	world.add_child(RunRoad.build(-ROAD_BEHIND_M, _end + ROAD_BEYOND_M, _level))
	_rover_view = world.get_node("Rover")
	_camera = world.get_node("Camera")
	_camera.fov = Tuning.RUN_CAM_FOV
	var mine: Node3D = world.get_node("MineEntrance")
	mine.position = Vector3(0.0, _level.height_at(_end), -(_end - MINE_SETBACK_M))
	_markers = world.get_node("Markers")
	_markers.level = _level
	_markers.end_distance = _end


func _unhandled_input(event: InputEvent) -> void:
	if _finished or _level == null:
		return
	for action: String in INPUT_COMMANDS:
		if event.is_action_pressed(action):
			Link.send({"type": INPUT_COMMANDS[action]})
			get_viewport().set_input_as_handled()
			return


func _physics_process(delta: float) -> void:
	_rover.step(delta)


func _process(delta: float) -> void:
	var shown := Link.displayed_state()
	_draw_displayed(delta)
	_markers.update(shown)
	_update_status(shown)
	_announce_slopes(shown)
	if shown.get("distance", 0.0) >= _end - 0.05:
		GameState.hull = _rover.hull
		finish({
			"hits": Tuning.HULL_MAX - _rover.hull, "time": Link.now, "ore": GameState.ore,
		})


## Link calls this for every downlink snapshot.
func get_true_state() -> Dictionary:
	return _rover.get_true_state()


func _on_command_arrived(cmd: Dictionary) -> void:
	_rover.apply(cmd)


## Places the visible rover and the camera from what Earth has received so far.
func _draw_displayed(delta: float) -> void:
	var pos: Vector3 = Link.displayed_state().get("position", _start_pose)
	var d := -pos.z
	_rover_view.position = pos
	var target_pitch := atan(_level.slope_at(d))
	_pitch = target_pitch if delta <= 0.0 else lerpf(
		_pitch, target_pitch, 1.0 - exp(-Tuning.RUN_PITCH_FOLLOW * delta))
	_rover_view.rotation.x = _pitch
	var cam_x := pos.x * Tuning.RUN_CAM_LANE_FOLLOW
	var road_y := _level.height_at(d)
	_camera.position = Vector3(cam_x, road_y + Tuning.RUN_CAM_HEIGHT, pos.z + Tuning.RUN_CAM_BACK)
	# Aim level with the rover's road height so hills rise and crests drop in view.
	_camera.look_at(Vector3(cam_x, road_y, pos.z - Tuning.RUN_CAM_LOOK_AHEAD))


## Status panel, from the DISPLAYED state (what Earth knows).
func _update_status(shown: Dictionary) -> void:
	var d := float(shown.get("distance", _rover.distance))
	var slope := _level.slope_at(d)
	var status := {
		"speed": float(shown.get("speed", 0.0)) * Tuning.RUN_KMH_PER_MPS,
		"speed_step": int(shown.get("speed_step", Tuning.RUN_START_STEP)) + 1,
		"speed_steps": Tuning.RUN_SPEEDS.size(),
		"slope": clampf(slope / Tuning.RUN_SLOPE_ICON_FULL, -1.0, 1.0),
		"hull": int(shown.get("hull", Tuning.HULL_MAX)), "hull_max": Tuning.HULL_MAX,
		"ore": GameState.ore,
	}
	status.merge(slope_status(slope))
	HUD.set_status(status)


## {slope_label, slope_effect} for the status panel.
static func slope_status(slope: float) -> Dictionary:
	var mult := RunLevel.speed_mult(slope)
	if mult < 1.0:
		return {"slope_label": "UPHILL " + _percent(slope),
			"slope_effect": "speed %s · commands land closer" % _percent(mult - 1.0)}
	if mult > 1.0:
		return {"slope_label": "DOWNHILL " + _percent(slope),
			"slope_effect": "speed %s · commands land further" % _percent(mult - 1.0)}
	return {"slope_label": "FLAT", "slope_effect": ""}


func _find_slope_changes() -> void:
	var prev := 0.0
	for seg in _level.segments:
		var slope: float = seg["slope"]
		if seg["start"] > 0.0 and seg["start"] < _end \
				and RunLevel.speed_mult(slope) != RunLevel.speed_mult(prev):
			_slope_changes.append({"at": seg["start"], "from": prev, "to": slope})
		prev = slope
	while _next_slope_change < _slope_changes.size() \
			and _slope_changes[_next_slope_change]["at"] <= _rover.distance:
		_next_slope_change += 1


## Notifies about Tuning.RUN_SLOPE_WARN_S before the displayed rover reaches a change.
func _announce_slopes(shown: Dictionary) -> void:
	if _next_slope_change >= _slope_changes.size():
		return
	var change := _slope_changes[_next_slope_change]
	var d := float(shown.get("distance", _rover.distance))
	var v := maxf(float(shown.get("speed", 0.0)), 0.1)
	if (change["at"] - d) / v > Tuning.RUN_SLOPE_WARN_S:
		return
	_next_slope_change += 1
	var notice := slope_notice(change["from"], change["to"])
	HUD.notify(notice[0], "info", 3.0, notice[1])


## [text, subtext] for a slope change from grade `from` to grade `to`.
static func slope_notice(from: float, to: float) -> Array[String]:
	var m_from := RunLevel.speed_mult(from)
	var m_to := RunLevel.speed_mult(to)
	var effect := "speed %s" % _percent(m_to - 1.0) if m_to != 1.0 else "speed back to normal"
	if m_to < 1.0:
		return ["UPHILL AHEAD · " + _percent(to), effect + " · commands land closer"]
	if m_from < 1.0 and m_to > 1.0:
		return ["CREST AHEAD", "then downhill %s speed" % _percent(m_to - 1.0)]
	if m_to > 1.0:
		return ["DOWNHILL AHEAD · " + _percent(to), effect + " · commands land further"]
	if m_from < 1.0:
		return ["CREST AHEAD", "level ground · " + effect]
	return ["DIP AHEAD", "level ground · " + effect]


## 0.08 -> "+8%", -0.2 -> "−20%".
static func _percent(fraction: float) -> String:
	var p := roundi(fraction * 100.0)
	return ("+%d%%" % p) if p >= 0 else ("−%d%%" % -p)
