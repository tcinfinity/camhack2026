extends Node
## Demo (CB-003 §5): a Deep Canyon surface run that meets the Echo Hurler after
## a few seconds, with the cannon and the trench shovel. Restarts when it is
## over. Run: tools/godot.sh --path . enemies/HurlerDemo.tscn
## Keys: A/D lane · W/S speed · SPACE jump · C dig a trench · F fire.

const RESTART_AFTER_S := 4.0

var run: Node

var _over_for := 0.0


func _ready() -> void:
	_start()


func _start() -> void:
	RunState.begin("prospect", "deep_canyon", 20)
	run = load("res://missions/run/Run.tscn").instantiate()
	run.set_meta("seed", 11)
	run.set_meta("echo_demo", true)
	add_child(run)


func _process(delta: float) -> void:
	var echo: EchoEncounter = run._echo
	var gone := echo.is_over()
	_over_for = _over_for + delta if gone else 0.0
	if _over_for >= RESTART_AFTER_S:
		_over_for = 0.0
		run.free()
		RunState.active = false
		_start()
