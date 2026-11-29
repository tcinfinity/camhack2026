extends RefCounted
## CB-005 §2: the first dig, the one the tutorial run leads to, is taught like
## the run was: HUD.teach pauses and rings the part of the screen in question.
## The tutorial run leaves GameState.story["teach_first_dig"]. Words in
## story/teach/dig_tutorial.json. --dig-teach shows it standalone (captures).

const DigMapView := preload("res://missions/dig/DigMapView.gd")
const FLAG := "teach_first_dig"
## In order. "after": game seconds since the one before (or the start);
## "running": only once Earth has seen the program running.
const BEATS: Array[Dictionary] = [
	{"id": "dig_teach_program", "after": 0.8},
	{"id": "dig_teach_map", "after": 0.5},
	{"id": "dig_teach_upload", "after": 0.5},
	{"id": "dig_teach_watch", "after": 1.0, "running": true},
	{"id": "dig_teach_shadow", "after": 4.0, "running": true},
]

## The beat last shown (tests).
var current_id := ""

var _view: DigMapView
var _editor: BlockEditor
var _next := 0
var _wait := 0.0


func _init(view: DigMapView, editor: BlockEditor) -> void:
	_view = view
	_editor = editor


static func wanted(story: Dictionary, demo: bool) -> bool:
	return bool(story.get(FLAG, false)) and not demo


## Every frame, with whether the DISPLAYED program is running.
func update(delta: float, running: bool) -> void:
	if _next >= BEATS.size() or HUD.is_teaching():
		return
	var beat := BEATS[_next]
	if beat.get("running", false) and not running:
		return
	_wait += delta
	if _wait < float(beat["after"]):
		return
	_wait = 0.0
	_next += 1
	current_id = str(beat["id"])
	if _next == BEATS.size():
		GameState.story.erase(FLAG)
	var id := current_id
	HUD.teach_focus = func() -> Rect2: return focus(id)
	var text := StoryText.text("teach", id)
	Audio.voice(text, "control", "teach:" + id)
	HUD.teach("world", text)


## The screen rect a beat rings.
func focus(id: String) -> Rect2:
	match id:
		"dig_teach_upload":
			for button: Button in _editor.find_children("*", "Button", true, false):
				if button.pressed.is_connected(_editor.upload):
					return button.get_global_rect()
		"dig_teach_map":
			var bot: Vector2 = DigMapView.cell_center(_view.survey["pos"])
			var half := Vector2(4.0, 3.0) * DigMapView.TILE
			return Rect2(bot - half, half * 2.0)
		"dig_teach_shadow":
			var y: float = DigMapView.ORIGIN.y \
				+ Tuning.RADIO_SHADOW_M / Tuning.DIG_TILE_M * DigMapView.TILE
			return Rect2(DigMapView.ORIGIN.x, y - 14.0,
				int(_view.survey["width"]) * DigMapView.TILE, 28.0)
	# The palette and the first blocks only: the words then sit below the ring,
	# over the dimmed rest, not on a bright panel.
	var top := _editor.get_global_rect()
	top.size.y *= 0.55
	return top
