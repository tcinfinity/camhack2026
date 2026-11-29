class_name RunTutorial
extends RefCounted
## CB-005 §2: the first surface run is an authored tutorial. The road and its
## beats are in levels/run_tutorial.json (--demo: run_tutorial_demo.json, the
## short cut); the words are in story/teach.json.
##
## A level also has "patches" (iron-rich soil {lane, at, length}), "pads" (uplink
## pad distances) and "beats": {"id", "at": displayed metres, "element": what
## HUD.teach rings, "focus": what "world" means: the next "rock" | "crater" |
## "powerup" | "falling_rock" | "patch" | "pad" ahead}.

const PATH := "res://levels/run_tutorial%s.json"
## The ring is never smaller than this (px): a rock 40 m off is only a few pixels.
const MIN_RING := Vector2(150.0, 96.0)
## World box ringed round each kind of focus.
const FOCUS_SIZES := {"patch": Vector3(2.4, 0.6, 12.0), "pad": Vector3(3.4, 2.4, 3.4),
	"falling_rock": Vector3(3.0, 1.6, 3.0)}

var level: RunLevel
var beats: Array = []
## The beat last shown (tests).
var current_id := ""

var _next := 0


func _init(demo: bool) -> void:
	var path := PATH % ("_demo" if demo else "")
	level = RunLevel.load_file(path)
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if level == null or not data is Dictionary:
		return
	level.patches = data.get("patches", [])
	for at: float in data.get("pads", []):
		level.pads.append(at)
	beats = data.get("beats", [])


## True for a game that has not driven a surface run yet. Saves from before
## surface_runs was counted have a deposit under the site they drove.
static func wanted(story: Dictionary) -> bool:
	return int(story.get("surface_runs", 0)) == 0 \
		and (story.get("deposits", []) as Array).is_empty()


## Starting part-way (--run-start): the beats behind are not shown.
func skip_to(d: float) -> void:
	while _next < beats.size() and float(beats[_next]["at"]) < d:
		_next += 1


## The next beat the displayed rover has reached, once each; {} if none.
func due(shown_d: float) -> Dictionary:
	if _next >= beats.size() or shown_d < float(beats[_next]["at"]):
		return {}
	var beat: Dictionary = beats[_next]
	_next += 1
	current_id = str(beat["id"])
	return beat


## Pauses and teaches `beat`; `focus` is the {node, size} that "world" rings.
func show_beat(beat: Dictionary, feed: FeedView, focus: Dictionary) -> void:
	HUD.teach_focus = func() -> Rect2: return screen_rect(feed, focus)
	var text := StoryText.text("teach", current_id)
	Audio.voice(text, "control", "teach:" + current_id)
	HUD.teach(str(beat.get("element", "")), text)


## {node, size} of the next thing of `kind` beyond `from`; {} if there is none.
static func focus_on(kind: String, from: float, course: RunCourse, sky: RunSky,
		cargo: RunCargo) -> Dictionary:
	match kind:
		"patch", "pad":
			var node := cargo.view_ahead(kind, from)
			return {} if node == null else {"node": node, "size": FOCUS_SIZES[kind]}
		"falling_rock":
			for item in sky.items:
				if item["at"] > from and item["shadow"] != null:
					return {"node": item["shadow"], "size": FOCUS_SIZES[kind]}
		_:
			for item in course.items:
				if item["at"] > from and item["type"] == kind:
					var boxes := course.boxes(item)
					var box: Dictionary = boxes[boxes.size() / 2]
					var size: Vector3 = box["size"]
					return {"node": box["node"], "size": size}
	return {}


## The screen rect round a focus, as the HUD's own brackets project it.
static func screen_rect(feed: FeedView, focus: Dictionary) -> Rect2:
	if not is_instance_valid(feed) or not is_instance_valid(focus.get("node")):
		return Rect2()
	var node: Node3D = focus["node"]
	var basis := node.global_basis.orthonormalized()
	var rect := Rect2()
	var first := true
	for i in 8:
		var corner := Vector3(i & 1, (i >> 1) & 1, (i >> 2) & 1) - Vector3.ONE * 0.5
		var p: Vector3 = node.global_position + basis * (corner * (focus["size"] as Vector3))
		if feed.is_behind(p):
			continue
		var on_screen := feed.project(p)
		rect = Rect2(on_screen, Vector2.ZERO) if first else rect.expand(on_screen)
		first = false
	if first:
		return rect
	var size := rect.size.max(MIN_RING)
	return Rect2(rect.get_center() - size * 0.5, size)
