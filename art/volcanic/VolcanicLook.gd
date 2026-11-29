class_name VolcanicLook
extends RefCounted
## The volcanic look (CB-005): black basalt, flowing lava, a red-lit ash sky.
## Presets "cinder" (the site) and "hell" (the final boss) are in
## levels/sites/cinder_fields/site.json.
##
## Graphics quality (GraphicsSettings, lit tiers): the lava's own look is
## LavaFX's. On top of MarsEnvironment's rig the glow grows with the quality
## (more intensity and bloom, a mid-size halo from High, a lower threshold on
## Ultra) so the lava blooms against the basalt; the ash haze stays light (a
## clear view of the volcanoes), with a faint red under-glow from the lava in
## the volumetric haze on Ultra. All values are set, never scaled, so every
## re-apply on GameState.camera_tier_changed gives the same picture.

const DATA := "res://levels/sites/cinder_fields/site.json"
const GROUND := preload("res://art/volcanic/basalt_ground.gdshader")
const LAVA := preload("res://art/volcanic/lava.gdshader")
const SKY := preload("res://art/volcanic/ash_sky.gdshader")

## Per quality on the lit tiers: glow intensity (times the camera tier's),
## bloom, HDR threshold and the glow level-4 halo round the lava.
const GLOW: Array[float] = [1.15, 1.25, 1.35, 1.5]
const BLOOM: Array[float] = [0.0, 0.03, 0.05, 0.1]
const GLOW_THRESHOLD: Array[float] = [1.1, 1.05, 1.0, 0.85]
const GLOW_MID: Array[float] = [0.0, 0.0, 0.5, 0.8]
## Mk I's flat rig (Low): a little more glow round the lava.
const FLAT_GLOW := 0.85
## Volumetric ash haze density (times the rig's), per quality: light, never a wall.
const ASH_HAZE: Array[float] = [0.0, 0.2, 0.25, 0.35]
## Ultra: the haze glows faintly red with the lava below it.
const ULTRA_HAZE_GLOW := Color(0.5, 0.11, 0.03)
const ULTRA_HAZE_GLOW_ENERGY := 0.03


static func colour(hex: String) -> Color:
	return Color.from_string(hex, Color.MAGENTA)


static func preset(name: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(DATA))["presets"].get(name, {})


## The material for RunRoad meshes (or any ground mesh with vertex colours).
## `rivers`: the ground has VolcanicScenery's lava rivers beside it, so their
## banks glow.
static func ground_material(name := "cinder", rivers := true) -> ShaderMaterial:
	var p := preset(name)
	var mat := ShaderMaterial.new()
	mat.shader = GROUND
	mat.set_shader_parameter("road", colour(p["ground"]["road"]))
	mat.set_shader_parameter("ground_dark", colour(p["ground"]["dark"]))
	mat.set_shader_parameter("ground_light", colour(p["ground"]["light"]))
	mat.set_shader_parameter("hot", colour(p["lava"]["hot"]))
	mat.set_shader_parameter("warm", colour(p["lava"]["warm"]))
	mat.set_shader_parameter("crack_amount", float(p["crack_amount"]))
	mat.set_shader_parameter("river_base", float(p["river_x_m"]))
	mat.set_shader_parameter("river_width", float(p["river_width_m"]))
	mat.set_shader_parameter("river_glow", 1.0 if rivers else 0.0)
	mat.set_shader_parameter("natural", name == "hell")
	return LavaFX.track(mat)


## Flowing lava `width_m` across. The mesh needs UV.x 0..1 across and UV.y in
## metres along the flow.
static func lava_material(name := "cinder", width_m := 3.4, speed := 1.1) -> ShaderMaterial:
	var p := preset(name)
	var mat := ShaderMaterial.new()
	mat.shader = LAVA
	for key: String in ["hot", "warm", "crust"]:
		mat.set_shader_parameter(key, colour(p["lava"][key]))
	mat.set_shader_parameter("width_m", width_m)
	mat.set_shader_parameter("speed", speed)
	mat.set_shader_parameter("natural", name == "hell")
	return LavaFX.track(mat)


## Turns a MarsEnvironment into the ash sky, and again after a camera change.
static func dress(env: MarsEnvironment, name := "cinder") -> void:
	_recolour(env, name)
	var again := func(_tier: int) -> void: _recolour(env, name)
	GameState.camera_tier_changed.connect(again)
	env.tree_exiting.connect(func() -> void: GameState.camera_tier_changed.disconnect(again))


static func _recolour(env: MarsEnvironment, name: String) -> void:
	var p := preset(name)
	var fog := colour(p["fog"]["colour"])
	var horizon := colour(p["sky"]["horizon"])
	var e := env.environment
	env.set_visibility(float(p["fog"]["begin"]), float(p["fog"]["end"]))
	e.fog_light_color = fog
	e.volumetric_fog_albedo = fog
	e.ambient_light_color = colour(p["ambient"])
	e.ambient_light_energy = float(p["ambient_energy"])
	env.sun.light_color = colour(p["sun"])
	env.sun.light_energy = float(p["sun_energy"])
	_glow(env)
	var sky := e.sky.sky_material
	if sky is ShaderMaterial:
		sky.shader = SKY
		sky.set_shader_parameter("zenith", colour(p["sky"]["top"]))
		sky.set_shader_parameter("horizon", horizon)
		sky.set_shader_parameter("ground", fog)
		sky.set_shader_parameter("glow", colour(p["sky"]["glow"]))
	elif sky is ProceduralSkyMaterial:   # Mk I
		var flat: ProceduralSkyMaterial = sky
		flat.sky_top_color = colour(p["sky"]["top"])
		flat.sky_horizon_color = horizon
		flat.ground_horizon_color = fog
		flat.ground_bottom_color = fog


## The glow and haze for the graphics quality (see the class notes).
static func _glow(env: MarsEnvironment) -> void:
	var e := env.environment
	var q := GraphicsSettings.level()
	var tier: Dictionary = Tuning.CAMERA_TIERS[clampi(env.tier, 1, Tuning.CAMERA_TIERS.size()) - 1]
	var lit := env.tier >= 2
	e.volumetric_fog_density = MarsEnvironment.RIG_VOLUMETRIC_DENSITY * ASH_HAZE[q]
	e.volumetric_fog_emission = ULTRA_HAZE_GLOW if lit and q == GraphicsSettings.ULTRA else Color.BLACK
	e.volumetric_fog_emission_energy = ULTRA_HAZE_GLOW_ENERGY if lit and q == GraphicsSettings.ULTRA else 1.0
	if not lit:
		e.glow_intensity = FLAT_GLOW
		e.set_glow_level(3, 0.0)
		return
	e.glow_intensity = float(tier.get("glow", 1.0)) * GLOW[q]
	e.glow_bloom = BLOOM[q]
	e.glow_hdr_threshold = GLOW_THRESHOLD[q]
	e.set_glow_level(3, GLOW_MID[q])
