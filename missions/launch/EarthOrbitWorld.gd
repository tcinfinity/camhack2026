class_name EarthOrbitWorld
extends Node3D
## The high part of the Earth launch (CB-002 §1.2): a black sky fading in from
## blue, stars, the sun, the curved Earth below and the rocket with its staging,
## filmed in a few shots. Full quality, like the pad. Owner: E.
##
## EarthLaunch calls update() with the cut it wants; nothing here reads input.
## The upper stage stays at the origin (+x is downrange) and the Earth moves.
##
## Graphics quality: Low has short sun shadows and no light from the engine on
## the rocket's skin beyond the plume; High is the tuned look; Ultra blooms the
## plumes and the sun wider (a lower glow threshold and more bloom), softens the
## grade and lets the engine light cast shadows down the stages. The Earth
## (earth_planet, earth_clouds, earth_atmosphere shaders) draws fewer noise
## octaves on the lower tiers; Low has no cloud shell (the ground shader draws
## the cloud itself, without shadows), and the clouds shade themselves by their
## thickness on High and Ultra only. The ground is NASA's Blue Marble and Black
## Marble (art/earth/), in EarthMap's layout.

const PLANET_SHADER := preload("res://missions/launch/earth_planet.gdshader")
const AIR_SHADER := preload("res://missions/launch/earth_atmosphere.gdshader")
const CLOUD_SHADER := preload("res://missions/launch/earth_clouds.gdshader")
## NASA Blue Marble (day) and Black Marble (city lights, with a water mask).
const DAY_MAP := preload("res://art/earth/earth_day.jpg")
const LIGHTS_WATER := preload("res://art/earth/earth_lights_water.png")
const RADIUS := 2000.0
const AIR_RADIUS := 2034.0
const CLOUD_HEIGHT := 3.0         # the cloud deck over the ground
## Most noise octaves per graphics quality (Low .. Ultra): ground, cloud.
const GROUND_OCTAVES: Array[int] = [4, 7, 9, 10]
const CLOUD_OCTAVES: Array[int] = [3, 5, 7, 8]
const SUN_DIR := Vector3(0.80, 0.11, -0.59)
const SKY_LOW := Color(0.13, 0.27, 0.52)
const SKY_HIGH := Color(0.002, 0.003, 0.008)
const FRAME_LEFT := 0.13          # radians
const PIVOT_Y := 29.0            # height on the rocket that stays at the origin
const UPPER_NOZZLE_Y := EarthRocket.UPPER_NOZZLE_Y

var rocket := EarthRocket.new()
var staging: EarthStaging
var camera := Camera3D.new()
var environment := Environment.new()

var _attitude := Node3D.new()    # turns the rocket from upright to downrange
var _planet := Node3D.new()
var _globe: MeshInstance3D
var _ground := ShaderMaterial.new()
var _clouds: MeshInstance3D
var _cloud_mat := ShaderMaterial.new()
var _stars: MeshInstance3D
var _star_mat := StandardMaterial3D.new()
var _plume_first: Array[MeshInstance3D] = []
var _plume_upper: Array[MeshInstance3D] = []
var _sparks: GPUParticles3D
var _engine_light := OmniLight3D.new()
var _noise := FastNoiseLite.new()
var _time := 0.0
var _sun := DirectionalLight3D.new()


func _init() -> void:
	_noise.seed = 9
	_noise.frequency = 1.0
	_build_sky()
	_build_planet()
	_build_rocket()
	camera.fov = 48.0
	camera.near = 0.5
	camera.far = 20000.0
	add_child(camera)


func _enter_tree() -> void:
	GameState.camera_tier_changed.connect(_on_look_changed)
	apply_quality()


func _exit_tree() -> void:
	GameState.camera_tier_changed.disconnect(_on_look_changed)


func _on_look_changed(_tier: int) -> void:
	apply_quality()


