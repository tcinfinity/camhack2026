class_name BossLook
extends Node3D
## The graphics-quality look of a boss fight (the Mirror, the Silence, the Echo
## chase), on top of MarsEnvironment and the scene's own dressing. Visual only.
##
##   var look := BossLook.new()
##   feed.world.add_child(look)
##   look.setup(env, camera, "canyon")     # after the scene's other look code
##
## It connects to GameState.camera_tier_changed after the rig and the scene's
## own dressing, so it has the last word, and re-applies on every tier or
## quality change (a quality change re-sends the signal). Values the rig resets
## on each apply are scaled; the rest are written from the scene's own value
## (remembered), so applying twice never stacks.
##
## The air is clear and the view long (the owner's call): the depth fog starts
## far out and never fully closes (`fog`, `fog_density`), the volumetric fog is
## thin, and only Ultra adds a light warm haze, never a wall.
##
## Per quality (the four must look clearly apart):
## - Low: a clean, crisp grade (a little more contrast and colour), no bloom
##   spill, no sky reflections, a thin scatter round the sun. Cheap.
## - Medium: Low plus a soft bloom and the style's dust motes at 70 %.
## - High: polished: the sky reflects in glass and metal, a fuller bloom, every
##   mote, a sun glare that reaches further.
## - Ultra (the showpiece, see `ultra graphics setting.png`): a softer, warmer
##   grade, a light warm aerial haze in the distance, a big sun bloom, light
##   shafts and sparkling dust catching the sun.
## `applied` fires after each apply, so a fight's own parts (lights on the
## boss, emitters) can follow the same quality.

signal applied(quality: int)

## Per style: the depth fog [begin, end] in metres (empty: the scene's own)
## and its strength, the volumetric fog's share of the rig's, the Ultra haze
## colour and share, the shafts' strength on Ultra, the grade by quality
## ([contrast, times the scene's saturation] for Low .. Ultra), the sky glare
## by quality, and the dust layers.
const STYLES := {
	"canyon": {
		"fog": [140.0, 900.0], "fog_density": 0.42, "volumetric": 0.7,
		"haze": Color("f2d2b0"), "haze_mix": 0.35, "aerial": 0.3,
		"shafts": 1.2, "bloom": 0.12, "threshold": 0.78,
		"grade": [[1.09, 1.02], [1.07, 1.0], [1.06, 1.0], [1.0, 1.0]],
		"glare": [[0.18, 0.45], [0.18, 0.45], [0.24, 0.5], [0.42, 0.62]],
		"halo": [1.4, 1.4, 1.2, 0.75],
		"motes": 0, "mote_color": Color(1.0, 0.88, 0.74, 0.4),
		"glints": 46, "glint_color": Color(2.4, 2.0, 1.6, 0.9),
		"veils": 0, "veil_color": Color(0.96, 0.8, 0.64, 0.06),
	},
	"dusk": {
		"fog": [], "fog_density": 0.5, "volumetric": 0.6,
		"haze": Color("d89a86"), "haze_mix": 0.3, "aerial": 0.3,
		"shafts": 1.2, "bloom": 0.12, "threshold": 0.8,
		"grade": [[1.08, 1.04], [1.06, 1.02], [1.04, 1.0], [1.0, 0.98]],
		"glare": [[0.18, 0.45], [0.18, 0.45], [0.26, 0.5], [0.45, 0.65]],
		"halo": [1.4, 1.4, 1.2, 0.8],
		"motes": 0, "mote_color": Color(1.0, 0.8, 0.66, 0.4),
		"glints": 40, "glint_color": Color(2.6, 1.6, 1.0, 0.9),
		"veils": 0, "veil_color": Color(0.85, 0.55, 0.5, 0.06),
	},
	"hell": {
		"fog": [80.0, 620.0], "fog_density": 0.55, "volumetric": 0.6,
		"haze": Color("c8583a"), "haze_mix": 0.2, "aerial": 0.25,
		"shafts": 1.15, "bloom": 0.03, "threshold": 1.25,   # the lava must not burn out white
		"grade": [[1.1, 1.08], [1.08, 1.06], [1.05, 1.04], [1.0, 1.0]],
		"glare": [], "halo": [],
		# VolcanicScenery already brings the embers, sparks, ash and heat haze.
		"motes": 0, "mote_color": Color(0.22, 0.19, 0.19, 0.55),
		"glints": 0, "glint_color": Color(1.7, 0.6, 0.18, 1.0),
		"veils": 0, "veil_color": Color(0.5, 0.18, 0.12, 0.07),
	},
}
## Medium and up: bloom (High's is the rig's own).
const MEDIUM_BLOOM := 0.03
## Low: a thinner scatter round the sun (no light shafts there anyway).
const LOW_SCATTER := 0.6
const HIGH_SCATTER := 1.15
const MOTES_AHEAD_M := 12.0
const GLINTS_AHEAD_M := 16.0
const VEILS_AHEAD_M := 70.0
const WIND := Vector3(1.6, 0.05, 0.4)

