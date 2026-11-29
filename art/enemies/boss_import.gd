@tool
extends EditorScenePostImport
## Fixes the boss materials on import. Godot leaves MartianSkin white unless
## vertex colour is turned on, and the sculpt's colours are sRGB values. The
## eyes and glow strips are toned down so they stay red instead of blooming white.

const GLOW_SCALE := 0.3


func _post_import(scene: Node) -> Object:
	for node in scene.find_children("*", "ImporterMeshInstance3D", true, false):
		_colour((node as ImporterMeshInstance3D).mesh)
	for node in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh := (node as MeshInstance3D).mesh
		for i in mesh.get_surface_count():
			_use_vertex_colour(mesh.surface_get_material(i), mesh.surface_get_arrays(i))
	return scene


func _colour(mesh: ImporterMesh) -> void:
	for i in mesh.get_surface_count():
		_use_vertex_colour(mesh.get_surface_material(i), mesh.get_surface_arrays(i))


func _use_vertex_colour(material: Material, arrays: Array) -> void:
	var m := material as BaseMaterial3D
	if m == null:
		return
	if arrays[Mesh.ARRAY_COLOR] != null:
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
	elif m.emission_enabled and not m.has_meta("toned"):
		m.emission_energy_multiplier *= GLOW_SCALE
		m.set_meta("toned", true)  # surfaces can share a material
