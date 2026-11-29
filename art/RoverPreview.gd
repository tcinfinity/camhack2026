class_name RoverPreview
extends SubViewportContainer
## The rover of the surface run turning slowly on Mars ground, wearing a loadout
## (RoverDressing): the loadout screen's preview. The scenery is the run's own
## (road and terrain, dressing, distant ranges, volcano) under MarsEnvironment,
## always at the top camera tier: this is a garage view, not the rover's feed.
## `subject_at` places the rover in the picture, clear of whatever is over it.

const TURN_RAD_S := TAU / 18.0
const START_YAW := 2.4               # front quarter towards the camera
const CAMERA_FOV := 50.0              # vertical
const CAMERA_NEAR := 0.1
const CAMERA_FROM := Vector3(3.9, 2.2, 6.4)
const CAMERA_TARGET := Vector3(0.0, 1.3, 0.0)
## A higher sun from beside the camera than the run's, so the near side is lit.
const SUN_ROTATION := Vector3(-24.0, -25.0, 0.0)
const ROAD_FROM := -40.0             # metres behind the rover to ahead of it
const ROAD_TO := 170.0
const VOLCANO := preload("res://art/volcano.tscn")
const ROVER := preload("res://art/rover.tscn")

var rover: Node3D
var turntable: Node3D
var dressing: RoverDressing
## Where the rover sits, as a share of the picture from its top left.
var subject_at := Vector2(0.5, 0.5): set = _set_subject_at
var _camera: Camera3D
var _env: MarsEnvironment
var _dressed := false


func _init() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var view := SubViewport.new()
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(view)
	_env = MarsEnvironment.new()
	view.add_child(_env)
	var ground := _build_scenery(view)
	turntable = Node3D.new()
	turntable.position.y = ground
	turntable.rotation.y = START_YAW
	view.add_child(turntable)
	rover = ROVER.instantiate()
	turntable.add_child(rover)
	dressing = RoverDressing.new()
	rover.add_child(dressing)
	_camera = Camera3D.new()
	# a shifted lens, so the rover can sit off centre without turning the view
	_camera.projection = Camera3D.PROJECTION_FRUSTUM
	_camera.near = CAMERA_NEAR
	_camera.size = 2.0 * CAMERA_NEAR * tan(deg_to_rad(CAMERA_FOV) * 0.5)
	_camera.far = 900.0
	_camera.position = CAMERA_FROM + Vector3(0, ground, 0)
	_camera.basis = Basis.looking_at(CAMERA_TARGET - CAMERA_FROM)
	_camera.current = true
	view.add_child(_camera)
	resized.connect(_shift_lens)


func _ready() -> void:
	_light()
	GameState.camera_tier_changed.connect(_on_tier_changed)  # after MarsEnvironment's own


func _process(delta: float) -> void:
	advance(delta)


## Turns the rover by `delta` seconds' worth.
func advance(delta: float) -> void:
	turntable.rotation.y = wrapf(turntable.rotation.y + TURN_RAD_S * delta, -PI, PI)


## Wears this loadout; after the first call, what is new fades in.
func show_loadout(chassis: String, modules: Array, consumables: Dictionary) -> void:
	dressing.dress(chassis, modules, consumables, _dressed)
	_dressed = true


func _set_subject_at(at: Vector2) -> void:
	subject_at = at
	_shift_lens()


func _shift_lens() -> void:
	var aspect := size.x / size.y if size.y > 0.0 else 16.0 / 9.0
	_camera.frustum_offset = Vector2((0.5 - subject_at.x) * aspect, subject_at.y - 0.5) * _camera.size


func _on_tier_changed(_tier: int) -> void:
	_light()


## The top tier's rig, framed for a close look: clear air, sky in the paintwork.
func _light() -> void:
	_env.apply_tier(Tuning.CAMERA_TIERS.size())
	_env.sun.rotation_degrees = SUN_ROTATION
	_env.sun.directional_shadow_max_distance = 40.0
	var e := _env.environment
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.volumetric_fog_enabled = false
	e.fog_density = 0.75
	e.fog_depth_begin = 10.0
	e.fog_depth_end = 170.0
	e.tonemap_exposure = 0.78
	e.adjustment_enabled = true
	e.adjustment_contrast = 1.06
	e.adjustment_saturation = 0.92


## The run's ground around d = 0; returns its height under the rover.
func _build_scenery(view: Node) -> float:
	var level := RunLevel.endless("loadout_preview")
	level.append_chunk({"slope": 0.0, "length": ROAD_TO})
	view.add_child(RunRoad.build(ROAD_FROM, ROAD_TO, level))
	var dressing_field := RunDressing.new()
	view.add_child(dressing_field)
	dressing_field.build(level, 8.0, ROAD_TO)
	var horizon := RunHorizon.new()
	view.add_child(horizon)
	var volcano: Node3D = VOLCANO.instantiate()
	volcano.position = Tuning.RUN_VOLCANO_OFFSET
	volcano.scale = Tuning.RUN_VOLCANO_SCALE
	view.add_child(volcano)
	return RunTerrain.height(level, 0.0, 0.0)
