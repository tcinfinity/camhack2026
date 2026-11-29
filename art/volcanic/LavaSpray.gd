class_name LavaSpray
extends RefCounted
## Thrown lava: streaked drops on ballistic arcs that cool as they fly, and the
## dark smoke a bomb drags.

const GRAVITY := Vector3(0.0, -12.0, 0.0)

static var _drop_ramp: Gradient


## Drops `size` metres thick, drawn out along their own velocity.
static func drops(amount: int, lifetime: float, speed_min: float, speed_max: float,
		spread: float, size: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = lifetime
	p.local_coords = false
	p.direction = Vector3.UP
	p.spread = spread
	p.gravity = GRAVITY
	p.initial_velocity_min = speed_min
	p.initial_velocity_max = speed_max
	p.particle_flag_align_y = true
	p.scale_amount_min = 0.45
	p.scale_amount_max = 1.3
	var drop := SphereMesh.new()
	drop.radius = size * 0.5
	drop.height = size * 3.6
	drop.radial_segments = 6
	drop.rings = 3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(1.9, 1.9, 1.9)   # HDR, so the glow picks it up
	drop.material = mat
	p.mesh = drop
	if _drop_ramp == null:
		_drop_ramp = Gradient.new()
		_drop_ramp.offsets = PackedFloat32Array([0.0, 0.35, 0.75, 1.0])
		_drop_ramp.colors = PackedColorArray([Color("ffd96a"), Color("ff7a1c"),
			Color("b8260a"), Color("3a0b05")])
	p.color_ramp = _drop_ramp
	return p


## A burst where something lands; play it with restart().
static func splash(size: float) -> CPUParticles3D:
	var p := drops(46, 0.9, 2.5 * size, 7.5 * size, 72.0, 0.11 * size)
	p.one_shot = true
	p.explosiveness = 0.95
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.3 * size
	return p


## Smoke left hanging behind a flying bomb.
static func smoke(size: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 36
	p.lifetime = 1.2
	p.local_coords = false
	p.gravity = Vector3(0.0, 0.8, 0.0)
	p.spread = 180.0
	p.initial_velocity_max = 0.5
	p.angle_max = 360.0
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.4))
	grow.add_point(Vector2(1.0, 1.5))
	p.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
	fade.colors = PackedColorArray([Color(1.0, 0.4, 0.08, 0.85), Color(0.2, 0.08, 0.06, 0.6),
		Color(0.1, 0.07, 0.07, 0.0)])
	p.color_ramp = fade
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	quad.material = VolcanicCone.puff_material()
	p.mesh = quad
	return p
