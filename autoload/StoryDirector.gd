extends Node
## Chapters and story flags (CB-003 §7). STUB: flags work, nothing triggers yet.
## Owner: WS-3. Flags are GameState.story, so they are saved.

signal chapter_started(n: int)


func flag(flag_name: String) -> bool:
	return bool(GameState.story.get(flag_name, false))


func set_flag(flag_name: String) -> void:
	GameState.story[flag_name] = true


## Game events, e.g. "run_finished", "building_built", "boss_defeated".
@warning_ignore("unused_parameter")
func on_event(event_name: String) -> void:
	pass


## The hub's "NEXT: …" line, or "".
func next_goal() -> String:
	return ""
