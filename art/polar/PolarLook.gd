class_name PolarLook
extends RefCounted
## The Polar Rim's look (CB-003 §2.1): white and blue-grey, frost haze, glossy
## pale-blue ice. Colours and fog are in levels/sites/polar_rim/site.json.
##
## The site's haze is pushed out (FOG_REACH times the site's distances, and
## never fully opaque) so the rim stays in view. Graphics quality: the snow's
## detail (snow_ground.gdshader) follows it: Low plain snow, Medium the wind
## drifts, High the tuned look, Ultra wind ripples that catch the low sun and
## ice crystals glinting; Ultra also adds a soft far blur and a wider bloom.

const GROUND := preload("res://art/polar/snow_ground.gdshader")
const LIFT := 0.05     # ice above the road mesh
const ROW_M := 0.5
const COLUMNS := 8
const FOG_REACH := 4.0   # the haze starts and closes this much further out than site.json
const FOG_MOST := 0.7    # and is never more opaque than this
const VOLUMETRIC := 0.0012
const SUN_SCATTER := 0.05

static var _ground: ShaderMaterial
static var _blur := SceneLook.far_blur(120.0, 220.0, 0.035)


static func colour(hex: String) -> Color:
	return Color.from_string(hex, Color.MAGENTA)


## The material for RunRoad meshes on this site (one, shared: the quality's
## detail is set on it by dress()).
static func ground_material() -> ShaderMaterial:
	if _ground == null:
		var t: Dictionary = PolarSite.data()["terrain"]
		_ground = ShaderMaterial.new()
		_ground.shader = GROUND
		for key: String in ["road", "ground_dark", "ground_light"]:
			_ground.set_shader_parameter(key, colour(t[key]))
	_ground.set_shader_parameter("detail", GraphicsSettings.level())
	return _ground


## Recolours a MarsEnvironment (sky, sun, haze), and again after a camera change.
static func dress(env: MarsEnvironment) -> void:
	_recolour(env)
	var again := func(_tier: int) -> void: _recolour(env)
	GameState.camera_tier_changed.connect(again)
	env.tree_exiting.connect(func() -> void: GameState.camera_tier_changed.disconnect(again))


static func _recolour(env: MarsEnvironment) -> void:
	var site := PolarSite.data()
	var haze := colour(site["fog"]["colour"])
	var horizon := colour(site["sky"]["horizon"])
	env.set_visibility(float(site["fog"]["begin"]) * FOG_REACH, float(site["fog"]["end"]) * FOG_REACH)
	env.environment.fog_density = FOG_MOST
	# Snow throws the low sun back: a thin glow in the air, not a white-out.
	env.environment.volumetric_fog_density = VOLUMETRIC
	env.environment.fog_sun_scatter = minf(env.environment.fog_sun_scatter, SUN_SCATTER)
	var ultra := GraphicsSettings.level() == GraphicsSettings.ULTRA
	if ultra:
		env.environment.glow_bloom = 0.1
	if _ground != null:
		_ground.set_shader_parameter("detail", GraphicsSettings.level())
	var cam := env.get_viewport().get_camera_3d() if env.is_inside_tree() else null
	if cam != null:
		cam.attributes = _blur if ultra else null
	env.environment.fog_light_color = haze
	env.environment.volumetric_fog_albedo = haze
	env.environment.ambient_light_color = colour(site["ambient"])
	env.sun.light_color = colour(site["sun"])
	var sky := env.environment.sky.sky_material
	if sky is ShaderMaterial:
		sky.set_shader_parameter("zenith", colour(site["sky"]["top"]))
		sky.set_shader_parameter("horizon", horizon)
		sky.set_shader_parameter("ground", haze)
		sky.set_shader_parameter("sun_color", colour(site["sun"]))
	elif sky is ProceduralSkyMaterial:   # Mk I: a copy, the Mars one is shared
		var flat: ProceduralSkyMaterial = sky
		flat.sky_top_color = colour(site["sky"]["top"])
		flat.sky_horizon_color = horizon
		flat.ground_horizon_color = haze
		flat.ground_bottom_color = haze


