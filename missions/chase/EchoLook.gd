extends RefCounted
## How the chase lights an Echo: the real one gets a warm rim and hotter eyes,
## a projected copy is a see-through, glitching version of the same model. On a
## camera too poor to tell (Mk I) a copy looks like the real one (CB-003 §6.2).

const Ghost := preload("res://bosses/Ghost.gd")
const RIM := preload("res://missions/chase/echo_rim.gdshader")
const COPY := preload("res://missions/chase/echo_copy.gdshader")
const EYE_BOOST := 3.0        # times the model's own emission: it blooms
const STATE := "echo_look"    # meta: 0 real, else the copy's strength

## Materials are shared between Echoes and kept: [kind, own, strength] -> Material.
static var _made := {}


static func real(echo: Node) -> void:
	for mesh in _meshes(echo):
		if mesh.get_meta(STATE, -1.0) == 0.0:
			continue
		mesh.set_meta(STATE, 0.0)
		mesh.material_overlay = _rim()
		for i in mesh.mesh.get_surface_count():
			var own := mesh.mesh.surface_get_material(i) as BaseMaterial3D
			mesh.set_surface_override_material(i,
					_hot(own) if own != null and own.emission_enabled else null)


## Cheap to call again with the same tier.
static func copy(echo: Node, camera_tier: int) -> void:
	var amount := Ghost.strength(camera_tier)
	if amount <= 0.0:
		real(echo)
		return
	for mesh in _meshes(echo):
		if mesh.get_meta(STATE, -1.0) == amount:
			continue
		mesh.set_meta(STATE, amount)
		mesh.material_overlay = null
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in mesh.mesh.get_surface_count():
			var own := mesh.mesh.surface_get_material(i) as BaseMaterial3D
			mesh.set_surface_override_material(i, _see_through(own, amount))


static func _rim() -> Material:
	if not _made.has("rim"):
		var mat := ShaderMaterial.new()
		mat.shader = RIM
		_made["rim"] = mat
	return _made["rim"]


static func _hot(own: BaseMaterial3D) -> Material:
	var key := ["hot", own]
	if not _made.has(key):
		var mat: BaseMaterial3D = own.duplicate()
		mat.emission_energy_multiplier *= EYE_BOOST
		_made[key] = mat
	return _made[key]


static func _see_through(own: BaseMaterial3D, amount: float) -> Material:
	var key := ["copy", own, amount]
	if not _made.has(key):
		var mat := ShaderMaterial.new()
		mat.shader = COPY
		mat.set_shader_parameter("strength", amount)
		if own != null:
			mat.set_shader_parameter("albedo", own.albedo_color)
			mat.set_shader_parameter("vertex_colour", own.vertex_color_use_as_albedo)
		_made[key] = mat
	return _made[key]


static func _meshes(echo: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for mesh: MeshInstance3D in echo.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh != null:
			out.append(mesh)
	return out
