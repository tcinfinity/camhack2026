class_name LanderEngines
extends Node3D
## What the nose camera sees of its own craft: four descent engines in the
## corners of the picture, each with a layered shader plume that grows with the
## throttle, a glow at the throat and exhaust smoke; near the ground, dust
## curls up round the corners where the legs are. The node sits on the camera,
## -y pointing down the view. Owner: E.
##
## Graphics quality: on High and Ultra the flames light their own bells and
## struts (one light between the four engines; brighter on Ultra).

const SHADER := preload("res://missions/landing/descent_plume.gdshader")
# Just inside the corners of the picture (camera 74 deg tall, 16:9).
const NOZZLES: Array[Vector3] = [Vector3(-1.75, -1.4, -0.88), Vector3(1.75, -1.4, -0.88),
	Vector3(-1.75, -1.4, 0.88), Vector3(1.75, -1.4, 0.88)]
## Core, flame, haze: radius and length at the nozzle, colours, how solid.
const LAYERS: Array[Dictionary] = [
	{"r": 0.045, "len": 0.75, "hot": Color(1.0, 0.98, 0.92), "cool": Color(1.0, 0.78, 0.35), "cover": 0.4,
		"power": 1.3},
	{"r": 0.09, "len": 1.45, "hot": Color(1.0, 0.82, 0.4), "cool": Color(0.95, 0.28, 0.04), "cover": 0.75,
		"power": 0.95},
	{"r": 0.17, "len": 2.1, "hot": Color(1.0, 0.55, 0.2), "cool": Color(0.55, 0.2, 0.1), "cover": 0.5,
		"power": 0.4},
]

var plume_length := 0.0   # the flame layer now, metres (0 = engines off)

var _plumes: Array[Node3D] = []
var _materials: Array[ShaderMaterial] = []
var _glows: Array[MeshInstance3D] = []
var _smoke: Array[GPUParticles3D] = []
var _dust: Array[GPUParticles3D] = []
var _noise := FastNoiseLite.new()
var _clock := 0.0
var _light := OmniLight3D.new()


func _init() -> void:
	_noise.seed = 19
	_noise.frequency = 1.0
	var metal := ArtKit.material(Color("8d8a92"), 0.35, 0.7)
	var dark := ArtKit.material(Color("4a474e"), 0.5, 0.6)
	var bell := EarthFx.lathe(PackedVector2Array([Vector2(0.075, 0.16), Vector2(0.06, 0.08),
		Vector2(0.085, 0.0), Vector2(0.125, -0.09), Vector2(0.15, -0.18)]), 48)
	var double_sided := metal.duplicate() as StandardMaterial3D
	double_sided.cull_mode = BaseMaterial3D.CULL_DISABLED
	var lip := TorusMesh.new()
	lip.inner_radius = 0.14
	lip.outer_radius = 0.165
	lip.rings = 48
	for at in NOZZLES:
		add_child(ArtKit.part(bell, double_sided, at))
		add_child(ArtKit.part(lip, dark, at + Vector3(0.0, -0.18, 0.0)))
		add_child(ArtKit.part(ArtKit.sphere(0.11, 0.2, 32), dark, at + Vector3(0.0, 0.2, 0.0)))
		var out := Vector3(signf(at.x), 0.0, signf(at.z) * 0.55).normalized()
		var strut := ArtKit.part(ArtKit.cylinder(0.035, 1.1, 24), metal, at + out * 0.5 + Vector3(0.0, 0.16, 0.0))
		strut.quaternion = Quaternion(Vector3.UP, out)
		add_child(strut)
		_build_plume(at + Vector3(0.0, -0.18, 0.0))
		_build_clouds(at, out)
	_light.light_color = Color("ffa050")
	_light.omni_range = 3.2
	_light.omni_attenuation = 1.2
	_light.position = Vector3(0.0, -1.75, 0.0)
	add_child(_light)
	update(0.0, false, 0.0, 0.0)


