class_name ChaseScenery
extends Node3D
## Everything the chase looks like (CB-004): add it to feed.world, give it the
## camera, and call follow() each frame with the drawn rover distance. It brings
## its own MarsEnvironment (dressed for dusk), the looping ChaseArena, the Run's
## distant ranges and motes, the ridge ahead and, on Ultra, a light drifting
## dust haze. The air is clear and the view long; BossLook ("dusk") sets the
## look for the graphics quality on top (see bosses/BossLook.gd).
##
##   var scenery := ChaseScenery.new()
##   feed.world.add_child(scenery)
##   scenery.setup(camera)
##   scenery.follow(distance)   # metres along the road, after placing the camera

const RIDGE_AHEAD_M := 130.0
## Dusk: a dim violet zenith over an ember horizon, low orange sun from ahead
## and to the right so shadows stretch across the track.
const ZENITH := Color("120c22")
const HORIZON := Color("b4573a")
const HAZE := Color("84524c")
const SUN := Color("ffab74")
const AMBIENT := Color("6c628c")
const SUN_ROTATION := Vector3(-8.0, 128.0, 0.0)
const FOG_DENSITY := 0.5            # clear air: the far ground still reads
const SATURATION := 0.88
const FOG_BEGIN_M := 70.0
const FOG_END_M := 460.0
const HORIZON_TINT := Color(0.5, 0.36, 0.42)   # multiplies the Run's daytime ranges
const PUFF := Color(0.7, 0.42, 0.36, 0.1)
const PUFFS := 28                   # Ultra only

var env: MarsEnvironment
var arena: ChaseArena
var ridge: ChaseRidge
var _camera: Camera3D
var _horizon: RunHorizon
var _haze: CPUParticles3D          # Ultra only
var look := BossLook.new()


func setup(camera: Camera3D) -> void:
	name = "ChaseScenery"
	_camera = camera
	env = MarsEnvironment.new()
	add_child(env)
	arena = ChaseArena.new()
	add_child(arena)
	var atmosphere := RunAtmosphere.new()
	atmosphere.ground_y = 0.0   # the arena floor (its camera rides higher than the Run's)
	add_child(atmosphere)
	atmosphere.setup(env, camera)
	# Connected after the rig and the atmosphere, so it has the last word.
	GameState.camera_tier_changed.connect(_dusk)
	_dusk(GameState.camera_tier)
	_horizon = RunHorizon.new()
	(_horizon.material_override as StandardMaterial3D).albedo_color = HORIZON_TINT
	add_child(_horizon)
	ridge = ChaseRidge.new()
	add_child(ridge)
	_haze = _make_haze()
	add_child(_haze)
	add_child(look)
	look.applied.connect(_on_look_applied)
	look.setup(env, camera, "dusk")
	follow(0.0)


func _on_look_applied(quality: int) -> void:
	_haze.visible = quality == GraphicsSettings.ULTRA
	_haze.emitting = _haze.visible


func _exit_tree() -> void:
	if GameState.camera_tier_changed.is_connected(_dusk):
		GameState.camera_tier_changed.disconnect(_dusk)


func follow(distance: float) -> void:
	arena.follow(distance)
	ridge.position = Vector3(0.0, 0.0, -(distance + RIDGE_AHEAD_M))
	_horizon.follow(_camera.position, 0.0)
	_haze.position = Vector3(0.0, 1.0, -(distance + 55.0))


func _dusk(_tier: int) -> void:
	var e := env.environment
	var lit := env.tier >= 2
	env.set_visibility(FOG_BEGIN_M, FOG_END_M)
	env.sun.rotation_degrees = SUN_ROTATION
	env.sun.light_color = SUN
	env.sun.light_energy = 1.35 if lit else 0.7
	e.ambient_light_color = AMBIENT
	e.ambient_light_energy = 0.8 if lit else 0.55
	e.fog_light_color = HAZE
	e.fog_density = FOG_DENSITY
	e.adjustment_saturation = SATURATION
	e.volumetric_fog_albedo = HAZE
	var sky := e.sky.sky_material
	if sky is ShaderMaterial:
		sky.set_shader_parameter("zenith", ZENITH)
		sky.set_shader_parameter("horizon", HORIZON)
		sky.set_shader_parameter("ground", HAZE)
		sky.set_shader_parameter("sun_color", SUN)
		sky.set_shader_parameter("sun_dir", Basis.from_euler(env.sun.rotation).z.normalized())
		# The streaks wrap with a visible seam straight down the road (-Z).
		sky.set_shader_parameter("dust_strength", 0.0)
		sky.set_shader_parameter("gradient_power", 6.0)
	elif sky is ProceduralSkyMaterial:   # Mk I
		var flat: ProceduralSkyMaterial = sky
		flat.sky_top_color = ZENITH
		flat.sky_horizon_color = HORIZON
		flat.ground_horizon_color = HAZE
		flat.ground_bottom_color = HAZE


## Big faint dust clouds drifting low across the track ahead.
func _make_haze() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "Haze"
	p.amount = PUFFS
	p.set_meta(GraphicsQuality.MANAGED, true)   # shown on Ultra only
	p.lifetime = 9.0
	p.preprocess = 9.0
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(30.0, 0.8, 45.0)
	p.direction = Vector3(1.0, 0.0, 0.2)
	p.spread = 15.0
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 2.0
	p.gravity = Vector3.ZERO
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.6
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.5, Color(1, 1, 1, 1))
	p.color_ramp = fade
	var quad := QuadMesh.new()
	quad.size = Vector2(9.0, 3.5)
	quad.material = RunAtmosphere.soft_material(PUFF)
	p.mesh = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p
