extends Mission
## Run to the Mine (build prompt §5.2): a 3-lane runner under signal delay.
##
## The TRUE rover (RunRover) is simulated here and only ever changed by commands
## that arrive through Link. The rover on screen and the camera are drawn from
## Link.displayed_state(), so they are `delay` seconds old.
##
## Extra flags (after `--`): --run-level=01 picks levels/run_<id>.json,
## --run-start=<metres> starts further along the road (for captures).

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


func _ready() -> void:
	_level = RunLevel.load_file(LEVEL_PATH % GameState.arg_value("--run-level", "01"))
	if _level == null:
		set_process(false)
		set_physics_process(false)
		return
	_end = minf(_level.length, Tuning.pick(Tuning.RUN_LENGTH_M, Tuning.RUN_LENGTH_DEMO_M))
	_rover.end_distance = _end
	_rover.distance = clampf(float(GameState.arg_value("--run-start", "0")), 0.0, _end)
	_start_pose = _rover.get_true_state()["position"]
	_build_world()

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
	_draw_displayed()


func _build_world() -> void:
	var feed := FeedView.new()
	add_child(feed)
	var world: Node3D = WORLD.instantiate()
	feed.world.add_child(world)
	world.add_child(RunRoad.build(-ROAD_BEHIND_M, _end + ROAD_BEYOND_M))
	_rover_view = world.get_node("Rover")
	_camera = world.get_node("Camera")
	_camera.fov = Tuning.RUN_CAM_FOV
	var mine: Node3D = world.get_node("MineEntrance")
	mine.position.z = -(_end - MINE_SETBACK_M)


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


func _process(_delta: float) -> void:
	_draw_displayed()
	if Link.displayed_state().get("distance", 0.0) >= _end - 0.05:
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
func _draw_displayed() -> void:
	var pos: Vector3 = Link.displayed_state().get("position", _start_pose)
	_rover_view.position = pos
	var cam_x := pos.x * Tuning.RUN_CAM_LANE_FOLLOW
	_camera.position = Vector3(cam_x, Tuning.RUN_CAM_HEIGHT, pos.z + Tuning.RUN_CAM_BACK)
	_camera.look_at(Vector3(cam_x, 0.0, pos.z - Tuning.RUN_CAM_LOOK_AHEAD))
