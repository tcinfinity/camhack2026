extends RefCounted
## CB-005 §8: the first dig, in the Deep Canyon cave the tutorial run ends at, is
## taught in five beats like the run was: HUD.teach pauses and rings the part of the
## screen in question. Each beat waits until there is something to point at. The
## tutorial run leaves GameState.story["teach_first_dig"]. Words in story/teach/.
## --dig-teach shows it standalone (captures). Owner: C.

const DigLayerView := preload("res://missions/dig/DigLayerView.gd")
const FLAG := "teach_first_dig"
## In order. "after": game seconds since the beat could first be shown.
const BEATS: Array[Dictionary] = [
	{"id": "dig_teach_delay", "element": "delay", "after": 0.8},
	{"id": "dig_teach_late", "element": "world", "after": 0.3},
	{"id": "dig_teach_map", "element": "world", "after": 1.0},
	{"id": "dig_teach_seam", "element": "world", "after": 0.5},
	{"id": "dig_teach_hazards", "element": "world", "after": 1.0},
]

## The beat last shown (tests).
var current_id := ""

var _view: DigLayerView
var _next := 0
var _wait := 0.0
var _lumenite := 0  # aboard or banked, as Earth last saw it


func _init(view: DigLayerView) -> void:
	_view = view


static func wanted(story: Dictionary, demo: bool) -> bool:
	return bool(story.get(FLAG, false)) and not demo


## Every frame, with the telemetry Earth is showing.
func update(delta: float, seen: Dictionary) -> void:
	_lumenite = int(seen.get("minerals", {}).get("lumenite", 0))
	if _next >= BEATS.size() or HUD.is_teaching() or not _ready_for(str(BEATS[_next]["id"])):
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
	HUD.teach_focus = func() -> Rect2: return focus(id)
	var text := StoryText.text("teach", id)
	Audio.voice(text, "control", "teach:" + id)
	HUD.teach(str(beat["element"]), text)


## The screen rect a beat rings in the map.
func focus(id: String) -> Rect2:
	var rover := _view.cell_center(_view.survey["rover"])
	match id:
		"dig_teach_seam":
			return _around(_cells(func(t: Dictionary) -> bool: return t.get("ore", {}).get("res") == "lumenite"), rover)
		"dig_teach_hazards":
			return _around(_cells(func(t: Dictionary) -> bool: return t["kind"] in ["basalt", "gas"]), rover)
	var reach := 1.0 if id == "dig_teach_late" else Tuning.DIG_SONAR_RADIUS + 0.5
	var half := Vector2.ONE * reach * DigLayerView.TILE
	return Rect2(rover - half, half * 2.0)


func _ready_for(id: String) -> bool:
	match id:
		"dig_teach_map":  # it has moved
			return _view.survey.get("rover") != _view.survey.get("shaft")
		"dig_teach_seam":
			return not _cells(func(t: Dictionary) -> bool: return t.get("ore", {}).get("res") == "lumenite").is_empty()
		"dig_teach_hazards":
			return _lumenite > 0
	return true


func _cells(wanted_tile: Callable) -> Array:
	return _view.survey.get("tiles", {}).keys().filter(
		func(c: Vector2i) -> bool: return wanted_tile.call(_view.survey["tiles"][c]))


## The box round `cells` and a tile beyond; round `otherwise` if there are none.
func _around(cells: Array, otherwise: Vector2) -> Rect2:
	var box := Rect2(otherwise, Vector2.ZERO) if cells.is_empty() else _view.cell_rect(cells[0])
	for cell: Vector2i in cells:
		box = box.merge(_view.cell_rect(cell))
	return box.grow(DigLayerView.TILE)
