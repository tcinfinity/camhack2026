extends SceneTree
## Headless test runner: godot --headless --path . -s tests/run_tests.gd
## Runs every method named test_* in every res://tests/test_*.gd.
## Each test file `extends "res://tests/TestCase.gd"`. Exit code 1 on any failure.


func _initialize() -> void:
	# Autoloads are not in the tree yet during _initialize; wait one frame.
	await process_frame
	# Tests run at Low, where each camera tier is drawn as itself, whatever
	# graphics quality this machine has saved (tests that need another level set
	# it themselves and put it back). Not saved to the settings file.
	# Loaded here, not named: naming it would compile it before the autoloads exist.
	var settings: Variant = load("res://autoload/GraphicsSettings.gd").get("current")
	settings.quality = 0   # GraphicsSettings.LOW
	settings.apply(self)
	var failed := 0
	var total := 0
	var files: Array[String] = []
	for f in DirAccess.get_files_at("res://tests"):
		if f.begins_with("test_") and f.ends_with(".gd"):
			files.append(f)
	files.sort()
	for f in files:
		var script: GDScript = load("res://tests/" + f)
		if script == null or not script.can_instantiate():
			print("FAIL  %s  (could not load)" % f)
			failed += 1
			continue
		for m in script.get_script_method_list():
			var method: String = m["name"]
			if not method.begins_with("test_"):
				continue
			total += 1
			var case: Object = script.new()
			case.tree = self
			if case.has_method("before"):
				case.before()
			await case.call(method)
			if case.has_method("after"):
				case.after()
			if case.failures.is_empty():
				print("ok    %s :: %s" % [f, method])
			else:
				failed += 1
				print("FAIL  %s :: %s" % [f, method])
				for msg: String in case.failures:
					print("        " + msg)
	print("%d tests, %d failed" % [total, failed])
	quit(1 if failed > 0 or total == 0 else 0)
