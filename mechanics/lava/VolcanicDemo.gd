extends Node
## Standalone volcanic scenery demo: the rover drives itself through the
## Cinder Fields. Flags after `--`: --preset=hell, --camera-tier=N, --from=metres.

const LENGTH_M := 700.0
const SPEED_MPS := 12.0

var _level: RunLevel
var _scenery: VolcanicScenery
var _rover: Node3D
var _camera: Camera3D
var _distance := 0.0


func _ready() -> void:
	GameState.camera_tier = int(GameState.arg_value("--camera-tier", "3"))
	var preset := GameState.arg_value("--preset", "cinder")
	_distance = float(GameState.arg_value("--from", "0"))
	_level = RunLevel.endless("volcanic_demo")
	_level.is_endless = false
	_level.append_chunk({"slope": 0.0, "length": LENGTH_M})

	var feed := FeedView.new()
	add_child(feed)
	var env := MarsEnvironment.new()
	feed.world.add_child(env)
	VolcanicLook.dress(env, preset)
	var road := RunRoad.build(_distance - 45.0, _distance + 360.0, _level)
	road.material_override = VolcanicLook.ground_material(preset)
	feed.world.add_child(road)
	_scenery = VolcanicScenery.new(preset,
		func(x: float, d: float) -> float: return RunTerrain.height(_level, x, d))
	feed.world.add_child(_scenery)
	_scenery.add_range(_distance - 45.0, _distance + 360.0)
	_rover = preload("res://art/rover.tscn").instantiate()
	feed.world.add_child(_rover)
	_camera = Camera3D.new()
	_camera.fov = Tuning.RUN_CAM_FOV
	_camera.far = 600.0
	feed.world.add_child(_camera)
	_camera.make_current()
	HUD.clear()
	HUD.set_mode("run")
	HUD.set_objective("CINDER FIELDS" if preset == "cinder" else "THE FURNACE", "Scenery demo")
	_draw()


func _process(delta: float) -> void:
	_distance += SPEED_MPS * delta
	_draw()


func _draw() -> void:
	var y := _level.height_at(_distance)
	_rover.position = Vector3(0.0, y + RunTerrain.bump(0.0, _distance), -_distance)
	_camera.position = Vector3(0.0, y + Tuning.RUN_CAM_HEIGHT, -_distance + Tuning.RUN_CAM_BACK)
	_camera.look_at(Vector3(0.0, y, -_distance - Tuning.RUN_CAM_LOOK_AHEAD))
	_scenery.update(_camera)
