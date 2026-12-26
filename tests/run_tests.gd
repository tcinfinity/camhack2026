extends SceneTree
## Headless test runner: godot --headless --path . -s tests/run_tests.gd
## Runs every method named test_* in every res://tests/test_*.gd.
## Each test file `extends "res://tests/TestCase.gd"`. Exit code 1 on any failure.


func _initialize() -> void:
	# Autoloads are not in the tree yet during _initialize; wait one frame.
	await process_frame
	# Tests start from the default settings, not the ones this machine has saved,
	# at Low, where each camera tier is drawn as itself (tests that need another
	# level set it themselves and put it back). Anything a test saves goes to a
	# file of this process's own, never the player's.
	# Loaded here, not named: naming it would compile it before the autoloads exist.
	var script_of: Variant = load("res://autoload/GraphicsSettings.gd")
	var settings: Variant = script_of.new()
	settings.quality = 0   # GraphicsSettings.LOW
	script_of.current = settings
	settings.apply(self)
	var audio: Variant = load("res://autoload/AudioSettings.gd")
	audio.apply(settings.volumes)
	var menu: Variant = root.get_node("Controls").settings_menu
	var scratch := "user://test_run_settings_%d.cfg" % OS.get_process_id()
	menu.save_path = scratch
	menu._sync()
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
			_empty_slots()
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
	DirAccess.remove_absolute(ProjectSettings.globalize_path(scratch))
	print("%d tests, %d failed" % [total, failed])
	quit(1 if failed > 0 or total == 0 else 0)


## Every test starts in slot 1 with nothing saved, whatever the last one played.
## Only ever this process's scratch folder (SaveGame.SCRATCH_PREFIX).
func _empty_slots() -> void:
	var saves: Variant = root.get_node("SaveGame")
	if not str(saves.dir).begins_with(saves.SCRATCH_PREFIX):
		return
	for n in range(1, saves.SLOTS + 1):
		saves.delete_slot(n)
	saves.current_slot = saves.AUTO_SLOT
