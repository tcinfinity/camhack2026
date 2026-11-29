extends RefCounted
## CB-005 §8: the first dig, the one the tutorial run leads to, is taught like the
## run was: HUD.teach pauses and rings the part of the screen in question. The
## tutorial run leaves GameState.story["teach_first_dig"]. Words in story/teach/.
## --dig-teach shows it standalone (captures). The five beats of the L1 cave
## tutorial follow; this is the sonar one, which holds as it is. Owner: C.

const DigLayerView := preload("res://missions/dig/DigLayerView.gd")
const FLAG := "teach_first_dig"
## In order. "after": game seconds since the one before (or the start).
const BEATS: Array[Dictionary] = [{"id": "dig_teach_map", "after": 0.8}]

## The beat last shown (tests).
var current_id := ""

var _view: DigLayerView
var _next := 0
var _wait := 0.0


func _init(view: DigLayerView) -> void:
	_view = view


static func wanted(story: Dictionary, demo: bool) -> bool:
	return bool(story.get(FLAG, false)) and not demo


## Every frame.
func update(delta: float) -> void:
	if _next >= BEATS.size() or HUD.is_teaching():
		return
	var beat := BEATS[_next]
	_wait += delta
	if _wait < float(beat["after"]):
		return
	_wait = 0.0
	_next += 1
	current_id = str(beat["id"])
	if _next == BEATS.size():
		GameState.story.erase(FLAG)
	var id := current_id
	HUD.teach_focus = focus
	var text := StoryText.text("teach", id)
	Audio.voice(text, "control", "teach:" + id)
	HUD.teach("world", text)


## The screen rect the beat rings: the sonar's reach round the rover.
func focus() -> Rect2:
	var half := Vector2.ONE * (Tuning.DIG_SONAR_RADIUS + 0.5) * DigLayerView.TILE
	return Rect2(_view.cell_center(_view.survey["rover"]) - half, half * 2.0)
