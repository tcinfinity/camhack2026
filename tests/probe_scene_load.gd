extends SceneTree
## Run by tests/test_run_perf.gd in a fresh process: how long the first load()
## of the scene named by --probe-scene takes, with nothing cached yet. Prints
## `LOAD_MS <ms>`.


func _initialize() -> void:
	await process_frame  # the autoloads, as in the game
	var path := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--probe-scene="):
			path = arg.get_slice("=", 1)
	var t := Time.get_ticks_usec()
	var scene := load(path) as PackedScene
	print("LOAD_MS %.1f" % ((Time.get_ticks_usec() - t) / 1000.0) if scene != null else "LOAD_FAILED")
	quit()
