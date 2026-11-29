extends Node
## In-engine cutscenes from story/cutscenes/<id>.json (CB-003 §7.1), played by
## CutscenePlayer one at a time. Owner: WS-3.

signal cutscene_finished(id: String)

var _queue: Array[String] = []
var _playing := false


## Plays a cutscene, after any already up; cutscene_finished follows (never within
## this call, so a caller may await it). An id with no file finishes on the next
## frame.
func play(id: String) -> void:
	_queue.append(id)
	if not _playing:
		_next()


func _next() -> void:
	_playing = not _queue.is_empty()
	if not _playing:
		return
	var id: String = _queue.pop_front()
	var player := CutscenePlayer.play(id)
	if player == null:
		_done.call_deferred(id)
		return
	player.finished.connect(cutscene_finished.emit)
	# Not before it has left the tree and handed the HUD's feed back.
	player.tree_exited.connect(_next, CONNECT_DEFERRED)


func _done(id: String) -> void:
	cutscene_finished.emit(id)
	_next()