## level = throttle 0..1, near = how close the ground is (0 high .. 1 touching).
func update(level: float, burning: bool, near: float, dt: float) -> void:
	_clock += dt
	var flicker := 1.0 + 0.16 * _noise.get_noise_1d(_clock * 23.0) + 0.1 * _noise.get_noise_1d(_clock * 61.0)
	var thrust := level if burning else 0.0
	var lit := thrust > 0.01
	var stretch := (0.25 + 1.15 * thrust) * flicker
	plume_length = float(LAYERS[1]["len"]) * stretch if lit else 0.0
	for p in _plumes:
		p.visible = lit
		p.scale = Vector3(0.75 + 0.45 * thrust, stretch, 0.75 + 0.45 * thrust)
	for i in _materials.size():
		var layer := LAYERS[i % LAYERS.size()]
		_materials[i].set_shader_parameter("power", float(layer["power"]) * (0.55 + 0.6 * thrust) * flicker)
		_materials[i].set_shader_parameter("clock", _clock + i * 0.37)
	var q := GraphicsSettings.level()
	_light.visible = lit and q >= GraphicsSettings.HIGH
	_light.light_energy = thrust * flicker * (5.0 if q == GraphicsSettings.ULTRA else 3.0)
	for g in _glows:
		g.visible = lit
		g.scale = Vector3.ONE * (0.5 + thrust) * flicker
	for p in _smoke:
		p.emitting = lit
		p.amount_ratio = clampf(0.3 + thrust, 0.05, 1.0)
	for p in _dust:
		p.emitting = lit and near > 0.05
		p.amount_ratio = clampf(near * (0.4 + thrust), 0.05, 1.0)


## True while dust is curling up round the legs.
func is_dusty() -> bool:
	return _dust[0].emitting


func _build_plume(at: Vector3) -> void:
	var root := Node3D.new()
	root.position = at
	add_child(root)
	_plumes.append(root)
	for layer in LAYERS:
		var r: float = layer["r"]
		var length: float = layer["len"]
		var profile := PackedVector2Array()
		for i in 25:
			var s := i / 24.0
			var swell := 1.0 + 0.9 * sin(PI * minf(s * 1.3, 1.0))
			profile.append(Vector2(maxf(r * swell * (1.0 - s * s), 0.004), -length * s))
		var mesh := MeshInstance3D.new()
		mesh.mesh = EarthFx.lathe(profile, 48)
		var mat := ShaderMaterial.new()
		mat.shader = SHADER
		mat.set_shader_parameter("noise", EarthFx.noise_texture(5, 0.05))
		for key: String in ["hot", "cool", "cover"]:
			mat.set_shader_parameter(key, layer[key])
		mesh.material_override = mat
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mesh)
		_materials.append(mat)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.36
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	glow.billboard_keep_scale = true
	glow.albedo_texture = EarthFx.puff_texture()
	glow.albedo_color = Color(1.8, 1.0, 0.45, 0.7)
	glow.disable_fog = true
	var flare := ArtKit.part(quad, glow, at)
	add_child(flare)
	_glows.append(flare)


## The smoke off one engine and the dust that curls up beside it.
func _build_clouds(at: Vector3, out: Vector3) -> void:
	var smoke := EarthFx.particles({"amount": 46, "life": 1.1, "direction": Vector3(out.x, -0.5, out.z),
		"spread": 32.0, "speed": Vector2(0.5, 1.2), "size": 0.42, "grow": Vector2(0.4, 2.0), "local": true,
		"turbulence": 0.5,
		"colors": [Color(0.75, 0.62, 0.55, 0.0), Color(0.62, 0.5, 0.45, 0.34), Color(0.55, 0.45, 0.42, 0.0)],
		"offsets": [0.0, 0.25, 1.0]})
	smoke.position = at + Vector3(0.0, -0.5, 0.0)
	add_child(smoke)
	_smoke.append(smoke)
	# Billows up from below, towards the camera, and rolls inwards.
	var dust := EarthFx.particles({"amount": 60, "life": 1.5, "direction": Vector3(-out.x * 0.25, 1.0, -out.z * 0.25),
		"spread": 38.0, "speed": Vector2(0.6, 1.5), "gravity": Vector3(out.x * 0.5, -0.2, out.z * 0.5),
		"size": 0.85, "grow": Vector2(0.5, 1.9), "local": true, "turbulence": 0.9, "box": Vector3(0.25, 0.1, 0.25),
		"colors": [Color(0.86, 0.55, 0.36, 0.0), Color(0.82, 0.52, 0.34, 0.55), Color(0.78, 0.52, 0.38, 0.0)],
		"offsets": [0.0, 0.3, 1.0]})
	dust.position = at + Vector3(out.x * 0.25, -1.3, out.z * 0.25)
	add_child(dust)
	_dust.append(dust)
