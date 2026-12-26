class_name Mission
extends Node
## Base class for the root node of every mission scene. Owner: lead.
## See docs/CONTRACTS.md §Mission.

## Emitted once when the mission is complete. Main then moves on.
signal finished(result: Dictionary)

var _finished := false


## Sets GameState.camera_tier from Tuning using the mission id in
## the scene path (res://missions/<id>/...), so standalone scenes get it too.
func _enter_tree() -> void:
	Tuning.RUN_LANES = Tuning.RUN_LANES_BASE   # a surface run may widen it in _ready
	var parts := scene_file_path.trim_prefix("res://").split("/")
	if parts.size() >= 2 and parts[0] == "missions":
		GameState.camera_tier = Tuning.CAMERA_TIER_START.get(parts[1], 1)


## Call from the subclass when the player completes the mission.
## result: free-form stats for the end card, e.g. {"hits": 1, "time": 62.3, "ore": 7}.
func finish(result := {}) -> void:
	if _finished:
		return
	_finished = true
	finished.emit(result)
