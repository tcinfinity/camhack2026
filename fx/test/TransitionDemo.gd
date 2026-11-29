extends Node
## Captures of the scene wipe over Main's real screens: a surface run into its
## results, and a cutscene into the hub. Frames are stepped by hand, then quits.
##
##   tools/godot.sh --path . fx/test/TransitionDemo.tscn -- --mission=run
##
## Writes out/transition-<name>.png.

const PHASES := {"1_in": 0.4, "2_nearly_black": 0.75, "3_out": 1.3, "4_nearly_clear": 1.65}

var _main: Node


func _ready() -> void:
	_main = load("res://Main.tscn").instantiate()
	add_child(_main)
	_main.transition.set_process(false)
	await _wait(5.0)
	_main._mission.finish({"kind": "prospect", "reason": "returned", "distance": 460.0,
			"banked": 8, "time": 37.0})
	await _wait(0.2)
	await _shoot("", PHASES)
	_main.transition.finish()
	_main._go("arrival")
	await _wait(4.0)
	Cutscene.skip_all()
	await _wait(0.2)
	await _shoot("cutscene_", {"in": 0.5, "out": 1.4})
	get_tree().quit()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _shoot(prefix: String, phases: Dictionary) -> void:
	var transition: Transition = _main.transition
	for frame: String in phases:
		while transition.phase < phases[frame] - 0.001:
			transition.advance(minf(0.02, (phases[frame] - transition.phase) * Transition.COVER_S))
		await _wait(0.15)
		RenderingServer.force_draw(false)
		RenderingServer.force_draw(false)
		get_viewport().get_texture().get_image().save_png("out/transition-%s%s.png" % [prefix, frame])
