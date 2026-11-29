extends Node3D
## Draws the chase as Earth sees it: road, hazards, the rover, the Echo and its
## copies. The strike marker, missile and blast are combat/StrikeView; the
## rules are ChaseRules.

const ENVIRONMENT := preload("res://fx/MarsEnvironment.tscn")
const ROVER := preload("res://art/rover.tscn")
const HAZARDS := {"rock": preload("res://art/rock.tscn"), "crack": preload("res://art/lava_crack.tscn")}
const GHOST := preload("res://bosses/mk1_ghost.gdshader")
const PURSUER := preload("res://art/enemies/pursuer.tscn")
const CAM_HEIGHT := 9.0        # high and far back, so the Echo is in shot
const CAM_BACK := 25.0
const CAM_LOOK_AHEAD := 10.0
const CHANGE_LANE_MPS := 9.0

var rover: Node3D
var pursuer: Node3D
var level := RunLevel.endless("chase")

var _camera := Camera3D.new()
var _guides := RunLaneGuides.new()
var _markers := RunMarkers.new()
var _horizon: RunHorizon
var _dust: RunDust
var _fakes: Array[Node3D] = []


func build(hazards: Array[Dictionary]) -> void:
	# Long enough for a run held open by a last missile, at full speed.
	var length := (Tuning.CHASE_SECONDS + 2.0 * Tuning.CHASE_MISSILE_LEAD) * Tuning.RUN_SPEEDS[-1] + 120.0
	level.append_chunk({"slope": 0.0, "length": length})
	var env := ENVIRONMENT.instantiate()
	add_child(env)
	var road := RunRoadStream.new()
	add_child(road)
	road.start(level, -60.0, length, -60.0, Tuning.RUN_ROAD_NEAR_M)
	var dressing := RunDressing.new()
	add_child(dressing)
	dressing.build(level, -60.0, length)
	_camera.fov = Tuning.RUN_CAM_FOV
	_camera.far = 600.0
	add_child(_camera)
	_camera.current = true
	var atmosphere := RunAtmosphere.new()
	add_child(atmosphere)
	atmosphere.setup(env, _camera)
	_guides.level = level
	add_child(_guides)
	_markers.level = level
	add_child(_markers)
	_horizon = RunHorizon.new()
	add_child(_horizon)
	_dust = RunDust.new()
	add_child(_dust)
	for h in hazards:
		var item: Node3D = HAZARDS[h["type"]].instantiate()
		item.position = on_road(int(h["lane"]), float(h["at"]))
		add_child(item)
	rover = ROVER.instantiate()
	add_child(rover)
	pursuer = _make_pursuer()
	add_child(pursuer)
	HUD.track(pursuer, "hazard", "ECHO", {"size": Vector3(3.0, 2.4, 2.4)})
	for i in Tuning.RUN_LANES - 1:
		var fake := _make_pursuer()
		_haunt(fake)
		fake.visible = false
		add_child(fake)
		_fakes.append(fake)


## `shown` is the telemetry on screen.
func update(shown: Dictionary, delta: float) -> void:
	var pos: Vector3 = shown["position"]
	var d := -pos.z
	rover.position = pos + Vector3(0.0, RunTerrain.bump(pos.x, d), 0.0)
	var down: bool = shown["outcome"] == "destroyed"
	var behind := d - float(shown["gap"])
	_place_echo(pursuer, float(shown["pursuer_x"]), behind, delta, down)
	var lanes: Array = shown["fakes"]
	for i in _fakes.size():
		var fake := _fakes[i]
		var appearing := not fake.visible
		fake.visible = i < lanes.size()
		if fake.visible:
			var x := RunRover.lane_x(int(lanes[i]))
			if appearing:
				fake.position.x = x
			_place_echo(fake, x, behind, delta, false)
	var cam_x := pos.x * Tuning.RUN_CAM_LANE_FOLLOW
	_camera.position = Vector3(cam_x, CAM_HEIGHT, pos.z + CAM_BACK)
	_camera.look_at(Vector3(cam_x, 0.0, pos.z - CAM_LOOK_AHEAD))
	_guides.update(d)
	_markers.update(shown)
	_horizon.follow(_camera.position, 0.0)
	_dust.follow(rover.position, float(shown["speed"]), pos.y > 0.15)


func on_road(lane: int, distance: float) -> Vector3:
	var x := RunRover.lane_x(lane)
	return Vector3(x, RunTerrain.height(level, x, distance), -distance)


func _place_echo(echo: Node3D, x: float, distance: float, delta: float, down: bool) -> void:
	echo.position = Vector3(move_toward(echo.position.x, x, delta * CHANGE_LANE_MPS), 0.0, -distance)
	echo.rotation.z = 1.4 if down else 0.0
	(echo as Pursuer).pace = 0.0 if down else 1.0


## The Mirror's Mk I artefacts, so a copy can be told from the real one.
func _haunt(echo: Node3D) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = GHOST
	mat.set_shader_parameter("albedo", Color("7a5a8a"))
	for mesh: MeshInstance3D in echo.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = mat


func _make_pursuer() -> Node3D:
	return PURSUER.instantiate()
