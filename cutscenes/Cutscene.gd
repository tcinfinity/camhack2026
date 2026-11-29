extends Node
## In-engine cutscenes from story/cutscenes/<id>.json (CB-003 §7.1). STUB:
## finishes at once. Owner: WS-3.

signal cutscene_finished(id: String)


## Plays a cutscene; cutscene_finished follows (never within this call, so a
## caller may await it).
func play(id: String) -> void:
	cutscene_finished.emit.call_deferred(id)
