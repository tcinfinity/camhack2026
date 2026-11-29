extends "res://tests/TestCase.gd"
## The Earth-launch rocket is solid: nothing can be seen through from any side.


func test_a_lathed_shell_faces_outwards() -> void:
	var mesh := EarthFx.lathe(PackedVector2Array([Vector2(2.0, 0.0), Vector2(2.0, 1.0),
		Vector2(1.0, 2.0), Vector2(0.03, 2.5)]), 16)
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var inward := 0
	for i in range(0, index.size(), 3):
		var a := verts[index[i]]
		# Godot's front faces are clockwise: this cross points out of the front.
		var front := (verts[index[i + 2]] - a).cross(verts[index[i + 1]] - a)
		if front.length() > 0.0001 and front.dot(normals[index[i]]) < 0.0:
			inward += 1
	check_eq(inward, 0, "triangles facing into the shell")
