class_name MarsEnvironment
extends Node3D
## The Mars lighting rig: sky, sun, ambient, fog and post, for every camera
## tier. Instance one inside `feed.world` (res://fx/MarsEnvironment.tscn or
## MarsEnvironment.new()); missions add no lights or WorldEnvironment of their
## own (CONTRACTS §9). Owner: A.
##
## Built for Mk IV (CB-001 §2): one low DirectionalLight3D sun in front of the
## camera with shadows, ACES tonemap, glow, SSAO, volumetric fog with the sun
## scattering into it (light shafts), plus depth fog. Lower tiers switch
## features off (Tuning.CAMERA_TIERS). Mk I keeps the original flat PS1 rig.
## The tier is applied on creation and on GameState.camera_tier_changed, so a
## mission may tweak `sun` / `environment` after new() and before F8.
##
## Dust storm: tween `fog_begin` / `fog_end` down (or call set_visibility).
##
## Framing: `preset = "top_down"` for a high map camera (Mining): a higher,
## softer sun with more fill and no light shafts, so a board stays readable.
## The default "chase" is the low sun ahead for a camera behind the craft.

const SKY_TOP := Color("4e3040")
const SKY_HORIZON := Color("e2a684")
const FOG := Color("d89a7c")
const SUN := Color("ffe2c4")
const AMBIENT := Color("e6c4b4")

## Mk II-IV: the CB-001 rig. The road runs along -Z, so the sun sits low over
## the -Z horizon, a little to the right, shining back towards the camera.
const RIG_SUN_ROTATION := Vector3(-5.5, 166.0, 0.0)
const RIG_SUN_COLOR := Color("ffd9b0")
const RIG_SUN_ENERGY := 1.7
const RIG_AMBIENT := Color("d6a080")
const RIG_AMBIENT_ENERGY := 0.8
const RIG_EXPOSURE := 0.85
const RIG_VOLUMETRIC_DENSITY := 0.004
const RIG_VOLUMETRIC_ALBEDO := Color("e8b89a")
const RIG_SHADOW_DISTANCE := 140.0
const SKY_SHADER := preload("res://fx/mars_sky.gdshader")
## "top_down": a high sun from behind the camera's left, soft short shadows.
const TOP_DOWN_SUN_ROTATION := Vector3(-58.0, -30.0, 0.0)
const TOP_DOWN_SUN_ENERGY := 1.3
const TOP_DOWN_AMBIENT_ENERGY := 1.15
const TOP_DOWN_SHADOW_DISTANCE := 60.0

## Lighting framing on the lit tiers: "chase" (default) or "top_down".
@export var preset := "chase": set = _set_preset
## Distance in metres where the depth fog starts.
@export var fog_begin := Tuning.MARS_FOG_BEGIN: set = _set_fog_begin
## Distance in metres where the depth fog is fully opaque.
@export var fog_end := Tuning.MARS_FOG_END: set = _set_fog_end

var environment: Environment
var sun: DirectionalLight3D
var _procedural_sky: Sky   # Mk I
var _shader_sky: Sky       # Mk II-IV: fx/mars_sky.gdshader
var _sky_mat: ShaderMaterial
## The camera tier currently applied (1-4).
var tier := 0


func _init() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = SKY_TOP
	sky_mat.sky_horizon_color = SKY_HORIZON
	sky_mat.sky_curve = 0.12
	sky_mat.ground_horizon_color = FOG
	sky_mat.ground_bottom_color = FOG
	sky_mat.sun_angle_max = 0.0
	sky_mat.use_debanding = false
	_procedural_sky = Sky.new()
	_procedural_sky.sky_material = sky_mat
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = SKY_SHADER
	_sky_mat.set_shader_parameter("ground", FOG)
	_shader_sky = Sky.new()
	_shader_sky.sky_material = _sky_mat

	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = _procedural_sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_light_color = FOG
	environment.fog_light_energy = 1.0
	environment.fog_density = 1.0
	environment.fog_depth_curve = 1.0
	environment.fog_depth_begin = fog_begin
	environment.fog_depth_end = fog_end
	environment.fog_sky_affect = 0.0
	environment.fog_aerial_perspective = 0.0
	environment.glow_enabled = true
	environment.glow_hdr_threshold = 1.0
	environment.glow_bloom = 0.0
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	environment.volumetric_fog_albedo = RIG_VOLUMETRIC_ALBEDO
	environment.volumetric_fog_emission = Color.BLACK
	environment.volumetric_fog_anisotropy = 0.6  # forward scattering: shafts towards the sun
	environment.volumetric_fog_length = 120.0
	environment.volumetric_fog_detail_spread = 2.0
	environment.volumetric_fog_sky_affect = 0.0
	environment.ssao_radius = 1.6
	environment.ssao_intensity = 1.6

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = environment
	add_child(world_env)

	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	sun.directional_shadow_max_distance = RIG_SHADOW_DISTANCE
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.shadow_blur = 1.5
	add_child(sun)

	apply_tier(GameState.camera_tier)
	GameState.camera_tier_changed.connect(apply_tier)  # dropped automatically when freed


