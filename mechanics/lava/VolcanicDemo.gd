extends Node
## Standalone volcanic demo: a road through the Cinder Fields with lava bombs,
## flows and an ash cloud under a 1.5 s command delay. The rover is sent round
## them by itself; W/S/A/D/Space work too.
## Flags after `--`: --preset=hell, --camera-tier=N, --manual (no scripted
## commands), --from=metres, --pool (the site's own road chunks, hardest last,
## with rocks and cracks, run through VolcanicRun as a surface run would),
## --still=lava_flow|lava_bomb (a parked rover and a near camera: one hazard,
## warned at once, to watch it arrive and cool).

const LENGTH_M := 700.0
const POOL_ROAD: Array[String] = ["start", "bomb", "flow_left", "ash", "crack", "twin_bombs",
	"gauntlet", "pad"]
const DELAY := 1.5
const EVENTS := [
	{"type": "lava_bomb", "lane": 1, "at": 90.0},
	{"type": "lava_flow", "side": "left", "reach": 2, "at": 170.0},
	{"type": "ash_cloud", "at": 235.0},
	{"type": "lava_bomb", "lanes": [0, 2], "at": 340.0},
	{"type": "lava_flow", "side": "right", "reach": 2, "at": 440.0},
]
## [displayed distance, command]
const SCRIPT_SENDS := [[52.0, "lane_left"], [118.0, "lane_right"], [124.0, "lane_right"],
	[292.0, "lane_left"], [385.0, "lane_left"]]
const INPUTS := {"move_up": "speed_up", "move_down": "slow_down", "move_left": "lane_left",
	"move_right": "lane_right", "primary": "jump"}

var _level: RunLevel
var _pool: VolcanicRun        # --pool only
var _course: RunCourse
var _scenery: VolcanicScenery
var _hazards: LavaHazards
var _rover: RunRover
var _rover_view: Node3D
var _markers: RunMarkers
var _guides: RunLaneGuides
var _camera: Camera3D
var _next_send := 0
var _start := {}


func _ready() -> void:
	GameState.camera_tier = int(GameState.arg_value("--camera-tier", "3"))
	var preset := GameState.arg_value("--preset", "cinder")
	var from := float(GameState.arg_value("--from", "0"))
	_level = RunLevel.endless("volcanic_demo")
	_level.is_endless = false
	if GameState.has_arg("--pool"):
		_append_pool()
	else:
		_level.append_chunk({"slope": 0.0, "length": LENGTH_M})

	_rover = RunRover.new()
	_rover.level = _level
	_rover.distance = from
	_rover.speed = Tuning.RUN_SPEEDS[_rover.speed_step]
	_rover.end_distance = _level.length - 10.0

	var feed := FeedView.new()
	add_child(feed)
	var env := MarsEnvironment.new()
	feed.world.add_child(env)
	var road := Node3D.new()
	road.add_child(RunRoad.build(from - 45.0, _level.length + 60.0, _level))
	feed.world.add_child(road)
	_pool = VolcanicRun.new()
	feed.world.add_child(_pool)
	_pool.setup(_level, env, road, preset)
	_scenery = _pool.scenery
	_hazards = _pool.hazards
	if GameState.has_arg("--pool"):
		_course = RunCourse.new()
		feed.world.add_child(_course)
		_course.build(_level, INF)
	_guides = RunLaneGuides.new()
	_guides.level = _level
	feed.world.add_child(_guides)
	_rover_view = preload("res://art/rover.tscn").instantiate()
	feed.world.add_child(_rover_view)
	_camera = Camera3D.new()
	_camera.fov = Tuning.RUN_CAM_FOV
	_camera.far = 1000.0
	feed.world.add_child(_camera)
	_camera.make_current()

	HUD.clear()
	HUD.set_mode("run")
	HUD.set_hints("W/S speed · A/D lane · SPACE jump")
	HUD.set_telemetry_anchor(_rover_view)
	HUD.set_objective("CINDER FIELDS" if preset == "cinder" else "THE FURNACE",
		"Leave the marked lanes before it lands")
	Link.reset(DELAY)
	_markers = RunMarkers.new()
	_markers.level = _level
	feed.world.add_child(_markers)
	if GameState.arg_value("--still") != "":
		set_physics_process(false)
		var type := GameState.arg_value("--still")
		_hazards.call_in({"type": type, "at": from + 16.0, "lane": 0, "side": "left", "reach": 2})
	elif not GameState.has_arg("--pool"):
		_hazards.add_events(EVENTS.filter(func(e: Dictionary) -> bool: return e["at"] > from))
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
	_pool.tick(_rover)
	if _course != null:
		_course.collide(_rover, from)


func _process(_delta: float) -> void:
	var shown := Link.displayed_state()
	if shown.is_empty():
		shown = _start
	var d := float(shown["distance"])
	while not GameState.has_arg("--manual") and not GameState.has_arg("--pool") and _next_send < SCRIPT_SENDS.size() \
			and d >= float(SCRIPT_SENDS[_next_send][0]):
		Link.send({"type": SCRIPT_SENDS[_next_send][1]})
		_next_send += 1
	_draw(shown)
	if GameState.arg_value("--still") != "":
		var at := -_rover_view.position.z + 16.0
		_camera.position = Vector3(3.5, _level.height_at(at) + 5.0, -(at - 10.0))
		_camera.look_at(Vector3(-2.0, _level.height_at(at), -at))
		_hazards.tick(_rover)
	_guides.update(d)
	_markers.update(shown)
	_pool.update(_camera, d)
	if _course != null:
		_course.update_view(d)
	HUD.set_status({"speed": float(shown["speed"]) * Tuning.RUN_KMH_PER_MPS,
		"speed_step": int(shown["speed_step"]) + 1, "speed_steps": Tuning.RUN_SPEEDS.size(),
		"hull": int(shown["hull"]), "hull_max": Tuning.HULL_MAX})


func _draw(shown: Dictionary) -> void:
	var pos: Vector3 = shown["position"]
	var d := -pos.z
	_rover_view.position = pos + Vector3(0.0, RunTerrain.bump(pos.x, d), 0.0)
	var y := _level.height_at(d)
	var cam_x := pos.x * Tuning.RUN_CAM_LANE_FOLLOW
	_camera.position = Vector3(cam_x, y + Tuning.RUN_CAM_HEIGHT, pos.z + Tuning.RUN_CAM_BACK)
	_camera.look_at(Vector3(cam_x, y, pos.z - Tuning.RUN_CAM_LOOK_AHEAD))


## A road from the volcanic pool, as RunGenerator would lay it.
func _append_pool() -> void:
	var chunks: Dictionary = VolcanicSite.chunks()["chunks"]
	for id in POOL_ROAD:
		var chunk: Dictionary = chunks[id].duplicate(true)
		for key: String in ["hazards", "events"]:
			for e: Dictionary in chunk.get(key, []):
				e["at"] = _level.length + float(e["at"])
		_level.append_chunk(chunk)
