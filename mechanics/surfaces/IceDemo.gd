extends Node
## Standalone Polar Rim ice demo: a short icy road with the CB-003 §2.2 rules.
## It sends commands by itself (three of them land on ice and wait); W/S/A/D/Space work too.
## Flags after `--`: --ice-tyres, --manual (no scripted commands), --camera-tier=N.

const CHUNKS: Array[String] = ["start", "first_ice", "ice_then_rock", "sheet", "pad"]
const DELAY := 1.5
## [displayed distance, command]: each one is sent so that it lands on a patch.
const SCRIPT_SENDS := [[100.0, "lane_right"], [140.0, "lane_left"],
	[180.0, "lane_left"], [314.0, "slow_down"]]
const INPUTS := {"move_up": "speed_up", "move_down": "slow_down", "move_left": "lane_left",
	"move_right": "lane_right", "primary": "jump"}

var _level: RunLevel
var _rover: IceRover
var _markers: IceMarkers
var _view: IceView
var _course: RunCourse
var _guides: RunLaneGuides
var _rover_view: Node3D
var _camera: Camera3D
var _snow: CPUParticles3D
var _next_send := 0
var _start := {}


func _ready() -> void:
	GameState.camera_tier = int(GameState.arg_value("--camera-tier", "3"))
	var joined := PolarSite.join(CHUNKS)
	_level = RunLevel.endless("polar_demo")
	_level.is_endless = false
	var pool: Dictionary = PolarSite.chunks()["chunks"]
	for id in CHUNKS:
		_level.append_chunk({"slope": pool[id]["slope"], "length": pool[id]["length"]})
	var track := IceTrack.new(joined["surfaces"], GameState.has_arg("--ice-tyres"))

	_rover = IceRover.new()
	_rover.level = _level
	_rover.ice = track
	_rover.end_distance = _level.length - 10.0
	_rover.speed = Tuning.RUN_SPEEDS[_rover.speed_step]
	_rover.battery_max = 60.0
	_rover.battery = 60.0
	_rover.drain_mult = float(PolarSite.data()["battery_drain_mult"])

	var feed := FeedView.new()
	add_child(feed)
	var env := MarsEnvironment.new()
	feed.world.add_child(env)
	PolarLook.dress(env)
	var road := RunRoad.build(-45.0, _level.length + 60.0, _level)
	road.material_override = PolarLook.ground_material()
	feed.world.add_child(road)
	_view = IceView.new()
	feed.world.add_child(_view)
	_view.build(_level, track)
	_course = RunCourse.new()
	feed.world.add_child(_course)
	_level.hazards = joined["hazards"]
	_course.build(_level, INF)
	_guides = RunLaneGuides.new()
	_guides.level = _level
	feed.world.add_child(_guides)
	_rover_view = preload("res://art/rover.tscn").instantiate()
	feed.world.add_child(_rover_view)
	_camera = Camera3D.new()
	_camera.fov = Tuning.RUN_CAM_FOV
	_camera.far = 600.0
	feed.world.add_child(_camera)
	_camera.make_current()
	_snow = PolarLook.snow()
	feed.world.add_child(_snow)

	HUD.clear()
	HUD.set_mode("run")
	HUD.set_hints("W/S speed · A/D lane · SPACE jump")
	HUD.set_telemetry_anchor(_rover_view)
	HUD.set_objective("POLAR RIM", "Set lane and speed before the ice")
	Link.reset(DELAY)
	Link.downlink_scale = 0.0   # live feed, delayed controls (CB-003 §0)
	_markers = IceMarkers.new()
	_markers.level = _level
	_markers.ice = track
	feed.world.add_child(_markers)
	_start = _rover.get_true_state()
	Link.set_craft(_rover)
	Link.command_arrived.connect(_rover.apply)
	_draw(_start)


func _unhandled_input(event: InputEvent) -> void:
	for action: String in INPUTS:
		if event.is_action_pressed(action):
			Link.send({"type": INPUTS[action]})
			get_viewport().set_input_as_handled()
			return


func _physics_process(delta: float) -> void:
	var from := _rover.distance
	_rover.step(delta)
	_course.collide(_rover, from)


func _process(_delta: float) -> void:
	var shown := Link.displayed_state()
	if shown.is_empty():
		shown = _start
	var d := float(shown["distance"])
	if not GameState.has_arg("--manual") and _next_send < SCRIPT_SENDS.size() \
			and d >= float(SCRIPT_SENDS[_next_send][0]):
		Link.send({"type": SCRIPT_SENDS[_next_send][1]})
		_next_send += 1
	_draw(shown)
	_guides.update(d)
	_markers.update(shown)
	_course.update_view(d)
	_view.update(d, float(shown["speed"]), Link.delay, Link.delay * Link.downlink_scale)
	HUD.set_status({"speed": float(shown["speed"]) * Tuning.RUN_KMH_PER_MPS,
		"speed_step": int(shown["speed_step"]) + 1, "speed_steps": Tuning.RUN_SPEEDS.size(),
		"hull": int(shown["hull"]), "hull_max": Tuning.HULL_MAX,
		"battery": float(shown.get("battery", 1.0))})


func _draw(shown: Dictionary) -> void:
	var pos: Vector3 = shown["position"]
	var d := -pos.z
	_rover_view.position = pos + Vector3(0.0, RunTerrain.bump(pos.x, d), 0.0)
	_rover_view.rotation.x = atan(_level.slope_at(d))
	var y := _level.height_at(d)
	var cam_x := pos.x * Tuning.RUN_CAM_LANE_FOLLOW
	_camera.position = Vector3(cam_x, y + Tuning.RUN_CAM_HEIGHT, pos.z + Tuning.RUN_CAM_BACK)
	_camera.look_at(Vector3(cam_x, y, pos.z - Tuning.RUN_CAM_LOOK_AHEAD))
	_snow.position = Vector3(0.0, y + 9.0, pos.z - 26.0)