## A glossy pale-blue sheet over one lane from `from` to `to` metres, with white
## frost along its two ends and flecks across it. It follows the road's surface.
static func ice_patch(level: RunLevel, lane: int, from: float, to: float) -> Node3D:
	var site: Dictionary = PolarSite.data()["ice"]
	var centre := RunRover.lane_x(lane)
	var half := Tuning.RUN_LANE_WIDTH * 0.47
	var patch := Node3D.new()
	patch.name = "Ice"
	var sheet := SurfaceTool.new()
	sheet.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := maxi(ceili((to - from) / ROW_M), 1)
	for r in rows:
		var d0 := from + (to - from) * r / rows
		var d1 := from + (to - from) * (r + 1) / rows
		for c in COLUMNS:
			var x0 := centre - half + 2.0 * half * c / COLUMNS
			var x1 := centre - half + 2.0 * half * (c + 1) / COLUMNS
			_quad(sheet, level, [Vector2(x0, d0), Vector2(x0, d1), Vector2(x1, d1), Vector2(x1, d0)],
				LIFT)
	sheet.generate_normals()
	var gloss := StandardMaterial3D.new()
	gloss.albedo_color = Color(colour(site["colour"]), 0.92)
	gloss.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gloss.roughness = 0.06
	gloss.metallic = 0.45
	gloss.emission_enabled = true
	gloss.emission = colour(site["colour"])
	gloss.emission_energy_multiplier = 0.2
	gloss.cull_mode = BaseMaterial3D.CULL_DISABLED
	patch.add_child(ArtKit.part(sheet.commit(), gloss))

	var frost := SurfaceTool.new()
	frost.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3(lane, from, to))   # the same frost every time
	var teeth := 9
	for end: Array in [[from, 1.0], [to, -1.0]]:
		for i in teeth:
			var a := centre - half + 2.0 * half * i / teeth
			var b := centre - half + 2.0 * half * (i + 1) / teeth
			var tip: float = end[0] + end[1] * rng.randf_range(0.5, 1.6)
			_triangle(frost, level, [Vector2(a, end[0]), Vector2(b, end[0]),
				Vector2(rng.randf_range(a, b), tip)], LIFT + 0.01)
	for i in roundi((to - from) * 1.5):
		var at := Vector2(centre + rng.randf_range(-half, half), rng.randf_range(from, to))
		var s := rng.randf_range(0.05, 0.16)
		_quad(frost, level, [at + Vector2(-s, 0), at + Vector2(0, s * 2.0), at + Vector2(s, 0),
			at + Vector2(0, -s * 2.0)], LIFT + 0.01)
	frost.generate_normals()
	var white := ArtKit.material(colour(site["frost"]), 0.7, 0.0, 0.25)
	white.cull_mode = BaseMaterial3D.CULL_DISABLED
	patch.add_child(ArtKit.part(frost.commit(), white))
	return patch


## Corners are (x, distance along the road).
static func _quad(st: SurfaceTool, level: RunLevel, at: Array, lift: float) -> void:
	_triangle(st, level, [at[0], at[1], at[2]], lift)
	_triangle(st, level, [at[0], at[2], at[3]], lift)


static func _triangle(st: SurfaceTool, level: RunLevel, at: Array, lift: float) -> void:
	for p: Vector2 in at:
		st.add_vertex(Vector3(p.x, RunTerrain.height(level, p.x, p.y) + lift, -p.y))


## Falling snow; put it ahead of the camera.
static func snow() -> CPUParticles3D:
	var flakes := CPUParticles3D.new()
	flakes.amount = 900
	flakes.lifetime = 4.0
	flakes.preprocess = 4.0
	flakes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	flakes.emission_box_extents = Vector3(18.0, 1.0, 22.0)
	flakes.direction = Vector3(0.3, -1.0, 0.0)
	flakes.spread = 8.0
	flakes.gravity = Vector3.ZERO
	flakes.initial_velocity_min = 1.5
	flakes.initial_velocity_max = 2.5
	var quad := QuadMesh.new()
	quad.size = Vector2(0.035, 0.035)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_color = Color(1.0, 1.0, 1.0, 0.8)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	quad.material = mat
	flakes.mesh = quad
	return flakes
