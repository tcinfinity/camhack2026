class_name RunAtmosphere
extends Node3D
## The Run's air: a few look tweaks on top of MarsEnvironment for this mission,
## and dust motes drifting past the camera.
##
## MarsEnvironment owns the rig and re-applies it on every camera tier change;
## this node re-applies its tweaks right after (it connects to the same signal
## later, so it runs second). It never touches the fog distances, which belong
## to the dust storm (Run._update_storm).
##
## - Depth fog strength: the haze tops out at FOG_DENSITY instead of fully
##   opaque, so the craters, dressing and terraced canyon walls read through it
##   while the distance still dissolves. A dust storm (storm = 1) brings the
##   fog back to full strength.
## - Lit tiers: thinner volumetric fog (the sun still scatters into it) and a
##   slight contrast and saturation lift.

## Fog strength by tier: Mk I (flat rig) keeps a little more haze.
const FOG_DENSITY: Array[float] = [0.66, 0.6, 0.6, 0.6]
const VOLUMETRIC_SCALE := 0.14
const CONTRAST := 1.06
const SATURATION := 1.1
const MOTE_COLOR := Color(1.0, 0.86, 0.72, 0.4)
const MOTES := 70
const MOTE_AHEAD_M := 14.0        # the motes' box is centred this far in front of the camera ...
const MOTE_DROP_M := 2.5          # ... and this far below it, so they drift over the ground
const WIND := Vector3(1.6, 0.05, 0.4)   # m/s, gentle cross-wind

## 0 clear .. 1 inside a dust storm.
var storm := 0.0: set = _set_storm

static var _dot: GradientTexture2D

var _env: MarsEnvironment
var _camera: Camera3D
var _motes: CPUParticles3D


func setup(env: MarsEnvironment, camera: Camera3D) -> void:
	name = "Atmosphere"
	_env = env
	_camera = camera
	GameState.camera_tier_changed.connect(_apply)
	_apply(GameState.camera_tier)
	_motes = _make_motes()
	add_child(_motes)


func _exit_tree() -> void:
	if GameState.camera_tier_changed.is_connected(_apply):
		GameState.camera_tier_changed.disconnect(_apply)


func _process(_delta: float) -> void:
	if _camera == null or _motes == null:
		return
	var ahead := -_camera.global_transform.basis.z
	ahead.y = 0.0
	_motes.global_position = _camera.global_position + ahead.normalized() * MOTE_AHEAD_M \
		+ Vector3.DOWN * MOTE_DROP_M


func _apply(_tier: int) -> void:
	if _env == null or _env.environment == null:
		return
	var e := _env.environment
	e.fog_density = _density()
	if GameState.has_arg("--xcurve"):
		e.fog_depth_curve = float(GameState.arg_value("--xcurve"))
	var lit := _env.tier >= 2
	if lit:
		e.volumetric_fog_density *= VOLUMETRIC_SCALE
	e.adjustment_enabled = true
	e.adjustment_contrast = CONTRAST if lit else 1.03
	e.adjustment_saturation = SATURATION if lit else 1.05
	if GameState.has_arg("--xvol0"):
		e.volumetric_fog_enabled = false
	if GameState.has_arg("--xprint"):
		print("VOL ", e.volumetric_fog_enabled, " ", e.volumetric_fog_density, " dens ", e.fog_density, " tier ", _env.tier)


func _set_storm(v: float) -> void:
	v = clampf(v, 0.0, 1.0)
	if is_equal_approx(v, storm):
		return
	storm = v
	if _env != null and _env.environment != null:
		_env.environment.fog_density = _density()
		if GameState.has_arg("--xcurve"):
			_env.environment.fog_depth_curve = float(GameState.arg_value("--xcurve"))


func _density() -> float:
	var clear: float = FOG_DENSITY[clampi(_env.tier, 1, FOG_DENSITY.size()) - 1]
	if GameState.has_arg("--xdens"):
		clear = float(GameState.arg_value("--xdens"))
	return lerpf(clear, 1.0, storm)


## Fine dust in the air: small soft specks around the camera, drifting with the
## wind and left behind as the rover drives on.
func _make_motes() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "Motes"
	p.amount = MOTES
	p.lifetime = 5.0
	p.preprocess = 5.0
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(14.0, 2.0, 16.0)
	p.direction = WIND.normalized()
	p.spread = 25.0
	p.initial_velocity_min = WIND.length() * 0.6
	p.initial_velocity_max = WIND.length() * 1.4
	p.gravity = Vector3(0.0, -0.05, 0.0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.2, Color(1, 1, 1, 1))
	fade.add_point(0.8, Color(1, 1, 1, 1))
	p.color_ramp = fade
	var quad := QuadMesh.new()
	quad.size = Vector2(0.09, 0.09)
	quad.material = soft_material(MOTE_COLOR, false)
	p.mesh = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


## A billboarded, unshaded soft round dot in `color` (alpha blended), coloured
## per particle by the particle colour (fades).
static func soft_material(color: Color, lit := false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL if lit \
		else BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = color
	mat.albedo_texture = soft_dot()
	mat.roughness = 1.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	# fade out right in front of the lens instead of filling the picture
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mat.distance_fade_min_distance = 1.5
	mat.distance_fade_max_distance = 5.0
	return mat



## A round dot with a soft edge (white, alpha falling off to the rim).
static func soft_dot() -> GradientTexture2D:
	if _dot == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		_dot = GradientTexture2D.new()
		_dot.gradient = g
		_dot.fill = GradientTexture2D.FILL_RADIAL
		_dot.fill_from = Vector2(0.5, 0.5)
		_dot.fill_to = Vector2(1.0, 0.5)
		_dot.width = 32
		_dot.height = 32
	return _dot
