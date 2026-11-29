class_name EntryPlasma
extends Node3D
## Re-entry heating round a capsule whose heat shield faces -y (radius
## SHIELD_R, apex near y = 1.6): a white-hot layer on the shield, the bow shock
## streaming back past its edges, a long thin wake, ablation sparks, the shield
## glowing and the light it throws on the capsule. set_heat() drives it all.
## Owner: E.

const SHADER := preload("res://missions/landing/entry_plasma.gdshader")
const SHIELD_R := 1.75
## Each layer: profile (radius, height) from the nose back, gain, stream speed.
const LAYERS: Array[Dictionary] = [
	{"gain": 1.5, "stream": 3.4, "profile": [Vector2(0.02, -1.08), Vector2(0.9, -0.98), Vector2(1.55, -0.62),
		Vector2(1.93, -0.1), Vector2(1.98, 0.45), Vector2(1.8, 1.15)]},
	{"gain": 1.0, "stream": 2.2, "profile": [Vector2(0.02, -1.55), Vector2(1.2, -1.4), Vector2(2.05, -0.9),
		Vector2(2.5, -0.1), Vector2(2.45, 1.0), Vector2(2.1, 2.4), Vector2(1.75, 3.8), Vector2(1.5, 5.2)]},
	{"gain": 0.6, "stream": 1.5, "profile": [Vector2(0.02, -1.75), Vector2(1.5, -1.5), Vector2(2.7, -0.6),
		Vector2(2.6, 1.2), Vector2(1.7, 3.6), Vector2(1.1, 6.5), Vector2(0.8, 10.0)]},
]

var heat := 0.0

var _materials: Array[ShaderMaterial] = []
var _sparks: GPUParticles3D
var _embers: GPUParticles3D
var _light := OmniLight3D.new()
var _shield := StandardMaterial3D.new()
var _noise := FastNoiseLite.new()
var _clock := 0.0


func _init() -> void:
	_noise.seed = 5
	_noise.frequency = 1.0
	for layer in LAYERS:
		var mesh := MeshInstance3D.new()
		mesh.mesh = EarthFx.lathe(PackedVector2Array(layer["profile"]), 48)
		var mat := ShaderMaterial.new()
		mat.shader = SHADER
		mat.set_shader_parameter("noise", EarthFx.noise_texture(5, 0.05))
		mat.set_shader_parameter("gain", layer["gain"])
		mat.set_shader_parameter("stream", layer["stream"])
		mesh.material_override = mat
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mesh)
		_materials.append(mat)
	# Bits of the shield burning off: small hard sparks thrown off the rim.
	_sparks = _spray({"amount": 140, "life": 0.55, "spread": 26.0, "speed": Vector2(9.0, 22.0),
		"size": 0.09, "box": Vector3(1.7, 0.1, 1.7),
		"colors": [Color(4.0, 3.2, 1.8, 1.0), Color(3.0, 1.2, 0.2, 0.9), Color(1.0, 0.2, 0.05, 0.0)]})
	_embers = _spray({"amount": 90, "life": 0.8, "spread": 9.0, "speed": Vector2(8.0, 14.0),
		"size": 0.7, "grow": Vector2(0.6, 2.2), "box": Vector3(1.3, 0.1, 1.3),
		"colors": [Color(2.4, 1.0, 0.35, 0.22), Color(1.4, 0.4, 0.12, 0.14), Color(0.4, 0.08, 0.08, 0.0)]})
	_light.light_color = Color(1.0, 0.5, 0.2)
	_light.omni_range = 9.0
	_light.position = Vector3(0.0, -2.2, 0.0)
	add_child(_light)
	_shield.albedo_color = Color("3a2016")
	_shield.roughness = 0.9
	_shield.cull_mode = BaseMaterial3D.CULL_DISABLED
	_shield.emission_enabled = true
	_shield.emission = Color(1.0, 0.36, 0.08)
	set_heat(0.0, 0.0)


## Graphics quality: Ultra's plasma light casts shadows (the capsule's own
## shadow streams back through the glow); the sparks and embers follow
## GraphicsQuality's particle share.
func set_quality(q: int) -> void:
	_light.shadow_enabled = q == GraphicsSettings.ULTRA
	GraphicsQuality.authored(_light, ["shadow_enabled"])


## The material for the capsule's heat shield: it glows with the heat.
func shield_material() -> StandardMaterial3D:
	return _shield


## Heating over the entry (0..1 of its length): up quickly, a long peak, out.
static func profile(p: float) -> float:
	return smoothstep(0.02, 0.3, p) * (1.0 - smoothstep(0.72, 0.97, p))


func set_heat(value: float, dt: float) -> void:
	heat = clampf(value, 0.0, 1.0)
	_clock += dt
	var flicker := 1.0 + 0.22 * _noise.get_noise_1d(_clock * 13.0) + 0.14 * _noise.get_noise_1d(_clock * 41.0)
	for mat in _materials:
		mat.set_shader_parameter("power", heat * flicker)
		mat.set_shader_parameter("clock", _clock)
	for p: GPUParticles3D in [_sparks, _embers]:
		p.emitting = heat > 0.15
		p.amount_ratio = clampf(heat, 0.05, 1.0)
	_light.light_energy = 5.0 * heat * flicker
	_shield.emission_energy_multiplier = 2.4 * heat * flicker


func _spray(opts: Dictionary) -> GPUParticles3D:
	opts["direction"] = Vector3.UP
	opts["glow"] = true
	var p := EarthFx.particles(opts)
	p.position.y = -0.3
	add_child(p)
	return p
