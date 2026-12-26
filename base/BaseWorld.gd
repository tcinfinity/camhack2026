extends Node3D
## The 3D base diorama (CB-003 §1.1, docs/design/11-base-hub-mk4.png): terrain,
## the buildings on their plots, the sunset rig, drifting dust and a slowly
## swaying camera. Goes inside a FeedView, so it renders at the camera tier.
##
## Graphics quality (on top of GraphicsQuality, which drops AO, fog and bloom on
## Low): Low has short shadows, thin motes and no dust devil; Medium the
## shadows a little longer; High is the tuned look, with a soft glow round the
## marker lights; Ultra is the sunset of the reference: light shafts from the
## low sun, a light warm haze that takes the sky's colour, a wide bloom, a soft
## far blur on the mesas, a softer warmer grade, more dust in the air and the
## marker lights throwing warm pools of light on the ground.
## Owner: WS-1.

const SKY_SHADER := preload("res://art/base/base_sky.gdshader")
## The Blender camera: 27 mm on a 36 mm sensor, shifted to look a little right.
const CAMERA_FOV := 67.4
const CAMERA_SHIFT_X := 0.13
const CAMERA_FROM := Vector3(-6, 15, 50)
const CAMERA_TARGET := Vector3(2, 2.5, -30)
const ORBIT_DEG := 6.0      # sway either side of the reference view
const ORBIT_PERIOD_S := 70.0
const DAY_PERIOD_S := 360.0 # sunset -> night -> sunset; 0 = the reference sunset
const DEVIL_AT := Vector3(-48, 0, -135)   # the dust devil on the horizon
const SUN_DIR := Vector3(0.292, 0.03, -0.956)    # where the sky draws the sun
## Light depth haze: far out, never a wall (the mesas stay in view).
const FOG_BEGIN := 150.0
const FOG_END := 1100.0
const FOG_DENSITY := 0.4
const LIGHT_DIR := Vector3(0.292, 0.2, -0.956)  # a little higher, so the ground is lit

var camera: Camera3D
var environment: Environment
var time := 0.0
var highlighted := ""  # plot id
var previewed := ""    # "building:tier:plot"
var _highlight: Node3D
var _preview: Node3D
var _sun: DirectionalLight3D
var _sky := ShaderMaterial.new()
var _plots := {}   # id -> Node3D holding the plot's current look
var _terrain := BaseTerrain.new()
var _motes: CPUParticles3D
var _devil: CPUParticles3D
var _halos := Node3D.new()   # glow round the marker lights: High and Ultra
var _lamp_lights: Array[OmniLight3D] = []   # Ultra
var _blur := SceneLook.far_blur(170.0, 300.0, 0.04)
var _states := {}  # id -> "empty" | "scaffold" | "tierN"


func _init() -> void:
	add_child(_terrain.build())
	for id: String in BaseArt.PLOTS:
		var holder := Node3D.new()
		holder.name = "Plot_" + id
		add_child(holder)
		_plots[id] = holder
		set_building(id, 0, false)
	_build_rig()
	_build_dust()
	_build_halos()
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_FRUSTUM
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.near = 0.5
	camera.far = 2000.0
	camera.size = 2.0 * camera.near * tan(deg_to_rad(CAMERA_FOV) * 0.5)
	camera.frustum_offset = Vector2(CAMERA_SHIFT_X * camera.size, 0.0)
	camera.current = true
	add_child(camera)
	_place_camera(0.0)


func _ready() -> void:
	apply_tier(GameState.camera_tier)
	GameState.camera_tier_changed.connect(apply_tier)


func _process(delta: float) -> void:
	time += delta
	_place_camera(time)
	if DAY_PERIOD_S > 0.0:
		set_night(0.5 - 0.5 * cos(TAU * time / DAY_PERIOD_S))


## Shows `tier` (0 = nothing built) of `id` on `plot` (its own by default);
## `constructing` adds the scaffold and hologram for the next one.
func set_building(id: String, tier: int, constructing: bool, plot := "") -> void:
	var at := plot if plot != "" else id
	if not _plots.has(at):
		return
	var state := "scaffold" if constructing else ("tier%d" % tier if tier > 0 else "empty")
	var key := "%s:%s:%d" % [id, state, tier]
	var holder: Node3D = _plots[at]
	if holder.get_meta("key", "") == key:
		return
	holder.set_meta("key", key)
	_states[at] = state
	for child in holder.get_children():
		holder.remove_child(child)
		child.free()
	if tier > 0:
		holder.add_child(BaseArt.building(id, tier, at))
	if constructing:
		holder.add_child(BaseArt.scaffold(id, tier > 0, at))
	elif tier == 0:
		holder.add_child(BaseArt.empty_plot(at))


