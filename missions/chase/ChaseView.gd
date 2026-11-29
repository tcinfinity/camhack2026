extends Node3D
## Draws the chase as Earth sees it: road, hazards, the rover, the Echo and its
## copies. The strike marker, missile and blast here are the stand-in for
## combat/StrikeView. The rules are ChaseRules.

const ENVIRONMENT := preload("res://fx/MarsEnvironment.tscn")
const ROVER := preload("res://art/rover.tscn")
const HAZARDS := {"rock": preload("res://art/rock.tscn"), "crack": preload("res://art/lava_crack.tscn")}
const GHOST := preload("res://bosses/mk1_ghost.gdshader")
const PURSUER_SCENE := "res://art/enemies/pursuer.tscn"   # ws4; a placeholder until it lands
const ECHO_GLOW := Color("ff5b8f")
const MARK := Color("6fe3e8")
const MARK_NOW := Color("ffb03a")
const CAM_HEIGHT := 9.0        # high and far back, so the Echo is in shot
const CAM_BACK := 25.0
const CAM_LOOK_AHEAD := 10.0
const CHANGE_LANE_MPS := 9.0
const MISSILE_SEEN_S := 1.2    # the missile is in shot this long before it lands
const MISSILE_HEIGHT := 45.0

var rover: Node3D
var pursuer: Node3D
var level := RunLevel.endless("chase")

var _camera := Camera3D.new()
var _guides := RunLaneGuides.new()
var _markers := RunMarkers.new()
var _horizon: RunHorizon
var _dust: RunDust
var _fakes: Array[Node3D] = []
var _marker: Node3D
var _marker_mat: StandardMaterial3D
var _marker_track := -1
var _missile: Node3D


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
	_marker = _make_marker()
	_missile = ArtKit.part(ArtKit.cylinder(0.45, 3.2, 12), ArtKit.material(MARK_NOW, 0.4, 0.0, 3.0))
	_missile.visible = false
	add_child(_missile)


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


## The marked stretch of lane, `left` seconds before Earth sees it land.
func show_marker(lane: int, at: float, left: float, urgent: bool) -> void:
	_marker.visible = true
	_marker.position = on_road(lane, at) + Vector3(0.0, 0.18, 0.0)
	var pulse := 0.5 + 0.5 * sin(Link.now * TAU * (4.0 if urgent else 1.5))
	_marker_mat.albedo_color = Color(MARK_NOW if urgent else MARK, lerpf(0.25, 0.55, pulse))
	var label := "MISSILE · LANE %d · %.1f s" % [lane + 1, left]
	if _marker_track < 0:
		_marker_track = HUD.track(_marker, "info", label, {"size": Vector3(2.8, 1.6, 2.8)})
	HUD.update_track(_marker_track, label)
	_missile.visible = left < MISSILE_SEEN_S
	_missile.position = _marker.position + Vector3(0.0, MISSILE_HEIGHT * left / MISSILE_SEEN_S, 0.0)


## The missile lands: the marker goes and the blast fills the stretch.
func blast(lane: int, at: float) -> void:
	_marker.visible = false
	_missile.visible = false
	HUD.untrack(_marker_track)
	_marker_track = -1
	for i in 5:
		var mat := ArtKit.material(Color("ffb06a"), 0.6, 0.0, 2.5)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var along := at + (i - 2) * Tuning.CHASE_BLAST_HALF_M * 0.4
		var ball := ArtKit.part(ArtKit.sphere(1.0, 2.0, 12), mat, on_road(lane, along) + Vector3.UP)
		ball.scale = Vector3.ONE * 0.3
		add_child(ball)
		var tween := ball.create_tween().set_parallel()
		tween.tween_property(ball, "scale", Vector3.ONE * 3.0, 0.7).set_ease(Tween.EASE_OUT)
		tween.tween_property(mat, "albedo_color:a", 0.0, 0.7)
		tween.chain().tween_callback(ball.queue_free)


func on_road(lane: int, distance: float) -> Vector3:
	var x := RunRover.lane_x(lane)
	return Vector3(x, RunTerrain.height(level, x, distance), -distance)


func _place_echo(echo: Node3D, x: float, distance: float, delta: float, down: bool) -> void:
	echo.position = Vector3(move_toward(echo.position.x, x, delta * CHANGE_LANE_MPS), 0.0, -distance)
	echo.rotation.z = 1.4 if down else 0.0
	if "pace" in echo:
		echo.set("pace", 0.0 if down else 1.0)


## The Mirror's Mk I artefacts, so a copy can be told from the real one.
func _haunt(echo: Node3D) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = GHOST
	mat.set_shader_parameter("albedo", Color("7a5a8a"))
	for mesh: MeshInstance3D in echo.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = mat


func _make_marker() -> Node3D:
	var root := Node3D.new()
	root.visible = false
	add_child(root)
	_marker_mat = StandardMaterial3D.new()
	_marker_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_marker_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_marker_mat.disable_fog = true
	var strip := BoxMesh.new()
	strip.size = Vector3(Tuning.RUN_LANE_WIDTH * 0.85, 0.05, Tuning.CHASE_BLAST_HALF_M * 2.0)
	root.add_child(ArtKit.part(strip, _marker_mat))
	var ring := TorusMesh.new()
	ring.inner_radius = 1.0
	ring.outer_radius = 1.35
	root.add_child(ArtKit.part(ring, _marker_mat, Vector3(0.0, 0.15, 0.0)))
	return root


## The Echo model if it is on disk, else a low dark body with glowing eyes.
func _make_pursuer() -> Node3D:
	if ResourceLoader.exists(PURSUER_SCENE):
		return (load(PURSUER_SCENE) as PackedScene).instantiate()
	var root := Node3D.new()
	var skin := ArtKit.material(Color("1d1a26"), 0.6, 0.3, 0.0, 0.6)
	var glow := ArtKit.material(ECHO_GLOW, 0.4, 0.0, 2.5)
	var body := ArtKit.part(ArtKit.sphere(1.1, 1.6), skin, Vector3(0.0, 1.1, 0.0))
	body.scale.z = 1.3
	root.add_child(body)
	root.add_child(ArtKit.part(ArtKit.sphere(0.6, 1.0), skin, Vector3(0.0, 1.6, -1.3)))
	for side: float in [-1.0, 1.0]:
		root.add_child(ArtKit.part(ArtKit.sphere(0.14, 0.28, 10), glow, Vector3(side * 0.25, 1.75, -1.85)))
		for z: float in [-0.7, 0.7]:
			var leg := ArtKit.part(ArtKit.rounded_box(Vector3(0.25, 1.3, 0.25), 0.11), skin,
				Vector3(side * 1.15, 0.6, z))
			leg.rotation.z = side * 0.5
			root.add_child(leg)
	for i in 3:
		root.add_child(ArtKit.part(ArtKit.cone(0.22, 0.0, 0.9, 8), glow, Vector3(0.0, 2.1, -0.4 + i * 0.6)))
	return root
