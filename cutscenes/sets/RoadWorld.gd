extends Node3D
## The root of a road set: the surface run's air. MarsEnvironment at its best
## tier whatever the camera has earned (these are the story's pictures), the
## run's motes and fog grade once there is a camera, and on the ridge the low
## sun moved behind it, so whoever stands up there is a silhouette.

## Towards -X and a little up the road: behind the ridge as the cameras see it.
const RIDGE_SUN := Vector3(-7.0, -118.0, 0.0)
## Backlit: more fill, so the face and the road keep their dusty colour.
const RIDGE_FILL := 1.35

var env := MarsEnvironment.new()
var _ridge := false
var _air: RunAtmosphere


func _init(ridge := false) -> void:
	_ridge = ridge
	add_child(env)
	# Connected after the environment's own, so this runs second.
	GameState.camera_tier_changed.connect(_look)
	_look(0)


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if _air == null and camera != null:
		_air = RunAtmosphere.new()
		_air.ground_y = 0.0   # flat road, not the run's chase camera height
		add_child(_air)
		_air.setup(env, camera)


func _look(_tier: int) -> void:
	env.apply_tier(Tuning.CAMERA_TIERS.size())
	if not _ridge:
		return
	env.sun.rotation_degrees = RIDGE_SUN
	env.environment.ambient_light_energy = MarsEnvironment.RIG_AMBIENT_ENERGY * RIDGE_FILL
	env.environment.ambient_light_color = MarsEnvironment.SUN
	var sky := env.environment.sky.sky_material as ShaderMaterial
	if sky != null:
		sky.set_shader_parameter("sun_dir", Basis.from_euler(env.sun.rotation).z.normalized())
