extends Node
## Mission flow: title -> launch -> card -> run -> card -> mining -> end.
## STUB (lead): plain text cards. Worker A replaces cards/intro in M6.
## `-- --mission=run` starts at that mission. F1 skips the current step.

const FLOW: Array[String] = ["launch", "run", "mining"]
const SCENES := {
	"launch": "res://missions/launch/Launch.tscn",
	"run": "res://missions/run/Run.tscn",
	"mining": "res://missions/mining/Mining.tscn",
}

var _index := -1
var _mission: Mission = null
var _waiting := false

@onready var _card: Label = $Card
@onready var _backdrop: ColorRect = $Backdrop


func _ready() -> void:
	Debug.skip_mission.connect(_on_skip)
	var start := GameState.arg_value("--mission")
	if start in FLOW:
		_index = FLOW.find(start) - 1
		_next()
	else:
		_show_card("%s\n\n%s\n\nSPACE to start" % [Strings.GAME_TITLE, Strings.TAGLINE])


func _unhandled_input(event: InputEvent) -> void:
	if _waiting and event.is_action_pressed("primary"):
		get_viewport().set_input_as_handled()
		_next()


func _show_card(text: String) -> void:
	HUD.set_mode("")
	_card.text = text
	_card.visible = true
	_backdrop.visible = true
	_waiting = true


func _next() -> void:
	_waiting = false
	_index += 1
	if _index >= FLOW.size():
		_index = -1
		GameState.reset()
		_show_card("END OF TRANSMISSION\n\nSPACE to restart")
		return
	_card.visible = false
	_backdrop.visible = false
	var id := FLOW[_index]
	GameState.unlock(id)
	_mission = load(SCENES[id]).instantiate()
	_mission.finished.connect(_on_finished.bind(id), CONNECT_ONE_SHOT)
	add_child(_mission)


func _on_finished(result: Dictionary, id: String) -> void:
	GameState.results[id] = result
	_mission.queue_free()
	_mission = null
	_show_card("%s complete\n\nSPACE to continue" % Strings.MISSION_NAMES[id])


func _on_skip() -> void:
	if _mission != null:
		_mission.finish({"skipped": true})
	elif _waiting:
		_next()
