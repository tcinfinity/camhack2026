extends Node
## The interceptor on its own (CB-004 §2): a straight road, a stand-in pursuer
## holding lane 2 that the countdown has to be timed against.
##
## Run:  tools/godot.sh --path . res://combat/InterceptorDemo.tscn [-- --autoplay]
## Keys: 1 2 3 mark a lane. Options: --feed-delay=<s>.
## Capture: ... -- --autoplay --capture=out/strike.png --capture-after=1.5

const Interceptor := preload("res://combat/Interceptor.gd")
const ROVER := preload("res://art/rover.tscn")
const SPEED := 12.0
const GAP_M := 12.0
const PURSUER_LANE := 1

var interceptor: Node
var view: StrikeView

var _feed: FeedView
var _rover: Node3D
var _pursuer: Node3D
var _camera: Camera3D
var _distance := 0.0
var _old_feed_delay := 0.0


func _ready() -> void:
	_old_feed_delay = Tuning.FEED_DELAY
	Tuning.FEED_DELAY = maxf(float(GameState.arg_value("--feed-delay", str(Tuning.FEED_DELAY))), 0.0)
	Link.reset(1.0)
	GameState.camera_tier = 3
	HUD.clear()
	HUD.set_mode("run")
	HUD.set_hints("1 2 3 mark a lane: the interceptor lands 6 s later")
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
	_pursuer = ArtKit.part(ArtKit.sphere(1.1, 2.0), skin)
	_feed.world.add_child(_pursuer)
	_camera = Camera3D.new()
	_camera.fov = 62.0
	_feed.world.add_child(_camera)
	_camera.current = true
	_camera.rotation.x = -0.28
	interceptor = Interceptor.new()
	interceptor.aim = func(_lane: int) -> float: return _distance + SPEED * interceptor.lead_s - GAP_M
	interceptor.targets = func() -> Array:
		return [{"id": "pursuer", "lane": PURSUER_LANE, "at": _distance - GAP_M}]
	interceptor.shown.connect(func(_s: Dictionary, hits: Array) -> void:
		HUD.notify("PURSUER HIT" if "pursuer" in hits else "MISSED", "info", 3.0))
	add_child(interceptor)
	view = StrikeView.new(interceptor, func(lane: int, at: float) -> Vector3:
		return Vector3(RunRover.lane_x(lane), 0.0, -at))
	_feed.world.add_child(view)
	_move()
	if GameState.has_arg("--autoplay"):
		interceptor.strike.call_deferred(PURSUER_LANE)


func _exit_tree() -> void:
	Tuning.FEED_DELAY = _old_feed_delay


func _physics_process(delta: float) -> void:
	_distance += SPEED * delta
	_move()


func _move() -> void:
	_rover.position = Vector3(0.0, 0.0, -_distance)
	_pursuer.position = Vector3(RunRover.lane_x(PURSUER_LANE), 1.0, -_distance + GAP_M)
	_camera.position = Vector3(0.0, 9.0, -_distance + 24.0)
