extends "res://tests/TestCase.gd"
## The volcanic backdrop's volcanoes: real, smooth-shaded cones with gullies,
## not a silhouette on the horizon wall or a few flat facets.


## Each far volcano is its own mesh, rising to about its height, with shared
## (indexed) vertices so its normals are smooth.
func test_the_far_volcanoes_are_gullied_meshes_of_their_own() -> void:
	var far := VolcanicHorizon.new("hell")
	var cones := far.find_children("Volcano*", "MeshInstance3D", false, false)
	check_eq(cones.size(), VolcanicHorizon.VOLCANOES.size(), "one mesh a volcano")
	for i in cones.size():
		var arrays := (cones[i] as MeshInstance3D).mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		check(not (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).is_empty(), "indexed: smooth normals")
		var top := -INF
		var rim: Array[float] = []
		for v in verts:
			top = maxf(top, v.y)
		var want := float(VolcanicHorizon.VOLCANOES[i][1]) * VolcanicHorizon.PEAK
		check(absf(top - want) < want * 0.12, "volcano %d tops out near %.0f m: %.0f" % [i, want, top])
		# gullies: half-way up, the flank is not the same height all round
		var mid := VolcanicHorizon.CONE_SECTORS + 1
		var row := (VolcanicHorizon.CONE_RINGS / 2 + 1) * mid
		for s in VolcanicHorizon.CONE_SECTORS:
			rim.append(verts[row + s].y)
		check(rim.max() - rim.min() > want * 0.05, "volcano %d has gullies" % i)
	far.free()


## The cones beside the road share their vertices too (no faceting).
func test_the_near_cones_are_smooth_and_fine() -> void:
	var cone := VolcanicCone.new(15.0, 20.0, "hell", 3)
	var flank: MeshInstance3D = cone.get_child(0)
	var arrays := flank.mesh.surface_get_arrays(0)
	check(not (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).is_empty(), "indexed")
	check((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() >= 40 * 12, "fine enough")
	cone.free()