## The graphics quality's share of this scene (see the header); safe to repeat.
func apply_quality() -> void:
	var q := GraphicsSettings.level()
	var ultra := q == GraphicsSettings.ULTRA
	_sun.directional_shadow_max_distance = SceneLook.pick([80.0, 120.0, 140.0, 200.0])
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS \
		if q == GraphicsSettings.LOW else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	_engine_light.visible = q >= GraphicsSettings.MEDIUM
	_engine_light.shadow_enabled = ultra
	GraphicsQuality.authored(_engine_light, ["shadow_enabled"])
	environment.glow_bloom = 0.12 if ultra else 0.06
	environment.glow_hdr_threshold = 0.9 if ultra else 1.05
	environment.glow_intensity = 1.1 if ultra else 0.9
	SceneLook.grade(environment, 1.04, 0.92, 1.03)
	GraphicsQuality.authored(environment, ["glow_bloom"])
	var low := q == GraphicsSettings.LOW
	_ground.set_shader_parameter("octaves", SceneLook.pick(GROUND_OCTAVES))
	_ground.set_shader_parameter("cloud_octaves", SceneLook.pick(CLOUD_OCTAVES))
	_ground.set_shader_parameter("inline_clouds", low)
	_cloud_mat.set_shader_parameter("octaves", SceneLook.pick(CLOUD_OCTAVES))
	_cloud_mat.set_shader_parameter("self_shadow", q >= GraphicsSettings.HIGH)
	_clouds.visible = not low


## shot: "climb" | "staging" | "upper" | "orbit" | "burn" | "coast".
## t: seconds into the shot. look: {pitch: radians from upright, height: metres
## of the rocket above the surface (scene units), first: 0..1 first-stage thrust,
## upper: 0..1 second-stage thrust, sep: seconds since separation (< 0 none),
## sky: 0 blue .. 1 black}.
func update(shot: String, t: float, look: Dictionary, dt: float) -> void:
	_time += dt
	camera.current = true
	var pitch: float = look["pitch"]
	var first: float = look["first"]
	var upper: float = look["upper"]
	var sep: float = look["sep"]
	var dark: float = look["sky"]
	_attitude.rotation.z = -pitch
	_planet.position.y = -(RADIUS + float(look["height"]))
	# The ground slides by below; leaving, the map is turned to its best side
	# however long the orbit lasted (the shots dissolve over the change).
	if shot == "coast":
		_globe.basis = EarthMap.globe_basis(SUN_DIR.normalized())
	else:
		_globe.rotate_z(dt * 0.006)
	environment.background_color = SKY_LOW.lerp(SKY_HIGH, dark)
	_star_mat.albedo_color = Color(1, 1, 1, smoothstep(0.35, 1.0, dark))

	staging.update(first, upper, sep, dt)
	_separate(sep)
	# The spent stage is long gone by the orbit shots.
	rocket.first_stage.visible = shot in ["climb", "staging"]
	var flicker := 1.0 + 0.15 * _noise.get_noise_1d(_time * 21.0)
	# A cut engine sputters out; the jets of gas are EarthStaging's.
	var sputter := 1.0 + 0.3 * _noise.get_noise_1d(_time * 60.0)
	_set_plumes(_plume_first, staging.first, flicker if first > 0.02 else sputter)
	_set_plumes(_plume_upper, staging.upper, flicker if upper > 0.02 else sputter)
	_sparks.emitting = first > 0.05
	_engine_light.light_energy = maxf(first * 5.0, upper * 2.5) * flicker
	_engine_light.position.y = (UPPER_NOZZLE_Y if upper > first else -2.0) - PIVOT_Y - 2.0

	var shake := Vector3(_noise.get_noise_2d(_time * 24.0, 0.0), _noise.get_noise_2d(_time * 29.0, 40.0),
		0.0) * (first * 0.5 + upper * 0.12)
	_frame(shot, t, pitch, shake)


## The spent stage backing away from the second as it tumbles, both turned as
## their Rcs says (sep < 0: still one rocket).
func _separate(sep: float) -> void:
	var drift := Vector3.ZERO
	if sep >= 0.0:   # kicked back along the axis, drifting off to one side
		drift = Vector3(0.25 * sep * sep, -(1.6 * sep + 0.7 * sep * sep), 0.0)
	staging.spent_rcs.apply(drift)
	staging.upper_rcs.apply()


