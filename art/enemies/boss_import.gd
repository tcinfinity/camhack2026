@tool
extends EditorScenePostImport
## Turns vertex colour on for every boss material that has it in the mesh:
## Godot's glTF import leaves MartianSkin white without this.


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
	if material is BaseMaterial3D and arrays[Mesh.ARRAY_COLOR] != null:
		(material as BaseMaterial3D).vertex_color_use_as_albedo = true
