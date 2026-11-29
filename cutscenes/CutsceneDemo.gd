extends Node
## Plays one cutscene on its own (CB-003 WS-3):
##   tools/godot.sh --path . cutscenes/CutsceneDemo.tscn -- --cutscene=first_solkin
## --cutscene-at=12.5 jumps to that second and holds it (captures); --seen shows
## it as a second viewing; --delay=2 sets the link delay. CliffhangerDemo.tscn
## is this scene set to the CB-004 cliffhanger.

@export var cutscene := "first_solkin"   # when --cutscene is not given


func _ready() -> void:
	var id := GameState.arg_value("--cutscene", cutscene)
	Link.reset(float(GameState.arg_value("--delay", "2.0")))
	if GameState.has_arg("--seen"):
		GameState.story["seen_cutscene_" + id] = true
	GameState.chapter = int(GameState.arg_value("--chapter", "1"))  # for the recap
	if GameState.has_arg("--chapter"):
		StoryDirector.set_flag("landed")
	GameState.camera_tier = int(GameState.arg_value("--camera-tier", "2"))
	_play.call_deferred(id)


func _play(id: String) -> void:
	var p := CutscenePlayer.play(id)
	if p == null:
		get_tree().quit(1)
		return
	var at := GameState.arg_value("--cutscene-at")
	if at != "":
		while p.t < float(at) - 0.001:
			if not p.choose(0):
				p.advance(minf(0.05, float(at) - p.t))
		p.auto_step = false
		return
	await p.finished
	get_tree().quit()