func _set_plumes(plumes: Array[MeshInstance3D], power: float, flicker: float) -> void:
	for p in plumes:
		p.visible = power > 0.02
		var width := 0.4 + 0.6 * minf(power * 1.6, 1.0)   # pinches in as it dies
		p.scale = Vector3(width, (0.5 + 0.5 * power) * flicker, width)
		(p.material_override as ShaderMaterial).set_shader_parameter("power", clampf(power * 1.4, 0.0, 1.0))


## Camera shots. `axis` is the way the rocket points.
func _frame(shot: String, t: float, pitch: float, shake: Vector3) -> void:
	var axis := Vector3(sin(pitch), cos(pitch), 0.0)
	var pos := Vector3.ZERO
	var target := Vector3.ZERO
	camera.fov = 48.0
	match shot:
		"climb":
			pos = Vector3(-14.0 - t * 0.8, 10.0 - t * 0.5, 92.0 - t * 1.2)
			target = axis * -6.0
		"staging":
			pos = axis * -5.0 + Vector3(14.0 + t * 1.5, -9.0, 50.0 + t * 3.0)
			target = axis * -12.0
		"upper":
			pos = axis * (-42.0 + t * 0.6) + Vector3(0.0, 11.0, 21.0 - t * 0.5)
			target = axis * 12.0 + Vector3(0.0, -3.0, 0.0)
		"orbit":
			var a := -0.75 + t * 0.03
			pos = Vector3(sin(a) * 66.0, 17.0, cos(a) * 66.0)
			target = Vector3(6.0, -3.0, 0.0)
		"burn":
			pos = axis * -28.0 + Vector3(0.0, 8.0, 42.0)
			target = axis * 2.0
			camera.fov = 52.0
		"coast":
			# The rocket leaves the camera behind and the Earth becomes a ball.
			pos = axis * (-46.0 - t * t * 4.0) + Vector3(0.0, 10.0 + t * 9.0, 26.0 + t * 6.0)
			target = axis * (8.0 - t * 2.0) + Vector3(0.0, -t * t * 22.0, 0.0)
	camera.position = pos + shake
	var aim := (target + shake * 0.4 - camera.position).normalized()
	var up := Vector3.UP
	if shot == "coast":   # turn round to watch the whole Earth fall away
		var round := smoothstep(0.4, 2.8, t)
		aim = aim.slerp((_planet.position - camera.position).normalized(), round)
		up = Vector3.UP.slerp(Vector3.RIGHT, round)
	camera.basis = Basis.looking_at(aim, up)
	# Turn a little right: the rocket sits left of the clock column.
	# Staging is long: turn further so both halves stay clear of the clock.
	camera.rotate_y(-(FRAME_LEFT + (0.13 if shot == "staging" else 0.0)))
	_stars.position = camera.position


# --- Building ----------------------------------------------------------------

func _build_sky() -> void:
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = SKY_LOW
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("5a6f9a")
	environment.ambient_light_energy = 0.55
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_white = 6.0
	environment.glow_enabled = true
	environment.glow_intensity = 0.9
	environment.glow_bloom = 0.06
	environment.glow_hdr_threshold = 1.05
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	var we := WorldEnvironment.new()
	we.environment = environment
	add_child(we)

	_sun.light_color = Color("ffe3c4")
	_sun.light_energy = 1.9
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 140.0
	_sun.basis = Basis.looking_at(-Vector3(0.75, 0.35, 0.55).normalized())
	add_child(_sun)
	var earthshine := DirectionalLight3D.new()
	earthshine.light_color = Color("5c8fe0")
	earthshine.light_energy = 0.55
	earthshine.basis = Basis.looking_at(Vector3(0.1, 1.0, -0.2).normalized(), Vector3.BACK)
	add_child(earthshine)

	_star_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_star_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_star_mat.disable_fog = true
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for i in 900:
		var dir := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		var side := dir.cross(Vector3.UP).normalized()
		var up := side.cross(dir)
		var s := rng.randf_range(4.0, 12.0) * (2.2 if rng.randf() < 0.03 else 1.0)
		var at := dir * 9000.0
		for v: Vector3 in [at - side * s, at + up * s, at + side * s, at - side * s, at + side * s, at - up * s]:
			st.add_vertex(v)
	_stars = MeshInstance3D.new()
	_stars.mesh = st.commit()
	_star_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_stars.material_override = _star_mat
	add_child(_stars)

	# The sun just over the limb; the glow does the rest.
	var disc := StandardMaterial3D.new()
	disc.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	disc.albedo_color = Color(14.0, 11.0, 7.5)
	disc.disable_fog = true
	var ball := ArtKit.part(ArtKit.sphere(55.0, 110.0, 24), disc, SUN_DIR.normalized() * 8000.0)
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ball)