var env: MarsEnvironment
var camera: Camera3D
var style_name := "canyon"
var style: Dictionary
## The quality last applied (-1 before the first).
var quality := -1
## Flat ground height for the low layers.
var ground_y := 0.0

var _base := {}     # property -> the scene's own value
var _wrote := {}    # property -> what we last wrote
var _motes: CPUParticles3D
var _glints: CPUParticles3D   # Ultra only
var _veils: CPUParticles3D    # Ultra only


func setup(the_env: MarsEnvironment, the_camera: Camera3D, the_style := "canyon") -> void:
	name = "BossLook"
	env = the_env
	camera = the_camera
	style_name = the_style
	style = STYLES.get(the_style, STYLES["canyon"])
	if int(style["motes"]) > 0:
		_motes = _layer("Motes", int(style["motes"]), 5.0, Vector3(14.0, 3.0, 16.0))
		_motes.direction = WIND.normalized()
		_motes.spread = 30.0
		_motes.initial_velocity_min = WIND.length() * 0.5
		_motes.initial_velocity_max = WIND.length() * 1.3
		_motes.gravity = Vector3(0.0, -0.12, 0.0)
		_motes.mesh = _quad(Vector2(0.11, 0.11), style["mote_color"], false)
		add_child(_motes)
	GameState.camera_tier_changed.connect(apply)
	apply(GameState.camera_tier)


func _exit_tree() -> void:
	if GameState.camera_tier_changed.is_connected(apply):
		GameState.camera_tier_changed.disconnect(apply)


func _process(_delta: float) -> void:
	if camera == null or not camera.is_inside_tree():
		return
	var ahead := -camera.global_transform.basis.z
	ahead.y = 0.0
	ahead = ahead.normalized()
	var eye := camera.global_position
	if _motes != null:
		_motes.global_position = Vector3(eye.x, ground_y + 2.5, eye.z) + ahead * MOTES_AHEAD_M
	if _glints != null:
		_glints.global_position = Vector3(eye.x, ground_y + 2.0, eye.z) + ahead * GLINTS_AHEAD_M
	if _veils != null:
		_veils.global_position = Vector3(eye.x, ground_y + 3.5, eye.z) + ahead * VEILS_AHEAD_M


## Applies the look for the current quality; safe to repeat.
func apply(_tier := 0) -> void:
	if env == null or env.environment == null:
		return
	quality = GraphicsSettings.level()
	var lit := env.tier >= 2
	if lit:
		_grade(env.environment, quality)
		_sky(env.environment, quality)
	_apply_layers(quality)
	applied.emit(quality)


func _grade(e: Environment, q: int) -> void:
	var ultra := q == GraphicsSettings.ULTRA
	var grade: Array = style["grade"][q]
	# Clear air: the fog far out and never a wall, thin volumetric fog.
	var fog: Array = style["fog"]
	if not fog.is_empty():
		env.set_visibility(fog[0], fog[1])
	e.fog_density = float(style["fog_density"])
	e.volumetric_fog_density *= float(style["volumetric"])
	e.adjustment_enabled = true
	e.adjustment_contrast = grade[0]
	_write(e, "adjustment_saturation", float(_base_of(e, "adjustment_saturation")) * float(grade[1]))
	match q:
		GraphicsSettings.LOW:
			e.glow_bloom = 0.0
			e.fog_sun_scatter *= LOW_SCATTER
		GraphicsSettings.MEDIUM:
			e.glow_bloom = MEDIUM_BLOOM
		GraphicsSettings.HIGH:
			e.fog_sun_scatter *= HIGH_SCATTER
	# Glass, metal and the boss's shards mirror the sky from High up.
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY \
			if q >= GraphicsSettings.HIGH else Environment.REFLECTION_SOURCE_DISABLED
	var haze: Color = _base_of(e, "fog_light_color")
	_write(e, "fog_light_color", haze.lerp(style["haze"], float(style["haze_mix"])) if ultra else haze)
	if ultra:
		e.fog_aerial_perspective = maxf(e.fog_aerial_perspective, float(style["aerial"]))
		e.glow_bloom = float(style["bloom"])
		e.glow_hdr_threshold = float(style["threshold"])
		e.volumetric_fog_density *= float(style["shafts"])
		env.sun.light_volumetric_fog_energy *= 1.25


