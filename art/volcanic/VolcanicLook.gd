class_name VolcanicLook
extends RefCounted
## The volcanic look (CB-005): black basalt, flowing lava, a red-lit ash sky.
## Presets "cinder" (the site) and "hell" (the final boss) are in
## levels/sites/cinder_fields/site.json.

const DATA := "res://levels/sites/cinder_fields/site.json"
const GROUND := preload("res://art/volcanic/basalt_ground.gdshader")
const LAVA := preload("res://art/volcanic/lava.gdshader")
const SKY := preload("res://art/volcanic/ash_sky.gdshader")


static func colour(hex: String) -> Color:
	return Color.from_string(hex, Color.MAGENTA)


static func preset(name: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(DATA))["presets"].get(name, {})


## The material for RunRoad meshes (or any ground mesh with vertex colours).
static func ground_material(name := "cinder") -> ShaderMaterial:
	var p := preset(name)
	var mat := ShaderMaterial.new()
	mat.shader = GROUND
	mat.set_shader_parameter("road", colour(p["ground"]["road"]))
	mat.set_shader_parameter("ground_dark", colour(p["ground"]["dark"]))
	mat.set_shader_parameter("ground_light", colour(p["ground"]["light"]))
	mat.set_shader_parameter("hot", colour(p["lava"]["hot"]))
	mat.set_shader_parameter("warm", colour(p["lava"]["warm"]))
	mat.set_shader_parameter("crack_amount", float(p["crack_amount"]))
	return mat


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
	return mat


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
	e.volumetric_fog_density = MarsEnvironment.RIG_VOLUMETRIC_DENSITY * 0.5
	e.ambient_light_color = colour(p["ambient"])
	e.ambient_light_energy = float(p["ambient_energy"])
	env.sun.light_color = colour(p["sun"])
	env.sun.light_energy = float(p["sun_energy"])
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
