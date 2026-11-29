extends "res://tests/TestCase.gd"
## Probe: how long Run._ready blocks at mission start (#77), and the scene's
## one-time load, which Main does earlier while a still screen is up. Prints the
## timings; the bounds are generous because CI machines are slower than a desktop.

const RUN := "res://missions/run/Run.tscn"
const READY_BOUND_MS := 400.0
## Measured ~250 ms on a desktop (115 ms when #77 was written).
const LOAD_BOUND_MS := 600.0


func after() -> void:
	Link.reset(0.0)
	HUD.set_mode("")
	GameState.demo_mode = false


## The scene is loaded first, as Main loads the next mission's (Main.gd
## _preload_next_mission): what is timed is what blocks the mission's start.
func test_run_ready_cost() -> void:
	var scene: PackedScene = load(RUN)
	for demo: bool in [true, false]:
		GameState.demo_mode = demo
		RunRoad.clear_cache()
		var t := Time.get_ticks_usec()
		var run: Node = scene.instantiate()
		tree.root.add_child(run)
		var cold := (Time.get_ticks_usec() - t) / 1000.0
		run.free()
		t = Time.get_ticks_usec()
		run = scene.instantiate()
		tree.root.add_child(run)
		var warm := (Time.get_ticks_usec() - t) / 1000.0
		run.free()
		print("    probe Run._ready demo=%s: cold %.0f ms, warm %.0f ms" % [demo, cold, warm])
		check(cold < READY_BOUND_MS, "cold _ready %.0f ms" % cold)


## The load itself, in a fresh process: in this one an earlier test may already
## have loaded the scene, and a cached load costs nothing.
func test_run_scene_load_cost() -> void:
	var out: Array = []
	var code := OS.execute(OS.get_executable_path(), PackedStringArray([
		"--headless", "--path", ProjectSettings.globalize_path("res://"),
		"-s", "res://tests/probe_scene_load.gd", "--", "--probe-scene=" + RUN]), out, true)
	var lines := "\n".join(out).split("\n")
	var found := Array(lines).filter(func(l: String) -> bool: return l.begins_with("LOAD_MS "))
	check(code == 0 and found.size() == 1, "the probe ran: %s" % "\n".join(out).right(400))
	if found.size() == 1:
		var ms := float(str(found[0]).get_slice(" ", 1))
		print("    probe Run.tscn first load: %.0f ms" % ms)
		check(ms < LOAD_BOUND_MS, "first load %.0f ms" % ms)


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
