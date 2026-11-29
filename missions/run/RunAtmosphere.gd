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
## - Graphics quality (GraphicsSettings): fewer motes below High; the ground
##   shader's detail level (RunRoad.set_detail); on Ultra two more dust layers,
##   sheets of dust blown low across the ground and faint dust banks drifting in
##   the distance.

## Fog strength by tier: Mk I (flat rig) keeps a little more haze.
const FOG_DENSITY: Array[float] = [0.5, 0.4, 0.4, 0.4]
const VOLUMETRIC_SCALE := 0.08
const CONTRAST := 1.06
const SATURATION := 1.1
## Ultra: a softer, warmer grade under the wider bloom and haze.
const ULTRA_CONTRAST := 1.0
const ULTRA_SATURATION := 0.85
const ULTRA_BRIGHTNESS := 1.08
const HIGH_SATURATION := 0.95     # High: part of Ultra's softer grade
const HIGH_BRIGHTNESS := 1.04
const ULTRA_FOG_DENSITY := 0.45   # a little warmer haze than High, still a long view
const MOTE_COLOR := Color(1.0, 0.86, 0.72, 0.4)
const MOTES := 70
const MOTE_AHEAD_M := 14.0        # the motes' box is centred this far in front of the camera ...
const MOTE_DROP_M := 2.5          # ... and this far below it, so they drift over the ground
const WIND := Vector3(1.6, 0.05, 0.4)   # m/s, gentle cross-wind
## Ultra: dust blown low over the ground (gusts are stronger than the motes' drift).
const DRIFT_COLOR := Color(0.92, 0.7, 0.54, 0.11)
const DRIFTS := 34
const DRIFT_GUST := 3.2           # times WIND
const DRIFT_AHEAD_M := 13.0
const DRIFT_ABOVE_GROUND_M := 0.35
## Ultra: big faint dust banks out in the haze.
const VEIL_COLOR := Color(0.95, 0.74, 0.58, 0.045)
const VEILS := 10
const VEIL_AHEAD_M := 60.0
const VEIL_ABOVE_GROUND_M := 3.0

## 0 clear .. 1 inside a dust storm.
var storm := 0.0: set = _set_storm
## Height of flat ground for the Ultra layers (the chase arena: 0). NAN: the
## ground follows the Run camera, RUN_CAM_HEIGHT above the road it looks along.
var ground_y := NAN

static var _dot: GradientTexture2D

var _env: MarsEnvironment
var _camera: Camera3D
var _motes: CPUParticles3D
var _drift: CPUParticles3D   # Ultra only
var _veils: CPUParticles3D   # Ultra only


func setup(env: MarsEnvironment, camera: Camera3D) -> void:
	name = "Atmosphere"
	_env = env
	_camera = camera
	GameState.camera_tier_changed.connect(_apply)
	_motes = _make_motes()
	_motes.set_meta(GraphicsQuality.MANAGED, true)   # _apply_particles scales them
	add_child(_motes)
	_apply(GameState.camera_tier)


func _exit_tree() -> void:
	if GameState.camera_tier_changed.is_connected(_apply):
		GameState.camera_tier_changed.disconnect(_apply)


func _process(_delta: float) -> void:
	if _camera == null or _motes == null:
		return
	var ahead := -_camera.global_transform.basis.z
	ahead.y = 0.0
	ahead = ahead.normalized()
	_motes.global_position = _camera.global_position + ahead * MOTE_AHEAD_M \
		+ Vector3.DOWN * MOTE_DROP_M
	var floor_y := ground_y if not is_nan(ground_y) else _camera.global_position.y - Tuning.RUN_CAM_HEIGHT
	if _drift != null:
		_drift.global_position = _camera.global_position + ahead * DRIFT_AHEAD_M
		_drift.global_position.y = floor_y + DRIFT_ABOVE_GROUND_M
	if _veils != null:
		_veils.global_position = _camera.global_position + ahead * VEIL_AHEAD_M
		_veils.global_position.y = floor_y + VEIL_ABOVE_GROUND_M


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
	var q := GraphicsSettings.level()
	e.adjustment_brightness = 1.0
	if lit and q == GraphicsSettings.ULTRA:
		e.adjustment_contrast = ULTRA_CONTRAST
		e.adjustment_saturation = ULTRA_SATURATION
		e.adjustment_brightness = ULTRA_BRIGHTNESS
	elif lit and q == GraphicsSettings.HIGH:
		e.adjustment_saturation = HIGH_SATURATION
		e.adjustment_brightness = HIGH_BRIGHTNESS
	RunRoad.set_detail(GraphicsSettings.level())
	_apply_particles()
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
	if _env.tier >= 2 and GraphicsSettings.level() == GraphicsSettings.ULTRA:
		clear = ULTRA_FOG_DENSITY
	if GameState.has_arg("--xdens"):
		clear = float(GameState.arg_value("--xdens"))
	return lerpf(clear, 1.0, storm)


