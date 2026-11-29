class_name VolcanoPlume
extends Node3D
## A distant volcano's eruption over its crater: a glow hanging over the
## summit (always, brighter while erupting), and while `erupting` a fountain of
## fire, lava drops thrown high (Medium up) and a towering ash column glowing at
## its base (High up). Everything is beyond the depth fog, so fog-free. Place it
## at the crater with no scale of its own (its particles fly in world space);
## `size` 1 is a crater about 30 m across.

var erupting := false: set = set_erupting
var size := 1.0

var _halo: MeshInstance3D
var _jets: Array[MeshInstance3D] = []
var _drops: CPUParticles3D
var _ash: CPUParticles3D
var _ash_tint: Color


func _init(size_ := 1.0, ash_tint := Color(0.16, 0.11, 0.1)) -> void:
	name = "Plume"
	size = size_
	_ash_tint = ash_tint
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 90.0 * size
	quad.material = LavaFX.halo_material(Color(1.0, 0.4, 0.1, 0.8), 1.0)
	_halo = _part(quad)
	_halo.position.y = 6.0 * size
	for i in 3:
		var jet := QuadMesh.new()
		jet.size = Vector2(9.0 - i * 2.0, 46.0 + i * 16.0) * size
		var mat := LavaFX.halo_material(Color(1.0, 0.62 - i * 0.12, 0.2, 0.9), 1.0 - i * 0.2)
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		jet.material = mat
		var mi := _part(jet)
		mi.position = Vector3((i - 1) * 5.0 * size, jet.size.y * 0.42, 0.0)
		_jets.append(mi)
	_drops = LavaSpray.drops(70, 5.0, 22.0 * sqrt(size), 40.0 * sqrt(size), 16.0, 2.6 * size)
	_drops.name = "Fountain"
	((_drops.mesh as SphereMesh).material as StandardMaterial3D).disable_fog = true
	_drops.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_drops.emission_sphere_radius = 6.0 * size
	_drops.randomness = 0.5
	add_child(_drops)
	_ash = _make_ash()
	add_child(_ash)
	set_erupting(false)


func _enter_tree() -> void:
	if not GameState.camera_tier_changed.is_connected(_on_look):
		GameState.camera_tier_changed.connect(_on_look)
	set_erupting(erupting)


func _exit_tree() -> void:
	if GameState.camera_tier_changed.is_connected(_on_look):
		GameState.camera_tier_changed.disconnect(_on_look)


func set_erupting(on: bool) -> void:
	erupting = on
	if _drops == null:
		return
	for jet in _jets:
		jet.visible = on
	_halo.scale = Vector3.ONE * (1.0 if on else 0.6)
	var drops := on and LavaFX.at_least(GraphicsSettings.MEDIUM)
	_drops.visible = drops
	var ash := LavaFX.at_least(GraphicsSettings.HIGH)
	_ash.visible = ash
	if is_inside_tree():   # world-space particles need a place to start from
		_drops.emitting = drops
		_ash.emitting = ash
	# a quiet volcano still smokes a little; erupting, the column boils up
	_ash.speed_scale = 1.0 if on else 0.45


func _on_look(_tier: int) -> void:
	set_erupting(erupting)


func _part(mesh: Mesh) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _make_ash() -> CPUParticles3D:
	var ash := CPUParticles3D.new()
	ash.name = "AshColumn"
	ash.amount = 36
	ash.lifetime = 16.0
	ash.preprocess = 16.0
	ash.randomness = 0.5
	ash.local_coords = false
	ash.draw_order = CPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	ash.direction = Vector3.UP
	ash.spread = 8.0
	ash.gravity = Vector3(1.6, 0.0, 0.4) * size   # the wind leans the column over
	ash.initial_velocity_min = 9.0 * size
	ash.initial_velocity_max = 13.0 * size
	ash.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	ash.emission_sphere_radius = 8.0 * size
	ash.angle_min = -180.0
	ash.angle_max = 180.0
	ash.scale_amount_min = 0.7
	ash.scale_amount_max = 1.3
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.35))
	grow.add_point(Vector2(1.0, 1.2))
	ash.scale_amount_curve = grow
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.1, 0.3, 1.0])
	ramp.colors = PackedColorArray([Color(1.0, 0.45, 0.12, 0.95), Color(0.45, 0.14, 0.06, 0.92),
		Color(_ash_tint, 0.85), Color(_ash_tint, 0.0)])
	ash.color_ramp = ramp
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 48.0 * size
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://art/volcanic/ash_puff_far.gdshader")
	mat.render_priority = VolcanicCone.UNDER_VEIL
	quad.material = mat
	ash.mesh = quad
	ash.set_meta(GraphicsQuality.MANAGED, true)   # a few big puffs: the count is the look
	return ash
