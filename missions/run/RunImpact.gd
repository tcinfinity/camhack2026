class_name RunImpact
extends Node3D
## CB-005: something heavy lands. A flash, a dust blast rolling outward, thrown
## rock, and a crater that stays until the road is freed. Visual only; the
## camera shake and the dust in the air are RunShock.

const DUST := Color(0.6, 0.34, 0.22, 0.5)
const SCORCH := Color(0.09, 0.05, 0.04, 0.85)
const RIM := Color(0.36, 0.17, 0.1)
const FLASH := Color(1.0, 0.85, 0.55)
const FLASH_S := 0.3
const RADIUS := 1.6

## The crater's size across and along the road (a big one is wider; the flash,
## dust and thrown rock are not, so nothing huge lands in the lens).
var footprint := Vector2.ONE

var _age := 0.0
var _flash: MeshInstance3D
var _light: OmniLight3D


func _ready() -> void:
	_make_crater()
	var dust := _burst(80, 1.8, _puff())
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	dust.emission_sphere_radius = 0.8
	dust.direction = Vector3(1.0, 0.0, 0.0)   # flatness 1: rolls out along the ground
	dust.spread = 180.0
	dust.flatness = 1.0
	dust.initial_velocity_min = 7.0
	dust.initial_velocity_max = 17.0
	dust.damping_min = 7.0
	dust.damping_max = 10.0
	dust.gravity = Vector3(0.0, 0.9, 0.0)
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.3))
	grow.add_point(Vector2(1.0, 1.0))
	dust.scale_amount_curve = grow
	dust.scale_amount_min = 1.0
	dust.scale_amount_max = 2.2
	var chunk := BoxMesh.new()
	chunk.size = Vector3(0.18, 0.14, 0.16)
	chunk.material = _solid(RIM.darkened(0.3))
	var debris := _burst(30, 1.3, chunk)
	debris.direction = Vector3.UP
	debris.spread = 50.0
	debris.initial_velocity_min = 4.0
	debris.initial_velocity_max = 9.0
	debris.gravity = Vector3(0.0, -16.0, 0.0)
	debris.scale_amount_min = 0.5
	debris.scale_amount_max = 1.4
	_make_flash()


func _process(delta: float) -> void:
	_age += delta
	if _flash == null:
		return
	var left := 1.0 - _age / FLASH_S
	if left <= 0.0:
		_flash.queue_free()
		_light.queue_free()
		_flash = null
		return
	_flash.scale = Vector3.ONE * lerpf(1.5, 1.0, left)
	(_flash.material_override as StandardMaterial3D).albedo_color.a = 0.8 * left
	_light.light_energy = 2.5 * left


func _make_crater() -> void:
	var floor_mesh := CylinderMesh.new()
	floor_mesh.top_radius = RADIUS
	floor_mesh.bottom_radius = RADIUS
	floor_mesh.height = 0.02
	floor_mesh.rings = 0
	var floor_mat := _solid(SCORCH)
	floor_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var scorch := RunImpactWarning._piece(floor_mesh, floor_mat, 0.02)
	scorch.scale = Vector3(footprint.x, 1.0, footprint.y)
	add_child(scorch)
	var rim := TorusMesh.new()
	rim.inner_radius = RADIUS - 0.25
	rim.outer_radius = RADIUS + 0.45
	rim.rings = 14
	rim.ring_segments = 5
	var ridge := RunImpactWarning._piece(rim, _solid(RIM), 0.0)
	ridge.scale = Vector3(footprint.x, 0.45, footprint.y)
	add_child(ridge)


func _make_flash() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(3.0, 3.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.disable_fog = true
	mat.albedo_color = FLASH
	mat.albedo_texture = RunAtmosphere.soft_dot()
	_flash = RunImpactWarning._piece(quad, mat, 1.2)
	add_child(_flash)
	_light = OmniLight3D.new()
	_light.light_color = FLASH
	_light.omni_range = 10.0
	_light.position.y = 2.0
	add_child(_light)


func _puff() -> QuadMesh:
	var quad := QuadMesh.new()
	quad.size = Vector2(1.4, 1.4)
	quad.material = RunAtmosphere.soft_material(DUST, false)
	return quad


## A one-off burst of particles that stay in the world.
func _burst(amount: int, lifetime: float, mesh: Mesh) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = lifetime
	p.one_shot = true
	p.explosiveness = 0.95
	p.local_coords = false
	p.mesh = mesh
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.5, Color(1, 1, 1, 0.8))
	p.color_ramp = fade
	p.position.y = 0.3
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.emitting = true
	add_child(p)
	return p


static func _solid(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 1.0
	return mat
