class_name WreckActor
extends Node3D
## The pursuer after the last missile (CB-004 §3): its model thrown on its side,
## in a scorch of broken rock, embers and smoke. Seeded, so it always lies the
## same way.

const Rocks := preload("res://cutscenes/sets/MarsRocks.gd")
const SCORCH := Color("1b1210")
const EMBER := Color("ff7a33")
const SMOKE := Color(0.13, 0.09, 0.08, 0.19)
const PUFFS := 110
const PURSUER_M := 2.4         # CB-004: the boss model's height
const RISE_S := 6.0


func _init(model := "", height := EchoActor.HEIGHT, turn := 0.0) -> void:
	var body := MartianModel.make(model, height, turn)
	body.rotation = Vector3(0.12, 0.5, PI * 0.47)  # on its side
	body.position = Vector3(1.4, 0.55, 0.0)
	if body is EchoActor:
		body.scale = Vector3.ONE * 1.25  # bulked up to read as the pursuer
		body.set_gesture(0.7)
	else:
		body.scale = Vector3.ONE * (PURSUER_M / EchoActor.HEIGHT)
	add_child(body)
	add_child(_scorch())
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var rock := ArtKit.material(SCORCH.lightened(0.12), 1.0)
	var hot := ArtKit.material(EMBER, 0.6, 0.0, 3.0)
	for i in 44:
		var size := rng.randf_range(0.07, 0.26)
		if i % 4 == 0:
			size *= 0.3
		var at := Vector3(rng.randfn(0.0, 1.3), size * 0.3, rng.randfn(0.0, 1.1))
		var piece := ArtKit.part(Rocks.mesh(i), hot if i % 4 == 0 else rock, at)
		piece.scale = Vector3.ONE * size
		piece.rotation = Vector3(rng.randf(), rng.randf() * TAU, rng.randf())
		add_child(piece)
	var glow := OmniLight3D.new()
	glow.light_color = EMBER
	glow.light_energy = 2.0
	glow.omni_range = 5.0
	glow.position = Vector3(0.3, 0.8, 0.4)
	add_child(glow)
	add_child(_smoke())


## Burnt ground: dark in the middle, fading out into the dirt.
static func _scorch() -> MeshInstance3D:
	var plane := PlaneMesh.new()
	plane.size = Vector2(7.5, 6.5)
	var mat := ArtKit.material(Color(SCORCH, 0.95), 1.0)
	mat.albedo_texture = RunAtmosphere.soft_dot()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return ArtKit.part(plane, mat, Vector3(0.0, 0.1, 0.0))


## A column of many faint soft puffs, swelling and leaning on the wind.
static func _smoke() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "Smoke"
	p.amount = PUFFS
	p.lifetime = RISE_S
	p.preprocess = RISE_S
	p.use_fixed_seed = true
	p.local_coords = false
	p.position = Vector3(0.3, 0.6, 0.0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.5
	p.direction = Vector3(0.25, 1.0, 0.0)
	p.spread = 18.0
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 1.1
	p.gravity = Vector3(0.12, 0.0, 0.03)
	p.angle_max = 360.0
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.3
	var grow := Curve.new()
	grow.max_value = 2.5
	grow.add_point(Vector2(0.0, 0.35))
	grow.add_point(Vector2(1.0, 2.2))
	p.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.15, Color.WHITE)
	fade.add_point(0.45, Color(1, 1, 1, 0.6))
	p.color_ramp = fade
	var quad := QuadMesh.new()
	quad.size = Vector2(1.3, 1.3)
	var mat := RunAtmosphere.soft_material(SMOKE)
	mat.proximity_fade_enabled = true
	mat.proximity_fade_distance = 0.5
	quad.material = mat
	p.mesh = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p