## Lights the outline of `plot`; "" for none.
func highlight(plot: String) -> void:
	if plot == highlighted:
		return
	highlighted = plot
	_free(_highlight)
	_highlight = null
	if _plots.has(plot):
		_highlight = BaseArt.highlight(plot)
		add_child(_highlight)


## Shows the hologram of `id` at `tier` on `plot`; "" takes it away.
func preview(id: String, tier := 1, plot := "") -> void:
	var key := "%s:%d:%s" % [id, tier, plot] if id != "" else ""
	if key == previewed:
		return
	previewed = key
	_free(_preview)
	_preview = null
	if id != "":
		_preview = BaseArt.preview(id, tier, plot if plot != "" else id)
		add_child(_preview)


func _free(node: Node3D) -> void:
	if node != null:
		remove_child(node)
		node.free()


## Where `point` is drawn in a viewport of `pixels`, as 0..1 of it. Not
## Camera3D.unproject_position: that is wrong vertically for this off-centre
## (frustum) camera, by about 100 px at 900 lines.
## The direction seen at `uv` of the picture: screen_uv() the other way round.
func ray(uv: Vector2, pixels: Vector2) -> Vector3:
	var view := Vector2(camera.size, camera.size * pixels.y / pixels.x)
	var on := Vector2(uv.x - 0.5, 0.5 - uv.y) * view + camera.frustum_offset
	return (camera.transform.basis * Vector3(on.x, on.y, -camera.near)).normalized()


func screen_uv(point: Vector3, pixels: Vector2) -> Vector2:
	var local := camera.transform.affine_inverse() * point
	var on := Vector2(local.x, local.y) * (camera.near / -local.z) - camera.frustum_offset
	var view := Vector2(camera.size, camera.size * pixels.y / pixels.x)
	return Vector2(0.5 + on.x / view.x, 0.5 - on.y / view.y)


func state_of(id: String) -> String:
	return _states.get(id, "")


func plot(id: String) -> Node3D:
	return _plots.get(id)


## Day/night tint: 0 = the sunset of the reference, 1 = deepest night.
func set_night(night: float) -> void:
	_sky.set_shader_parameter("brightness", lerpf(1.0, 0.22, night))
	_sun.light_energy = lerpf(1.15, 0.3, night)
	_sun.light_color = Color("ffd3ae").lerp(Color("9fb0ff"), night)
	environment.ambient_light_energy = lerpf(0.82, 0.48, night)
	environment.ambient_light_color = Color("b08a92").lerp(Color("6a6c9c"), night)
	environment.fog_light_color = Color("a87064").lerp(Color("2a2438"), night)


## The camera tier switches the costly features, as MarsEnvironment does.
func apply_tier(tier: int) -> void:
	var t: Dictionary = Tuning.CAMERA_TIERS[clampi(GraphicsSettings.look_tier(tier), 1, Tuning.CAMERA_TIERS.size()) - 1]
	_sun.shadow_enabled = bool(t.get("shadows", false))
	environment.ssao_enabled = bool(t.get("ssao", false))
	environment.volumetric_fog_enabled = bool(t.get("volumetric", false))
	environment.glow_intensity = float(t.get("glow", 0.6))
	# The graphics quality (GraphicsQuality) re-applies on top of these after this.
	GraphicsQuality.authored(environment, ["ssao_enabled", "volumetric_fog_enabled"])
	_apply_quality()


## The graphics quality's share of the diorama (see the header); safe to repeat.
func _apply_quality() -> void:
	var q := GraphicsSettings.level()
	var ultra := q == GraphicsSettings.ULTRA
	_sun.directional_shadow_max_distance = SceneLook.pick([90.0, 150.0, 200.0, 260.0])
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS \
		if q == GraphicsSettings.LOW else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	_sun.light_volumetric_fog_energy = 1.5 if ultra else 1.0
	environment.volumetric_fog_density = 0.0009 if ultra else 0.0012
	environment.fog_aerial_perspective = 0.25 if ultra else 0.0
	environment.fog_sun_scatter = 0.12 if ultra else 0.04
	environment.glow_bloom = 0.08 if ultra else 0.01
	environment.glow_hdr_threshold = 0.9 if ultra else 1.1
	SceneLook.grade(environment, 1.0, 0.9, 1.05)
	GraphicsQuality.authored(environment, ["glow_bloom"])
	camera.attributes = _blur if ultra else null
	var share: float = SceneLook.pick([0.35, 0.7, 1.0, 1.6])
	_motes.amount = maxi(1, roundi(220 * share))
	_devil.visible = q >= GraphicsSettings.MEDIUM
	_devil.emitting = _devil.visible
	_halos.visible = q >= GraphicsSettings.HIGH
	if ultra and _lamp_lights.is_empty():
		for at in _terrain.lamps:
			var lamp := OmniLight3D.new()
			lamp.light_color = Color("ffb35c")
			lamp.light_energy = 1.4
			lamp.omni_range = 5.0
			lamp.omni_attenuation = 1.6
			lamp.position = at + Vector3(0, 0.3, 0)
			add_child(lamp)
			_lamp_lights.append(lamp)
	elif not ultra and not _lamp_lights.is_empty():
		for lamp in _lamp_lights:
			lamp.queue_free()
		_lamp_lights.clear()


