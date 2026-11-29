extends Node
## The orbital weapons on their own (CB-005 step 8): a straight road and a
## stand-in target to call them down on.
##
## Run:  tools/godot.sh --path . res://combat/ArsenalDemo.tscn [-- --autoplay]
## Keys: 1 2 3 interceptor on that lane · Q W E laser. Options: --weapon=laser
## (autoplay), --feed-delay=<s>.
## Capture: ... -- --autoplay --capture=out/arsenal.png --capture-after=3.2

const ROVER := preload("res://art/rover.tscn")
const SPEED := 12.0
const TARGET_LANE := 1
const AHEAD_M := 30.0

var arsenal := EarthArsenal.new()
var view: ArsenalView

var _feed: FeedView
var _rover: Node3D
var _target: Node3D
var _camera: Camera3D
var _distance := 0.0
var _old_feed_delay := 0.0


func _ready() -> void:
	_old_feed_delay = Tuning.FEED_DELAY
	Tuning.FEED_DELAY = maxf(float(GameState.arg_value("--feed-delay", str(Tuning.FEED_DELAY))), 0.0)
	Link.reset(1.0)
	for id in EarthArsenal.IDS:
		EarthArsenal.grant(id)
	GameState.camera_tier = 3
	HUD.clear()
	HUD.set_mode("run")
	HUD.set_hints("1 2 3 orbital interceptor · Q W E laser array")
	_feed = FeedView.new()
	add_child(_feed)
	var env := MarsEnvironment.new()
	env.fog_begin = 80.0
	env.fog_end = 340.0
	_feed.world.add_child(env)
	var ground := PlaneMesh.new()
	ground.size = Vector2(300.0, 4000.0)
	_feed.world.add_child(ArtKit.part(ground, ArtKit.material(Color("a8603f"), 0.95),
			Vector3(0, -0.02, -1900)))
	var line := BoxMesh.new()
	line.size = Vector3(0.1, 0.02, 3.0)
	var paint := ArtKit.material(Color("d9b79c"), 0.8)
	for lane in [-1.5, -0.5, 0.5, 1.5]:
		for i in 300:
			_feed.world.add_child(ArtKit.part(line, paint,
					Vector3(lane * Tuning.RUN_LANE_WIDTH, 0.0, -i * 8.0)))
	_rover = ROVER.instantiate()
	_feed.world.add_child(_rover)
	var skin := ArtKit.material(Color("1d1a26"), 0.6, 0.3, 0.0, 0.6)
	_target = ArtKit.part(ArtKit.sphere(1.1, 2.0), skin)
	_feed.world.add_child(_target)
	_camera = Camera3D.new()
	_camera.fov = 62.0
	_feed.world.add_child(_camera)
	_camera.current = true
	_camera.rotation.x = -0.28
	add_child(arsenal)
	view = ArsenalView.new(arsenal, func(lane: int, at: float) -> Vector3:
		return Vector3(RunRover.lane_x(lane), 0.0, -at))
	view.glitch = _feed.glitch
	_feed.world.add_child(view)
	_move()
	if GameState.has_arg("--autoplay"):
		var weapon := "laser_array" if GameState.arg_value("--weapon") == "laser" else "orbital_interceptor"
		_call.call_deferred(weapon, TARGET_LANE)


func _exit_tree() -> void:
	Tuning.FEED_DELAY = _old_feed_delay


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	var lane := [KEY_1, KEY_2, KEY_3].find(key.physical_keycode)
	if lane >= 0:
		_call("orbital_interceptor", lane)
	lane = [KEY_Q, KEY_W, KEY_E].find(key.physical_keycode)
	if lane >= 0:
		_call("laser_array", lane)


## Aims where a target holding its place ahead of the rover will be.
func _call(weapon: String, lane: int) -> void:
	var lead: float = arsenal.info(weapon)["lead_s"] + Tuning.FEED_DELAY
	if not arsenal.fire(weapon, lane, _distance + SPEED * lead + AHEAD_M):
		HUD.notify(arsenal.can_fire(weapon)["reason"], "info", 1.5)


func _physics_process(delta: float) -> void:
	_distance += SPEED * delta
	_move()


func _move() -> void:
	_rover.position = Vector3(0.0, 0.0, -_distance)
	_target.position = Vector3(RunRover.lane_x(TARGET_LANE), 1.0, -_distance - AHEAD_M)
	_camera.position = Vector3(0.0, 9.0, -_distance + 24.0)