## The sun glare and halo in the Mars sky (the volcanic sky has none).
func _sky(e: Environment, q: int) -> void:
	if e.sky == null or not e.sky.sky_material is ShaderMaterial or (style["glare"] as Array).is_empty():
		return
	var sky: ShaderMaterial = e.sky.sky_material
	if sky.shader != MarsEnvironment.SKY_SHADER:
		return
	var glare: Array = style["glare"][q]
	sky.set_shader_parameter("glare_strength", glare[0])
	sky.set_shader_parameter("glare_size", glare[1])
	sky.set_shader_parameter("halo_strength", style["halo"][q])
	sky.set_shader_parameter("sun_size", 0.018 if q == GraphicsSettings.ULTRA else 0.012)


## Dust motes at the quality's share; Ultra adds glints and far haze banks.
func _apply_layers(q: int) -> void:
	if _motes != null:
		_motes.amount = maxi(1, roundi(int(style["motes"]) * GraphicsSettings.particle_share()))
		_motes.visible = q >= GraphicsSettings.MEDIUM
	var ultra := q == GraphicsSettings.ULTRA
	if ultra and _glints == null:
		if int(style["glints"]) > 0:
			_glints = _make_glints()
			add_child(_glints)
		if int(style["veils"]) > 0:
			_veils = _make_veils()
			add_child(_veils)
		_process(0.0)
	elif not ultra and (_glints != null or _veils != null):
		for p: CPUParticles3D in [_glints, _veils]:
			if p != null:
				p.queue_free()
		_glints = null
		_veils = null


## Ultra: specks of dust catching the sun, bright enough to bloom.
func _make_glints() -> CPUParticles3D:
	var p := _layer("Glints", int(style["glints"]), 4.0, Vector3(16.0, 3.5, 14.0))
	p.direction = (WIND + Vector3.UP * 0.6).normalized()
	p.spread = 40.0
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 2.2
	p.gravity = Vector3(0.0, 0.05 if style_name == "hell" else -0.05, 0.0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.3
	var twinkle := Gradient.new()
	twinkle.set_color(0, Color(1, 1, 1, 0))
	twinkle.set_color(1, Color(1, 1, 1, 0))
	twinkle.add_point(0.15, Color(1, 1, 1, 1))
	twinkle.add_point(0.5, Color(1, 1, 1, 0.35))
	twinkle.add_point(0.8, Color(1, 1, 1, 0.9))
	p.color_ramp = twinkle
	p.mesh = _quad(Vector2(0.07, 0.07), style["glint_color"], true)
	return p


## Ultra: a few big faint banks of haze or smoke out in the distance.
func _make_veils() -> CPUParticles3D:
	var p := _layer("Veils", int(style["veils"]), 14.0, Vector3(50.0, 2.0, 30.0))
	p.direction = WIND.normalized()
	p.spread = 20.0
	p.initial_velocity_min = WIND.length() * 0.8
	p.initial_velocity_max = WIND.length() * 1.6
	p.gravity = Vector3.ZERO
	p.scale_amount_min = 0.8
	p.scale_amount_max = 1.6
	var quad := _quad(Vector2(24.0, 10.0), style["veil_color"], false)
	var mat: StandardMaterial3D = quad.material
	mat.distance_fade_min_distance = 20.0
	mat.distance_fade_max_distance = 36.0
	mat.proximity_fade_enabled = true
	mat.proximity_fade_distance = 4.0
	p.mesh = quad
	return p


func _layer(layer_name: String, amount: int, life: float, box: Vector3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = layer_name
	p.set_meta(GraphicsQuality.MANAGED, true)   # this node sets the amount
	p.amount = amount
	p.lifetime = life
	p.preprocess = life
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = box
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.25, Color(1, 1, 1, 1))
	fade.add_point(0.75, Color(1, 1, 1, 1))
	p.color_ramp = fade
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


## A soft round billboard; `additive` for light (glints), else alpha (dust).
static func _quad(size: Vector2, color: Color, additive: bool) -> QuadMesh:
	var quad := QuadMesh.new()
	quad.size = size
	var mat := RunAtmosphere.soft_material(color, false)
	if additive:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.disable_fog = true
	quad.material = mat
	return quad


## The scene's own value of `prop` on `obj`: what it was when first seen, or
## what the scene has written since our last write.
func _base_of(obj: Object, prop: String) -> Variant:
	var now: Variant = obj.get(prop)
	if not _base.has(prop) or (_wrote.has(prop) and _wrote[prop] != now):
		_base[prop] = now
		_wrote.erase(prop)
	return _base[prop]


func _write(obj: Object, prop: String, value: Variant) -> void:
	obj.set(prop, value)
	_wrote[prop] = obj.get(prop)
