class_name RoadsideSet
extends RefCounted
## The set for a meeting by the road: a dirt track running along -Z, boulders,
## drifts and distant mesas under the shared Mars sky. Seeded, so every viewing
## (and capture) is the same place.


static func build() -> Node3D:
	var root := Node3D.new()
	root.name = "Roadside"
	root.add_child(MarsEnvironment.new())
	var ground := PlaneMesh.new()
	ground.size = Vector2(500.0, 500.0)
	root.add_child(ArtKit.part(ground, ArtKit.material(Dressing.GROUND_A, 0.95)))
	var track := PlaneMesh.new()
	track.size = Vector2(7.0, 500.0)
	root.add_child(ArtKit.part(track, ArtKit.material(Dressing.GROUND_B, 0.95), Vector3(0, 0.01, 0)))
	for x: float in [-1.0, 1.0]:
		var rut := PlaneMesh.new()
		rut.size = Vector2(0.45, 500.0)
		root.add_child(ArtKit.part(rut, ArtKit.material(Dressing.GROUND_B.darkened(0.22), 1.0),
				Vector3(x, 0.02, 0)))

	var rng := RandomNumberGenerator.new()
	rng.seed = 33
	# [kind, count, nearest |x|, furthest |x|, nearest z, furthest z]
	for row: Array in [["boulder", 26, 6.0, 30.0, 8.0, -70.0], ["dirt", 40, 4.5, 30.0, 10.0, -90.0],
			["crater", 6, 9.0, 30.0, 0.0, -80.0], ["hill", 14, 35.0, 80.0, -20.0, -150.0],
			["mesa", 9, 40.0, 110.0, -100.0, -180.0]]:
		for i in int(row[1]):
			var piece := Dressing.make(row[0], rng)
			var side := -1.0 if i % 2 == 0 else 1.0
			piece.position.x += side * rng.randf_range(row[2], row[3])
			piece.position.z = rng.randf_range(row[5], row[4])
			# Leave the Solkin's spot beside the road clear.
			if piece.position.distance_to(Vector3(5.0, 0.0, -9.0)) > 7.0:
				root.add_child(piece)
			else:
				piece.free()
	return root
