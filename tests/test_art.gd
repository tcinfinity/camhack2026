extends "res://tests/TestCase.gd"
## Mk IV-ready models (CB-001 §2): shapes, materials and the parts Run relies on.


func test_rounded_box_stays_inside_its_size_with_unit_normals() -> void:
	var size := Vector3(1.75, 0.6, 2.3)
	var mesh := ArtKit.rounded_box(size, 0.14)
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var half := size * 0.5 + Vector3.ONE * 0.0001
	var ok := true
	for i in verts.size():
		ok = ok and absf(verts[i].x) <= half.x and absf(verts[i].y) <= half.y \
			and absf(verts[i].z) <= half.z and absf(normals[i].length() - 1.0) < 0.001
	check(ok, "inside the box, unit normals")
	check(ArtKit.rounded_box(size, 0.14) == mesh, "cached")


func test_rover_parts_exist_on_instantiate_for_the_ghost() -> void:
	# Run's predictor ghost restyles the direct MeshInstance3D children right after
	# instantiate(), before the rover enters the tree.
	var rover: Node3D = load("res://art/rover.tscn").instantiate()
	var meshes := 0
	var rimmed := false
	for child in rover.get_children():
		if child is MeshInstance3D:
			meshes += 1
			var mat := (child as MeshInstance3D).material_override as StandardMaterial3D
			rimmed = rimmed or (mat != null and mat.rim_enabled)
	check(meshes >= 13, "chassis, deck, mast, head, tail light and six wheels (%d)" % meshes)
	check(rimmed, "the body has a rim light")
	rover.free()


func test_crystals_keep_their_colour_under_the_grade() -> void:
	check(ArtKit.CRYSTAL_GLOW <= 1.5, "modest emission so ACES keeps them cyan")
	check(ArtKit.CRYSTAL.b > ArtKit.CRYSTAL.r * 2.0, "a cyan, not a white")
