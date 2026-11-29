extends Node
## Look demo for the chase pursuer (CB-004): the boss running down the road behind
## the rover, through the feed. The road's stripes pass under it at its ground
## speed, so a sliding foot shows.
## Run: tools/godot.sh --path . art/enemies/PursuerDemo.tscn
## Keys: 1 idle, 2 walk, 3 run, up/down speed, C next camera.
## Capture: ... -- --capture=out/pursuer.png --capture-after=3 [--pursuer-gait=walk]
##   [--pursuer-speed=12] [--pursuer-view=front|side|chase|top] [--pursuer-phase=0.25]
##   (a phase freezes it that far through a stride) [--pursuer-mk1]

const ROVER := preload("res://art/rover.tscn")
const VIEWS: Array[String] = ["front", "side", "chase", "top"]
const STRIPE_GAP := 2.0
const ROAD_X := 3.0   # the pursuer's lane, so the rover does not hide its legs
const DT := 1.0 / 240.0

var _pursuer := Pursuer.new()
var _stripes := Node3D.new()
var _camera := Camera3D.new()
var _label := Label.new()
var _view := 0
var _travelled := 0.0
var _frozen := false


func _ready() -> void:
	GameState.camera_tier = 1 if GameState.has_arg("--pursuer-mk1") else 4
	var feed := FeedView.new()
	add_child(feed)
	var world := feed.world
	world.add_child(MarsEnvironment.new())

	var ground := PlaneMesh.new()
	ground.size = Vector2(400.0, 400.0)
	world.add_child(ArtKit.part(ground, ArtKit.material(Color("a8603f"), 0.95)))
	var road := BoxMesh.new()
	road.size = Vector3(Tuning.RUN_LANE_WIDTH * Tuning.RUN_LANES, 0.02, 200.0)
	world.add_child(ArtKit.part(road, ArtKit.material(Color("7a432e"), 0.9), Vector3(0, -0.01, 0)))
	var stripe := BoxMesh.new()
	stripe.size = Vector3(road.size.x, 0.02, 0.2)
	var paint := ArtKit.material(Color("c98a5e"), 0.9)
	for i in range(-30, 31):
		_stripes.add_child(ArtKit.part(stripe, paint, Vector3(0, -0.008, i * STRIPE_GAP)))
	world.add_child(_stripes)

	var rover: Node3D = ROVER.instantiate()
	rover.position = Vector3(0.0, 0.0, -7.0)
	world.add_child(rover)
	_pursuer.position = Vector3(ROAD_X, 0.0, 0.0)
	world.add_child(_pursuer)
	_pursuer.set_process(false)  # the demo drives it, so a phase can be frozen

	_camera.fov = Tuning.RUN_CAM_FOV
	world.add_child(_camera)
	_camera.current = true
	_view = maxi(VIEWS.find(GameState.arg_value("--pursuer-view")), 0)
	_place_camera()
	_label.position = Vector2(24, 20)
	_label.add_theme_font_size_override("font_size", 26)
	add_child(_label)

	var gait := GameState.arg_value("--pursuer-gait")
	_pursuer.play(gait if gait != "" else "run")
	var speed := GameState.arg_value("--pursuer-speed")
	_pursuer.set_speed(float(speed) if speed != "" else (1.5 if gait == "walk" else Tuning.RUN_SPEEDS[1]))
	var phase := GameState.arg_value("--pursuer-phase")
	if phase != "":
		_frozen = true
		# Settle the blend, then step on to the asked point of the stride.
		_advance(1.0)
		while _pursuer.gait != "idle" and absf(wrapf(_pursuer.phase() - float(phase), -0.5, 0.5)) > 0.02:
			_advance(DT)
	_show()


func _process(delta: float) -> void:
	if not _frozen:
		_advance(delta)
		_show()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed:
		return
	match key.keycode:
		KEY_1, KEY_2, KEY_3:
			_pursuer.play(Pursuer.GAITS[key.keycode - KEY_1])
		KEY_UP:
			_pursuer.set_speed(_pursuer.speed + 1.0)
		KEY_DOWN:
			_pursuer.set_speed(_pursuer.speed - 1.0)
		KEY_C:
			_view = (_view + 1) % VIEWS.size()
			_place_camera()


func _advance(seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		var step := minf(left, DT)
		_pursuer.animate(step)
		left -= step
		if _pursuer.gait != "idle":
			_travelled += _pursuer.speed * step


## The pursuer stays put and the road goes back (+Z) under it.
func _show() -> void:
	_stripes.position.z = fposmod(_travelled, STRIPE_GAP)
	_label.text = "%s  %.1f m/s  stride %.2f  [%s]" % [_pursuer.gait, _pursuer.speed,
			_pursuer.phase(), VIEWS[_view]]


func _place_camera() -> void:
	var at := Vector3(ROAD_X, 1.2, 0.0)
	match VIEWS[_view]:
		"front":  # from ahead and a little to one side, as the rover sees it, looking back up the road
			_camera.look_at_from_position(Vector3(1.6, 2.3, -4.6), at)
		"side":
			_camera.look_at_from_position(Vector3(ROAD_X - 3.4, 1.4, 0.0), at)
		"chase":  # the chase mission's camera: high, behind it (missions/chase/ChaseView.gd)
			_camera.look_at_from_position(Vector3(1.0, 9.0, 13.0), Vector3(1.0, 0.0, -22.0))
		"top":
			_camera.look_at_from_position(Vector3(ROAD_X, 6.0, -3.0), at)
