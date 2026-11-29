extends "res://tests/TestCase.gd"
## CB-004 chase track look: the looping arena chunk and the cliffhanger ridge.


func test_level_repeats_the_chunk_on_a_flat_road() -> void:
	var length := ChaseArena.loop_length()
	var chunk_hazards: Array = ChaseArena.chunk()["hazards"]
	var level := ChaseArena.level(3)
	check_near(level.length, length * 3.0, 0.001, "length")
	check_eq(level.hazards.size(), chunk_hazards.size() * 3, "hazards")
	check_near(level.hazards[chunk_hazards.size()]["at"], float(chunk_hazards[0]["at"]) + length,
		0.001, "second loop is offset")
	check_near(level.height_at(length * 2.5), 0.0, 0.001, "flat")
	check(not level.is_endless, "no endless speed ramp")
	check(ChaseArena.level(2, false).hazards.is_empty(), "hazards can be left out")


func test_chunk_leaves_room_between_hazards() -> void:
	var hazards: Array = ChaseArena.level(2).hazards
	var last := 0.0
	for h: Dictionary in hazards:
		check(float(h["at"]) - last >= 50.0, "gap before %s m" % h["at"])
		check(h["type"] == "lava" or h["lanes"].size() < Tuning.RUN_LANES, "a rock lane is open")
		last = h["at"]


func test_ground_is_seamless_where_the_loop_repeats() -> void:
	var length := ChaseArena.loop_length()
	for x: float in [-60.0, -20.0, -3.0, 0.0, 3.0, 14.0, 45.0]:
		check_near(ChaseArena.height(x, length - 0.001), ChaseArena.height(x, length + 0.001),
			0.02, "seam at x %s" % x)
		check_near(ChaseArena.height(x, 7.0), ChaseArena.height(x, 7.0 + length * 2.0), 0.001,
			"repeats at x %s" % x)


func test_mesh_ends_match() -> void:
	var arrays := ChaseArena.loop_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var cols := RunRoad.columns().size()
	var last := verts.size() - cols
	var worst := 0.0
	for c in cols:
		worst = maxf(worst, absf(verts[c].y - verts[last + c].y))
		check(colours[c].is_equal_approx(colours[last + c]), "colour of column %d" % c)
	check_near(worst, 0.0, 0.001, "heights")
	check_near(verts[last].z, -ChaseArena.loop_length(), 0.001, "one loop long")


func test_copies_surround_the_rover() -> void:
	var arena := ChaseArena.new()
	var length := ChaseArena.loop_length()
	for d: float in [0.0, length - 1.0, length * 7.5]:
		arena.follow(d)
		var from := INF
		var to := -INF
		for copy: Node3D in arena.get_children():
			from = minf(from, -copy.position.z)
			to = maxf(to, -copy.position.z + length)
		check(from <= d - 30.0, "ground behind at %s" % d)
		check(to >= d + length, "ground ahead at %s" % d)
	arena.free()


func test_ridge_gives_the_crowd_places_on_its_crest() -> void:
	var points := ChaseRidge.stand_points(7)
	check_eq(points.size(), 7, "count")
	for i in points.size():
		var p: Vector3 = points[i]
		check_near(p.y, ChaseRidge.crest_height(p.x), 0.001, "feet on the crest")
		check(absf(p.x) <= ChaseRidge.STAGE_M * 0.5, "on the stage")
		check(p.y > ChaseRidge.HEIGHT_M * 0.7, "high on the ridge")
		if i > 0:
			check(p.x - points[i - 1].x >= 2.0, "spread left to right")
	check(ChaseRidge.crest_height(ChaseRidge.WIDTH_M * 0.5) < 1.0, "the ends meet the ground")