func _place_camera(t: float) -> void:
	var a := deg_to_rad(ORBIT_DEG) * sin(TAU * t / ORBIT_PERIOD_S)
	var pivot := Vector3(0, 0, -5)
	var from := pivot + (CAMERA_FROM - pivot).rotated(Vector3.UP, a)
	var to := pivot + (CAMERA_TARGET - pivot).rotated(Vector3.UP, a)
	camera.transform = Transform3D(Basis.looking_at(to - from), from)


func _build_rig() -> void:
	_sky.shader = SKY_SHADER
	_sky.set_shader_parameter("sun_dir", SUN_DIR.normalized())
	var sky := Sky.new()
	sky.sky_material = _sky
	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_exposure = 0.9
	environment.tonemap_white = 6.0
	environment.glow_enabled = true
	environment.glow_hdr_threshold = 1.1
	environment.glow_bloom = 0.01
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_depth_begin = FOG_BEGIN
	environment.fog_depth_end = FOG_END
	environment.fog_density = FOG_DENSITY
	environment.fog_sky_affect = 0.0
	environment.fog_sun_scatter = 0.04
	environment.volumetric_fog_density = 0.0018
	environment.volumetric_fog_albedo = Color("e8b89a")
	environment.volumetric_fog_anisotropy = 0.6
	environment.volumetric_fog_length = 140.0
	environment.volumetric_fog_sky_affect = 0.0
	environment.ssao_radius = 1.6
	environment.ssao_intensity = 2.0
	var world_env := WorldEnvironment.new()
	world_env.environment = environment
	add_child(world_env)
	_sun = DirectionalLight3D.new()
	_sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	_sun.basis = Basis.looking_at(-LIGHT_DIR.normalized())
	_sun.directional_shadow_max_distance = 200.0
	_sun.shadow_blur = 1.5
	add_child(_sun)
	var fill := DirectionalLight3D.new()  # cool light from the sky behind the camera
	fill.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	fill.light_color = Color("b9a6c8")
	fill.light_energy = 0.32
	fill.rotation_degrees = Vector3(-35, -25, 0)
	add_child(fill)
	set_night(0.0)


## A soft round sprite that drifts: motes over the base and the dust devil.
func _particles(amount: int, size: float, colour: Color) -> CPUParticles3D:
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 1))
	grad.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_texture = tex
	mat.albedo_color = colour
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	quad.material = mat
	var p := CPUParticles3D.new()
	p.mesh = quad
	p.amount = amount
	p.lifetime = 12.0
	p.preprocess = 12.0
	p.gravity = Vector3.ZERO
	p.scale_amount_min = 0.4
	p.scale_amount_max = 1.2
	add_child(p)
	return p


func _build_dust() -> void:
	var motes := _particles(220, 0.16, Color(1.0, 0.86, 0.72, 0.5))
	motes.set_meta(GraphicsQuality.MANAGED, true)   # _apply_quality sets its amount
	_motes = motes
	motes.position = Vector3(0, 7, 0)
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	motes.emission_box_extents = Vector3(45, 7, 35)
	motes.direction = Vector3(1, 0.05, 0.2)
	motes.spread = 15.0
	motes.initial_velocity_min = 0.4
	motes.initial_velocity_max = 1.6
	var devil := _particles(160, 7.0, Color(0.82, 0.56, 0.43, 0.07))
	_devil = devil
	devil.position = DEVIL_AT
	devil.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	devil.emission_sphere_radius = 2.5
	devil.direction = Vector3.UP
	devil.spread = 12.0
	devil.initial_velocity_min = 1.5
	devil.initial_velocity_max = 3.5
	devil.lifetime = 9.0
	devil.preprocess = 9.0



## A soft additive glow round each marker light, for the bloom to widen.
func _build_halos() -> void:
	_halos.name = "LampHalos"
	add_child(_halos)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_texture = SceneLook.dot()
	mat.albedo_color = Color(2.0, 1.2, 0.5, 0.4)
	mat.disable_fog = true
	var quad := QuadMesh.new()
	quad.size = Vector2(0.8, 0.8)
	quad.material = mat
	for at in _terrain.lamps:
		var mi := MeshInstance3D.new()
		mi.mesh = quad
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = at
		_halos.add_child(mi)
