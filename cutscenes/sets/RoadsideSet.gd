class_name RoadsideSet
extends RefCounted
## The set for a meeting by the road: a dirt track running along -Z, boulders,
## drifts and distant mesas under the shared Mars sky. Seeded, so every viewing
## (and capture) is the same place.
##
## The haze is light and far (the rig's fog never closes fully here), so a far
## ring of hills and big mesas fills the view out to the horizon. Graphics
## quality: the rig's (MarsEnvironment) plus dust drifting across the road
## (SceneLook.motes: none on Low, most on Ultra).

const FOG_BEGIN := 60.0
const FOG_END := 900.0
const FOG_MOST := 0.6


static func build() -> Node3D:
	var root := Node3D.new()
	root.name = "Roadside"
	var env := MarsEnvironment.new()
	env.set_visibility(FOG_BEGIN, FOG_END)
	env.environment.fog_density = FOG_MOST
	root.add_child(env)
	var ground := PlaneMesh.new()
	ground.size = Vector2(3000.0, 3000.0)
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
			["mesa", 9, 40.0, 110.0, -100.0, -180.0], ["hill", 18, 60.0, 260.0, -160.0, -420.0],
			["mesa", 16, 80.0, 420.0, -250.0, -700.0]]:
		for i in int(row[1]):
			var piece := Dressing.make(row[0], rng)
			var side := -1.0 if i % 2 == 0 else 1.0
			piece.position.x += side * rng.randf_range(row[2], row[3])
			piece.position.z = rng.randf_range(row[5], row[4])
			if float(row[5]) < -200.0:   # the far ring: bigger, to read at that range
				piece.scale *= rng.randf_range(2.5, 4.0)
			# Leave the Solkin's spot beside the road clear.
			if piece.position.distance_to(Vector3(5.0, 0.0, -9.0)) > 7.0:
				root.add_child(piece)
			else:
				piece.free()
	var motes := SceneLook.motes(60, Vector3(16.0, 2.5, 18.0), Color(1.0, 0.85, 0.7, 0.4), 0.08,
		Vector3(1.2, 0.05, 0.3), 9.0)
	motes.position = Vector3(0.0, 2.0, -6.0)
	root.add_child(motes)
	return root


## The same road under a broken rock ridge on the left, flat on top at 3.5 m
## around (-9, -12), where an Echo can stand.
static func ridge() -> Node3D:
	var root := build()
	var rock := ArtKit.material(Dressing.GROUND_B.darkened(0.25), 1.0)
	var shade := ArtKit.material(Dressing.ROCK.lerp(Dressing.GROUND_B, 0.35), 1.0)
	_block(root, shade, Vector3(4.5, 3.5, 6.0), Vector3(-9.8, 1.75, -12.0), 0.12)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 22:
		var z := 10.0 - i * 3.0
		var near_perch := absf(z + 12.0) < 5.0
		var height := rng.randf_range(1.6, 2.8) if near_perch else rng.randf_range(2.0, 5.5)
		var x := -rng.randf_range(10.5, 13.0)
		_block(root, rock if i % 2 == 0 else shade, Vector3(rng.randf_range(3.0, 5.0), height,
				rng.randf_range(3.0, 4.5)), Vector3(x, height * 0.4, z), rng.randf_range(-0.5, 0.5))
		var scree := rng.randf_range(0.7, 1.8)
		_block(root, shade if i % 3 == 0 else rock, Vector3.ONE * scree,
				Vector3(-rng.randf_range(7.6, 9.0), scree * 0.2, z + rng.randf_range(-1.5, 1.5)),
				rng.randf_range(0.0, TAU))
	return root


static func _block(parent: Node3D, mat: Material, size: Vector3, pos: Vector3, yaw: float) -> void:
	var box := BoxMesh.new()
	box.size = size
	var mi := ArtKit.part(LowPoly.flat(box), mat, pos)
	mi.rotation = Vector3(0.0, yaw, yaw * 0.06)
	parent.add_child(mi)
