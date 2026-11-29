extends RefCounted
## Mk I artefacts on a fake (CB-003 §6.2), on any model, imported or built in
## code: wobbling vertices, few colours, torn lines. How strongly they show
## depends on the player's camera; on Mk I everything looks like that, so a copy
## cannot be told from the real one. Owner: WS-7.

const SHADER := preload("res://bosses/mk1_ghost.gdshader")
const META := "ghost_originals"


## 0..1 on camera tier 1-4.
static func strength(camera_tier: int) -> float:
	return [0.0, 0.6, 1.0, 1.0][clampi(camera_tier, 1, 4) - 1]


## Gives `node` and its children the look for `camera_tier`, or their own
## materials back when that is none. Cheap to call again with the same tier.
static func apply(node: Node, camera_tier: int) -> void:
	var amount := strength(camera_tier)
	for mi in _meshes(node):
		if mi.has_meta(META) and amount > 0.0:
			_set_strength(mi, amount)
		elif amount > 0.0:
			_cover(mi, amount)
		elif mi.has_meta(META):
			_restore(mi)


static func is_applied(node: Node) -> bool:
	return _meshes(node).any(func(mi: MeshInstance3D) -> bool: return mi.has_meta(META))


static func _meshes(node: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		out.append(node)
	for child in node.get_children():
		out.append_array(_meshes(child))
	return out


## An override covers every surface; otherwise each surface is covered on its own.
static func _cover(mi: MeshInstance3D, amount: float) -> void:
	if mi.material_override != null:
		mi.set_meta(META, {"override": mi.material_override})
		mi.material_override = _ghost(mi.material_override, amount)
		return
	var own: Array = []
	for i in mi.mesh.get_surface_count():
		own.append(mi.get_surface_override_material(i))
		mi.set_surface_override_material(i, _ghost(mi.get_active_material(i), amount))
	mi.set_meta(META, {"surfaces": own})


static func _restore(mi: MeshInstance3D) -> void:
	var own: Dictionary = mi.get_meta(META)
	if own.has("override"):
		mi.material_override = own["override"]
	else:
		for i: int in own["surfaces"].size():
			mi.set_surface_override_material(i, own["surfaces"][i])
	mi.remove_meta(META)


static func _set_strength(mi: MeshInstance3D, amount: float) -> void:
	if mi.material_override != null:
		(mi.material_override as ShaderMaterial).set_shader_parameter("strength", amount)
		return
	for i in mi.mesh.get_surface_count():
		(mi.get_surface_override_material(i) as ShaderMaterial).set_shader_parameter("strength", amount)


static func _ghost(original: Material, amount: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	var base := original as BaseMaterial3D
	mat.set_shader_parameter("albedo", Color.WHITE if base == null else base.albedo_color)
	if base != null and base.albedo_texture != null:
		mat.set_shader_parameter("albedo_texture", base.albedo_texture)
	mat.set_shader_parameter("strength", amount)
	return mat
