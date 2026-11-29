extends Node
## Dev skip and demo scene for the final boss (CB-005): grants the kit and opens
## the arena. A lost fight starts again; a won one returns to the title.
## Off the --demo path.
##
## Run:  tools/godot.sh --path . res://bosses/silence/SilenceDemo.tscn
##       ... -- --autoplay [--phase=1..3] [--capture=out/x.png --capture-after=20]

const Kit := preload("res://bosses/silence/SilenceKit.gd")
const ARENA := preload("res://bosses/silence/SilenceArena.tscn")
const TITLE := "res://Main.tscn"


func _ready() -> void:
	Kit.grant()
	var arena: Mission = ARENA.instantiate()
	arena.finished.connect(_on_finished, CONNECT_ONE_SHOT | CONNECT_DEFERRED)
	add_child(arena)


func _on_finished(result: Dictionary) -> void:
	print("SILENCE result %s" % JSON.stringify(result))
	if GameState.has_arg("--autoplay"):
		get_tree().quit(0 if result.get("won", false) else 1)
	elif result.get("won", false):
		get_tree().change_scene_to_file(TITLE)
	else:
		get_tree().reload_current_scene()
