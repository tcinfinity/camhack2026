extends "res://tests/TestCase.gd"
## Probe: how long Run._ready blocks at mission start (#77). Prints the timings;
## the bound is generous because CI machines are slower than a desktop.

const READY_BOUND_MS := 400.0


func after() -> void:
	Link.reset(0.0)
	HUD.set_mode("")
	GameState.demo_mode = false


func test_run_ready_cost() -> void:
	for demo: bool in [true, false]:
		GameState.demo_mode = demo
		RunRoad.clear_cache()
		var t := Time.get_ticks_usec()
		var run: Node = load("res://missions/run/Run.tscn").instantiate()
		tree.root.add_child(run)
		var cold := (Time.get_ticks_usec() - t) / 1000.0
		run.free()
		t = Time.get_ticks_usec()
		run = load("res://missions/run/Run.tscn").instantiate()
		tree.root.add_child(run)
		var warm := (Time.get_ticks_usec() - t) / 1000.0
		run.free()
		print("    probe Run._ready demo=%s: cold %.0f ms, warm %.0f ms" % [demo, cold, warm])
		check(cold < READY_BOUND_MS, "cold _ready %.0f ms" % cold)


func test_fast_row_matches_the_terrain_functions() -> void:
	var level := RunLevel.load_file("res://levels/run_01.json")
	RunTerrain.warm_up()
	var xs := RunRoad.columns()
	var ruts := PackedFloat32Array()
	for x in xs:
		ruts.append(RunTerrain.rut(x))
	var heights := PackedFloat32Array()
	heights.resize(xs.size())
	var colours := PackedColorArray()
	colours.resize(xs.size())
	var worst_h := 0.0
	var worst_c := 0.0
	for d: float in [-10.0, 0.0, 123.0, 299.5, 612.0, 880.0]:
		RunTerrain.fill_row(level, d, xs, ruts, heights, colours, 0)
		for c in xs.size():
			worst_h = maxf(worst_h, absf(heights[c] - RunTerrain.height(level, xs[c], d)))
			var ref := RunTerrain.colour(xs[c], d)
			worst_c = maxf(worst_c, maxf(absf(colours[c].r - ref.r),
				maxf(absf(colours[c].g - ref.g), absf(colours[c].b - ref.b))))
	check(worst_h < 0.00001, "heights match (%.6f)" % worst_h)
	check(worst_c < 0.00001, "colours match (%.6f)" % worst_c)


func test_road_chunks_meet_without_a_seam() -> void:
	var level := RunLevel.load_file("res://levels/run_01.json")
	RunTerrain.warm_up()
	var a: Array = RunRoad.arrays(0.0, 60.0, level)
	var b: Array = RunRoad.arrays(60.0, 120.0, level)
	var cols := RunRoad.columns().size()
	var va: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var vb: PackedVector3Array = b[Mesh.ARRAY_VERTEX]
	var na: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var nb: PackedVector3Array = b[Mesh.ARRAY_NORMAL]
	var last := va.size() - cols
	var worst := 0.0
	for c in cols:
		worst = maxf(worst, va[last + c].distance_to(vb[c]) + na[last + c].distance_to(nb[c]))
	check(worst < 0.0001, "shared edge row identical, normals too (%.6f)" % worst)
