class_name MarsEnvironment
extends Node3D
## Mars sky gradient, dusty depth fog and a warm sun. Instance one inside
## `feed.world` (res://fx/MarsEnvironment.tscn or MarsEnvironment.new()). Owner: A.
##
## Dust storm: tween `fog_begin` / `fog_end` down (or call set_visibility).

const SKY_TOP := Color("4e3040")
const SKY_HORIZON := Color("e2a684")
const FOG := Color("d89a7c")
const SUN := Color("ffe2c4")
const AMBIENT := Color("e6c4b4")

## Distance in metres where the fog starts.
@export var fog_begin := Tuning.MARS_FOG_BEGIN: set = _set_fog_begin
## Distance in metres where the fog is fully opaque.
@export var fog_end := Tuning.MARS_FOG_END: set = _set_fog_end

var environment: Environment
var sun: DirectionalLight3D


func _init() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = SKY_TOP
	sky_mat.sky_horizon_color = SKY_HORIZON
	sky_mat.sky_curve = 0.12
	sky_mat.ground_horizon_color = FOG
	sky_mat.ground_bottom_color = FOG
	sky_mat.sun_angle_max = 0.0
	sky_mat.use_debanding = false
	var sky := Sky.new()
	sky.sky_material = sky_mat

	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = AMBIENT
	environment.ambient_light_energy = 0.42
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_light_color = FOG
	environment.fog_light_energy = 1.0
	environment.fog_sun_scatter = 0.0
	environment.fog_density = 1.0
	environment.fog_depth_curve = 1.0
	environment.fog_depth_begin = fog_begin
	environment.fog_depth_end = fog_end
	environment.fog_sky_affect = 0.0
	environment.fog_aerial_perspective = 0.0

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = environment
	add_child(world_env)

	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_color = SUN
	sun.light_energy = 0.62
	sun.shadow_enabled = false
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	sun.rotation_degrees = Vector3(-42.0, -35.0, 0.0)
	add_child(sun)


## Sets both fog distances at once (dust storm: e.g. 4 and 30).
func set_visibility(begin: float, end: float) -> void:
	fog_begin = begin
	fog_end = end


func _set_fog_begin(v: float) -> void:
	fog_begin = v
	if environment != null:
		environment.fog_depth_begin = v


func _set_fog_end(v: float) -> void:
	fog_end = v
	if environment != null:
		environment.fog_depth_end = v
