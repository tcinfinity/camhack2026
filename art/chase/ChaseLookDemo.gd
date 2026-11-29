extends Node
## Flies the run camera along the chase track. Stands alone; not in Main.
##
## Run:     tools/godot.sh --path . res://art/chase/ChaseLookDemo.tscn
## Options: --camera-tier=N · --start=<m> · --speed=<m/s> · --crowd (stand-ins on
##          the ridge, for scale)

const ROVER := preload("res://art/rover.tscn")
const ROCK := preload("res://art/rock.tscn")
const LAVA := preload("res://art/lava_crack.tscn")

var _scenery: ChaseScenery
var _camera: Camera3D
var _rover: Node3D
var _distance := 0.0
var _speed := 0.0


func _ready() -> void:
	_distance = float(GameState.arg_value("--start", "0"))
	_speed = float(GameState.arg_value("--speed", str(Tuning.RUN_SPEEDS[Tuning.RUN_START_STEP])))
	GameState.camera_tier = int(GameState.arg_value("--camera-tier", "4"))
	HUD.clear()
	HUD.set_mode("")
	var feed := FeedView.new()
	add_child(feed)
	_camera = Camera3D.new()
	_camera.fov = Tuning.RUN_CAM_FOV
	_camera.far = 1500.0
	feed.world.add_child(_camera)
	_camera.current = true
	_scenery = ChaseScenery.new()
	feed.world.add_child(_scenery)
	_scenery.setup(_camera)
	_rover = ROVER.instantiate()
	feed.world.add_child(_rover)
	for h: Dictionary in ChaseArena.level(8).hazards:
		for lane: float in h["lanes"]:
			var piece: Node3D = (ROCK if h["type"] == "rock" else LAVA).instantiate()
			var x := RunRover.lane_x(int(lane))
			piece.position = Vector3(x, ChaseArena.height(x, h["at"]), -h["at"])
			feed.world.add_child(piece)
	if GameState.has_arg("--crowd"):
		var dark := ArtKit.material(ChaseRidge.ROCK, 1.0)
		dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dark.disable_fog = true
		for at in ChaseRidge.stand_points(9):
			var body := CapsuleMesh.new()
			body.radius = 0.6
			body.height = 2.6
			var figure := ArtKit.part(body, dark, at + Vector3.UP * 1.2)
			figure.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_scenery.ridge.add_child(figure)
	_place()


func _process(delta: float) -> void:
	_distance += _speed * delta
	_place()


func _place() -> void:
	_rover.position = Vector3(0.0, ChaseArena.height(0.0, _distance), -_distance)
	_camera.position = Vector3(0.0, Tuning.RUN_CAM_HEIGHT, -_distance + Tuning.RUN_CAM_BACK)
	_camera.look_at(Vector3(0.0, 0.0, -_distance - Tuning.RUN_CAM_LOOK_AHEAD))
	_scenery.follow(_distance)