func _build_planet() -> void:
	add_child(_planet)
	_ground.shader = PLANET_SHADER
	_ground.set_shader_parameter("day_map", DAY_MAP)
	_ground.set_shader_parameter("lights_water", LIGHTS_WATER)
	_ground.set_shader_parameter("sun_dir", SUN_DIR.normalized())
	_ground.set_shader_parameter("radius", RADIUS)
	_ground.set_shader_parameter("cloud_height", CLOUD_HEIGHT / RADIUS)
	_globe = _ball(RADIUS, 384, 192, _ground)
	_globe.basis = EarthMap.globe_basis(SUN_DIR.normalized())
	_planet.add_child(_globe)
	# The cloud deck turns with the globe; the air above both.
	_cloud_mat.shader = CLOUD_SHADER
	_cloud_mat.render_priority = -1   # before the air, which lies over it at the limb
	_cloud_mat.set_shader_parameter("sun_dir", SUN_DIR.normalized())
	_cloud_mat.set_shader_parameter("radius", RADIUS + CLOUD_HEIGHT)
	_clouds = _ball(RADIUS + CLOUD_HEIGHT, 320, 160, _cloud_mat)
	_globe.add_child(_clouds)
	var air := ShaderMaterial.new()
	air.shader = AIR_SHADER
	air.set_shader_parameter("sun_dir", SUN_DIR.normalized())
	air.set_shader_parameter("planet_radius", RADIUS)
	air.set_shader_parameter("air_radius", AIR_RADIUS)
	_planet.add_child(_ball(AIR_RADIUS, 256, 128, air))


func _ball(radius: float, segments: int, rings: int, mat: Material) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = segments
	mesh.rings = rings
	var mi := ArtKit.part(mesh, mat)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _build_rocket() -> void:
	add_child(_attitude)
	rocket.position.y = -PIVOT_Y
	_attitude.add_child(rocket)
	for spec: Array in [[1.8, 22.0], [0.9, 12.0]]:
		_plume_first.append(_plume(rocket.first_stage, spec[0], spec[1], 0.0, Color(1.0, 0.93, 0.80),
			Color(1.0, 0.45, 0.14)))
	# In vacuum: wider, shorter and pale blue.
	for spec: Array in [[0.85, 15.0], [0.4, 8.0]]:
		_plume_upper.append(_plume(rocket.upper, spec[0], spec[1], UPPER_NOZZLE_Y,
			Color(0.75, 0.85, 1.0), Color(0.20, 0.36, 0.85)))

	_sparks = EarthFx.particles({"amount": 160, "life": 0.3, "direction": Vector3.DOWN, "spread": 9.0,
		"speed": Vector2(35.0, 55.0), "size": 2.4, "grow": Vector2(0.9, 2.4), "glow": true,
		"box": Vector3(1.3, 0.2, 1.3), "local": true,
		"colors": [Color(3.0, 2.4, 1.6, 0.4), Color(2.2, 0.9, 0.2, 0.3), Color(0.8, 0.2, 0.05, 0.0)],
		"offsets": [0.0, 0.35, 1.0]})
	rocket.first_stage.add_child(_sparks)

	staging = EarthStaging.new(rocket)

	_engine_light.light_color = Color("ffb066")
	_engine_light.omni_range = 34.0
	_attitude.add_child(_engine_light)


func _plume(parent: Node3D, radius: float, length: float, y: float, core: Color, edge: Color) -> MeshInstance3D:
	var p := EarthFx.plume(radius, length)
	var mat := p.material_override as ShaderMaterial
	mat.set_shader_parameter("core", core)
	mat.set_shader_parameter("edge", edge)
	p.position.y = y
	p.visible = false
	parent.add_child(p)
	return p