## Mote count and the Ultra layers for the graphics quality; safe to repeat.
func _apply_particles() -> void:
	if _motes == null:
		return
	_motes.amount = maxi(1, roundi(MOTES * GraphicsSettings.particle_share()))
	var ultra := GraphicsSettings.level() == GraphicsSettings.ULTRA
	if ultra and _drift == null:
		_drift = _make_drift()
		add_child(_drift)
		_veils = _make_veils()
		add_child(_veils)
		_process(0.0)
	elif not ultra and _drift != null:
		_drift.queue_free()
		_veils.queue_free()
		_drift = null
		_veils = null


## Ultra: long, low soft sheets of dust skimming the ground in the wind.
func _make_drift() -> CPUParticles3D:
	var p := _make_layer("GroundDrift", DRIFTS, 3.5, Vector3(16.0, 0.2, 14.0))
	var gust := Vector3(WIND.x, 0.0, WIND.z) * DRIFT_GUST
	p.direction = gust.normalized()
	p.spread = 12.0
	p.initial_velocity_min = gust.length() * 0.7
	p.initial_velocity_max = gust.length() * 1.3
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.6
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.6))
	grow.add_point(Vector2(1.0, 1.2))
	p.scale_amount_curve = grow
	p.color_ramp = _fade_in_out(0.25, 0.7)
	p.mesh = _layer_quad(Vector2(3.2, 0.7), DRIFT_COLOR, 0.5)   # a sheet, not a puff
	return p


## Ultra: a few big faint dust banks out in the haze, drifting slowly.
func _make_veils() -> CPUParticles3D:
	var p := _make_layer("DustVeils", VEILS, 14.0, Vector3(45.0, 1.5, 35.0))
	p.direction = WIND.normalized()
	p.spread = 20.0
	p.initial_velocity_min = WIND.length() * 0.8
	p.initial_velocity_max = WIND.length() * 1.6
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.5
	p.color_ramp = _fade_in_out(0.3, 0.7)
	var quad := _layer_quad(Vector2(22.0, 9.0), VEIL_COLOR, 4.0)
	var mat: StandardMaterial3D = quad.material
	mat.distance_fade_min_distance = 18.0   # only out in the distance
	mat.distance_fade_max_distance = 32.0
	p.mesh = quad
	return p


func _make_layer(layer_name: String, amount: int, life: float, box: Vector3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = layer_name
	p.set_meta(GraphicsQuality.MANAGED, true)
	p.amount = amount
	p.lifetime = life
	p.preprocess = life
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = box
	p.gravity = Vector3.ZERO
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


## A soft dot quad that fades out where it meets the ground (no hard seam).
static func _layer_quad(size: Vector2, color: Color, soft_m: float) -> QuadMesh:
	var quad := QuadMesh.new()
	quad.size = size
	var mat := soft_material(color, false)
	mat.proximity_fade_enabled = true
	mat.proximity_fade_distance = soft_m
	quad.material = mat
	return quad


## Transparent at both ends, opaque from `a` to `b` of the particle's life.
static func _fade_in_out(a: float, b: float) -> Gradient:
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(a, Color(1, 1, 1, 1))
	fade.add_point(b, Color(1, 1, 1, 1))
	return fade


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
	p.color_ramp = _fade_in_out(0.2, 0.8)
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
