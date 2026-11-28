class_name Mission
extends Node
## Base class for the root node of every mission scene. Owner: lead.
## See docs/CONTRACTS.md §Mission.

## Emitted once when the mission is complete. Main then moves on.
signal finished(result: Dictionary)

var _finished := false


## Call from the subclass when the player completes the mission.
## result: free-form stats for the end card, e.g. {"hits": 1, "time": 62.3, "ore": 7}.
func finish(result := {}) -> void:
	if _finished:
		return
	_finished = true
	finished.emit(result)