## Switches the rig to Tuning.CAMERA_TIERS[new_tier - 1]; works at runtime.
## Fog distances (set_visibility, the dust storm) are kept.
func apply_tier(new_tier: int) -> void:
	tier = clampi(new_tier, 1, Tuning.CAMERA_TIERS.size())
	var t: Dictionary = Tuning.CAMERA_TIERS[tier - 1]
	var lit: bool = t.get("lighting", "flat") == "sun"
	if lit:
		sun.light_color = RIG_SUN_COLOR
		sun.light_energy = RIG_SUN_ENERGY
		sun.rotation_degrees = RIG_SUN_ROTATION
		environment.ambient_light_color = RIG_AMBIENT
		environment.ambient_light_energy = RIG_AMBIENT_ENERGY
		environment.tonemap_mode = Environment.TONE_MAPPER_ACES
		environment.tonemap_exposure = RIG_EXPOSURE
		environment.tonemap_white = 6.0
	else:
		# The original Mk I rig, value for value (docs/design/01 and 04).
		sun.light_color = SUN
		sun.light_energy = 0.62
		sun.rotation_degrees = Vector3(-42.0, -35.0, 0.0)
		environment.ambient_light_color = AMBIENT
		environment.ambient_light_energy = 0.42
		environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		environment.tonemap_exposure = 1.0
		environment.tonemap_white = 1.0
	sun.shadow_enabled = bool(t.get("shadows", false))
	var scatter := float(t.get("sun_scatter", 0.0))
	var top := lit and preset == "top_down"
	if top:
		sun.rotation_degrees = TOP_DOWN_SUN_ROTATION
		sun.light_energy = TOP_DOWN_SUN_ENERGY
		environment.ambient_light_energy = TOP_DOWN_AMBIENT_ENERGY
		scatter = 0.0  # no shafts or sun haze over a map
	sun.directional_shadow_max_distance = TOP_DOWN_SHADOW_DISTANCE if top else RIG_SHADOW_DISTANCE
	sun.shadow_blur = 3.0 if top else 1.5
	environment.sky = _shader_sky if lit else _procedural_sky
	# The sky draws the sun where the light comes from (towards the sun = +Z basis).
	_sky_mat.set_shader_parameter("sun_dir", Basis.from_euler(sun.rotation).z.normalized())
	environment.fog_sun_scatter = 0.08 * scatter
	environment.glow_intensity = float(t.get("glow", 0.6))
	environment.glow_bloom = 0.02 if lit else 0.0
	environment.glow_hdr_threshold = 1.1 if lit else 1.0
	environment.ssao_enabled = bool(t.get("ssao", false))
	environment.volumetric_fog_enabled = bool(t.get("volumetric", false)) and not top
	environment.volumetric_fog_density = RIG_VOLUMETRIC_DENSITY * (0.6 + 0.4 * scatter)
	sun.light_volumetric_fog_energy = 0.6 + 0.8 * scatter


## Sets both depth-fog distances at once (dust storm: e.g. 4 and 30).
func set_visibility(begin: float, end: float) -> void:
	fog_begin = begin
	fog_end = end


func _set_preset(v: String) -> void:
	preset = v
	if environment != null and tier > 0:
		apply_tier(tier)


func _set_fog_begin(v: float) -> void:
	fog_begin = v
	if environment != null:
		environment.fog_depth_begin = v


func _set_fog_end(v: float) -> void:
	fog_end = v
	if environment != null:
		environment.fog_depth_end = v
