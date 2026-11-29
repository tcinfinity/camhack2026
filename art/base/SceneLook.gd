class_name SceneLook
extends RefCounted
## Shared helpers for the graphics quality of the gameplay scenes outside the
## Run (the Earth launch, the landing, the hub, mining, the polar rim ...).
## Each scene re-applies its look from GraphicsSettings.level() on
## GameState.camera_tier_changed (a quality change re-sends it); these helpers
## only build things and write absolute values, so a repeat never compounds.
##
## - motes(): drifting dust in the air, MANAGED (the quality sets its amount
##   here, not GraphicsQuality, again on every look change), hidden where the
##   share is 0.
## - far_blur(): Ultra's soft far depth of field, as camera attributes.
## - grade(): the warm, soft colour grade of the Ultra reference (a touch less
##   saturated and brighter, under the wider bloom), off below High.
## - space_glow(): the bloom of the space shots (arrival, entry): none on Low,
##   a wide soft halo round flames, plasma and the sun on Ultra.

## Share of a motes() layer drawn per quality (Low .. Ultra).
const MOTE_SHARE: Array[float] = [0.0, 0.5, 1.0, 1.6]
## The least FeedView.set_quality() per quality: a far craft's picture still
## degrades with the distance, but is drawn at least at the quality's camera
## floor (GraphicsSettings.LOOK_FLOOR): Medium about Mk II, High about Mk III,
## Ultra native HDR. Low is the camera as it is.
const FEED_FLOOR: Array[float] = [0.0, 0.2, 0.6, 1.0]

static var _dot: GradientTexture2D


static func level() -> int:
	return GraphicsSettings.level()


static func is_ultra() -> bool:
	return GraphicsSettings.level() == GraphicsSettings.ULTRA


## The value for the quality in use from one per level (Low .. Ultra).
static func pick(values: Array) -> Variant:
	return values[clampi(GraphicsSettings.level(), 0, values.size() - 1)]


## The feed quality to draw for a story quality `q` (see FEED_FLOOR).
static func feed_quality(q: float) -> float:
	return maxf(q, float(pick(FEED_FLOOR)))


## A soft round white dot (shared).
static func dot() -> GradientTexture2D:
	if _dot == null:
		var grad := Gradient.new()
		grad.set_color(0, Color(1, 1, 1, 1))
		grad.set_color(1, Color(1, 1, 1, 0))
		_dot = GradientTexture2D.new()
		_dot.gradient = grad
		_dot.fill = GradientTexture2D.FILL_RADIAL
		_dot.fill_from = Vector2(0.5, 0.5)
		_dot.fill_to = Vector2(0.5, 0.0)
		_dot.width = 64
		_dot.height = 64
	return _dot


## Unshaded soft billboard: `color` (alpha = how dense), additive if `add`.
static func billboard(color: Color, add := false, lit := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL if lit else BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if add else BaseMaterial3D.BLEND_MODE_MIX
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = dot()
	m.albedo_color = color
	m.disable_receive_shadows = true
	if add:
		m.disable_fog = true
	return m


## Drifting motes in a box of half size `box`: `base` particles at High, more on
## Ultra, fewer on Medium, none on Low (set_motes re-applies the share).
static func motes(base: int, box: Vector3, color: Color, size: float, wind: Vector3,
		life := 10.0) -> CPUParticles3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	quad.material = billboard(color)
	var p := CPUParticles3D.new()
	p.name = "Motes"
	p.mesh = quad
	p.set_meta(GraphicsQuality.MANAGED, true)
	p.set_meta("mote_base", base)
	p.amount = maxi(1, base)
	p.lifetime = life
	p.preprocess = life
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = box
	p.direction = wind.normalized() if wind.length() > 0.0 else Vector3.UP
	p.spread = 20.0
	p.initial_velocity_min = wind.length() * 0.5
	p.initial_velocity_max = wind.length() * 1.3
	p.gravity = Vector3(0.0, -0.02, 0.0)
	p.scale_amount_min = 0.35
	p.scale_amount_max = 1.2
	# Re-applies the share itself whenever the look does (a quality change).
	var again := func(_tier: int) -> void: set_motes(p)
	p.tree_entered.connect(func() -> void:
		if not GameState.camera_tier_changed.is_connected(again):
			GameState.camera_tier_changed.connect(again))
	p.tree_exiting.connect(func() -> void:
		if GameState.camera_tier_changed.is_connected(again):
			GameState.camera_tier_changed.disconnect(again))
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.2, 0.8, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
	p.color_ramp = fade
	set_motes(p)
	return p


## Re-applies the quality's share to a motes() layer; safe to repeat.
static func set_motes(p: CPUParticles3D) -> void:
	var share: float = pick(MOTE_SHARE)
	p.visible = share > 0.0
	p.emitting = share > 0.0
	var want := maxi(1, roundi(int(p.get_meta("mote_base", p.amount)) * share))
	if p.amount != want:
		p.amount = want


## Ultra's soft far blur: sharp up to `from` metres, fully soft `transition` on.
static func far_blur(from: float, transition: float, amount := 0.05) -> CameraAttributesPractical:
	var a := CameraAttributesPractical.new()
	a.dof_blur_far_enabled = true
	a.dof_blur_far_distance = from
	a.dof_blur_far_transition = transition
	a.dof_blur_amount = amount
	return a


## The glow of a space shot's own environment per quality (absolute values;
## call again on a look change). Low has none: flames and plasma stay crisp.
static func space_glow(env: Environment) -> void:
	var q := GraphicsSettings.level()
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 6.0
	env.glow_enabled = q >= GraphicsSettings.MEDIUM
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.glow_intensity = [0.0, 0.6, 0.85, 1.1][q]
	env.glow_bloom = [0.0, 0.0, 0.03, 0.1][q]
	env.glow_hdr_threshold = 0.85 if q == GraphicsSettings.ULTRA else 1.0
	env.set_glow_level(5, 0.5 if q == GraphicsSettings.ULTRA else 0.0)
	env.set_glow_level(6, 0.4 if q == GraphicsSettings.ULTRA else 0.0)
	grade(env, 1.04, 0.95, 1.02)
	GraphicsQuality.authored(env, ["glow_bloom"])


## The colour grade: Ultra softer and warmer (the reference picture), High a
## touch of it, Low and Medium as authored.
static func grade(env: Environment, contrast := 1.0, saturation := 0.88, brightness := 1.06) -> void:
	var q := GraphicsSettings.level()
	env.adjustment_enabled = q >= GraphicsSettings.HIGH
	if q == GraphicsSettings.ULTRA:
		env.adjustment_contrast = contrast
		env.adjustment_saturation = saturation
		env.adjustment_brightness = brightness
	else:
		env.adjustment_contrast = 1.0
		env.adjustment_saturation = lerpf(1.0, saturation, 0.4)
		env.adjustment_brightness = lerpf(1.0, brightness, 0.4)
