extends Node
## All the chase effects and sounds on a loop (CB-004). Stands alone; nothing
## here is in the Main flow. Each cycle: a strike marker counts down as a
## pursuer closes, the whistle, then the blast and a hit; every
## second cycle the pursuer is destroyed.
##
## Run:     tools/godot.sh --path . res://fx/chase/ChaseFxDemo.tscn [-- --camera-tier=N]
## Capture: ... --fixed-fps 60 -- --capture=out/chase.png --capture-after=6.25

const ROVER := preload("res://art/rover.tscn")
const LEAD_S := 6.0
const CYCLE_S := 10.0
const STRIKE := Vector3(Tuning.RUN_LANE_WIDTH, 0.0, -10.0)
const START_Z := -32.0

var _feed: FeedView
var _camera: Camera3D
var _pursuer: Node3D
var _marker: ChaseStrikeMarker
var _pulse := ChaseProximity.new()
var _sfx: ChaseSfx              # null while capturing
var _shake := ChaseShake.new()
var _time := 0.0
var _cycle := 0
var _landed := false


func _ready() -> void:
	GameState.camera_tier = 3
	Link.reset(0.0)
	HUD.clear()
	_build_world()
	# Silent while capturing: a sound still playing at quit leaks.
	if GameState.arg_value("--capture") == "":
		_sfx = ChaseSfx.new()
		add_child(_sfx)
	_feed.world.add_child(_pulse)
	_pulse.beat.connect(func(c: float) -> void: _play("heartbeat", linear_to_db(0.4 + 0.6 * c)))
	_begin()


func _process(delta: float) -> void:
	_time += delta
	if _time >= CYCLE_S:
		_time -= CYCLE_S
		_cycle += 1
		_begin()
	if not _landed:
		var left := LEAD_S - _time
		_pursuer.position.z = lerpf(START_Z, STRIKE.z, minf(_time / LEAD_S, 1.0))
		_pulse.set_closeness(lerpf(0.15, 1.0, _time / LEAD_S))
		_marker.set_countdown(left, LEAD_S)
		if _sfx != null:
			_sfx.incoming(_cycle, left)
		if left <= 0.0:
			_land()
	_shake.apply(_camera, delta, _feed.glitch.can_glitch())


func _begin() -> void:
	_landed = false
	_pursuer.visible = true
	_pursuer.position = Vector3(STRIKE.x, 0.0, START_Z)
	_marker = ChaseStrikeMarker.new()
	_marker.position = STRIKE
	_feed.world.add_child(_marker)


func _land() -> void:
	_landed = true
	_marker.queue_free()
	var kill := _cycle % 2 == 1
	var blast := ChaseBlast.spawn(_feed.world, STRIKE, _feed.glitch)
	var hit := ChaseHit.spawn(_feed.world, STRIKE, kill, _feed.glitch)
	blast.shake.connect(_shake.add)
	hit.shake.connect(_shake.add)
	_play("blast")
	_play("destroyed" if kill else "hit")
	_pursuer.visible = not kill
	_pulse.set_closeness(0.0 if kill else 0.3)


func _play(id: String, volume_db := 0.0) -> void:
	if _sfx != null:
		_sfx.play(id, 0.0, volume_db)


func _build_world() -> void:
	_feed = FeedView.new()
	add_child(_feed)
	var world := _feed.world
	var env := MarsEnvironment.new()
	env.fog_begin = 60.0
	env.fog_end = 320.0
	world.add_child(env)
	var ground := PlaneMesh.new()
	ground.size = Vector2(400.0, 400.0)
	world.add_child(ArtKit.part(ground, ArtKit.material(Color("a8603f"), 0.95)))
	var road := BoxMesh.new()
	road.size = Vector3(Tuning.RUN_LANE_WIDTH * Tuning.RUN_LANES, 0.02, 120.0)
	world.add_child(ArtKit.part(road, ArtKit.material(Color("7a432e"), 0.9), Vector3(0, 0.01, -50)))
	var line := BoxMesh.new()
	line.size = Vector3(0.08, 0.02, 2.0)
	var paint := ArtKit.material(Color("d9b79c"), 0.8)
	for lane in [-0.5, 0.5]:
		for i in 20:
			world.add_child(ArtKit.part(line, paint,
					Vector3(lane * Tuning.RUN_LANE_WIDTH, 0.03, 6.0 - i * 5.0)))
	_pursuer = Pursuer.new()
	_pursuer.rotation.y = PI   # running at the camera, down the strip
	world.add_child(_pursuer)
	world.add_child(ROVER.instantiate())
	_camera = Camera3D.new()
	_camera.fov = 62.0
	world.add_child(_camera)
	_camera.look_at_from_position(Vector3(0.0, 6.0, 9.0), Vector3(0.0, 0.8, -12.0))
	_camera.current = true
