extends Node
## A still for checking the lava's look at each graphics quality: the Run's
## camera behind a parked rover on Mars, the distant volcano erupting, lava
## bombs falling on looping arcs (as RunSky throws them), lava cracks on the
## road and a hazard lava flow beside it.
## Run: godot --path . res://art/volcanic/LavaGallery.tscn -- --graphics=ultra
##   [--camera-tier=N] [--gallery=desert|site] --capture=out/x.png --capture-after=4
## "site" is the Cinder Fields (VolcanicRun's look) instead of the desert.

const LENGTH_M := 400.0
const AT_M := 40.0
const FALL_S := 3.2
## Bombs: [lane, seconds offset, metres ahead of the rover]
const BOMBS: Array = [[0, 0.0, 22.0], [2, 1.4, 30.0], [1, 2.3, 48.0]]

var _level: RunLevel
var _bombs: Array[Node3D] = []
var _time := 0.0


func _ready() -> void:
	GameState.camera_tier = int(GameState.arg_value("--camera-tier", "4"))
	var site := GameState.arg_value("--gallery", "desert") == "site"
	_level = RunLevel.endless("lava_gallery")
	_level.is_endless = false
	_level.append_chunk({"slope": 0.0, "length": LENGTH_M})
	var feed := FeedView.new()
	add_child(feed)
	var env := MarsEnvironment.new()
	feed.world.add_child(env)
	var road := Node3D.new()
	road.add_child(RunRoad.build(-60.0, LENGTH_M, _level))
	feed.world.add_child(road)
	var y := _level.height_at(AT_M)
	if site:
		var run := VolcanicRun.new()
		feed.world.add_child(run)
		run.setup(_level, env, road)
		set_meta("run", run)
	else:
		var volcano: Node3D = preload("res://art/volcano.tscn").instantiate()
		volcano.scale = Tuning.RUN_VOLCANO_SCALE
		volcano.position = Vector3(0.0, y, -AT_M) + Tuning.RUN_VOLCANO_OFFSET
		feed.world.add_child(volcano)
		volcano.set("erupting", true)
		for i in 3:
			var crack: Node3D = preload("res://art/lava_crack.tscn").instantiate()
			var d := AT_M + 16.0 + i * 11.0
			crack.position = Vector3(RunRover.lane_x(i), _level.height_at(d), -d)
			feed.world.add_child(crack)
	var flow := LavaSheet.flow(_level, -9.0, -1.2, AT_M + 26.0, 2.5)
	feed.world.add_child(flow)
	for b: Array in BOMBS:
		var bomb: Node3D = preload("res://art/lava_bomb.tscn").instantiate()
		feed.world.add_child(bomb)
		_bombs.append(bomb)
	var rover: Node3D = preload("res://art/rover.tscn").instantiate()
	rover.position = Vector3(RunRover.lane_x(1), y, -AT_M)
	feed.world.add_child(rover)
	var camera := Camera3D.new()
	camera.fov = Tuning.RUN_CAM_FOV
	camera.far = 1000.0
	feed.world.add_child(camera)
	camera.position = Vector3(0.0, y + Tuning.RUN_CAM_HEIGHT, -AT_M + Tuning.RUN_CAM_BACK)
	camera.look_at(Vector3(0.0, y, -AT_M - Tuning.RUN_CAM_LOOK_AHEAD))
	camera.make_current()
	set_meta("camera_node", camera)
	HUD.clear()


func _process(delta: float) -> void:
	_time += delta
	for i in _bombs.size():
		var b: Array = BOMBS[i]
		var k := fposmod(_time + float(b[1]), FALL_S) / FALL_S
		var d := AT_M + float(b[2])
		var target := Vector3(RunRover.lane_x(int(b[0])), _level.height_at(d), -d)
		var drop := Tuning.RUN_FALL_HEIGHT * (1.0 - k * k)
		_bombs[i].position = target + Tuning.RUN_BOMB_FROM * (1.0 - k) + Vector3(0.0, drop, 0.0)
	if has_meta("run"):
		var run: VolcanicRun = get_meta("run")
		run.update(get_meta("camera_node"), AT_M)
