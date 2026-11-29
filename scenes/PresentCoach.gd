extends Node
## --present's surface run: the tutorial's pause-and-teach beats on a real
## prospecting run, each the first time its thing comes up. A child of the run,
## named "PresentCoach".

## id -> {kind: the hazard or thing ahead ("" = none), lead: metres before it,
## from: not before this far in}.
const BEATS := {
	"run_soil": {"kind": "patch", "lead": 30.0, "from": 0.0},
	"run_lanes": {"kind": "rock", "lead": 40.0, "from": 0.0},
	"run_speed": {"kind": "", "lead": 0.0, "from": 135.0},
	"run_ridge": {"kind": "lava", "lead": 36.0, "from": 0.0},
	"run_fire": {"kind": "rock", "lead": 70.0, "from": 230.0},
	"run_pad": {"kind": "pad", "lead": 40.0, "from": 0.0},
	"run_falling": {"kind": "falling_rock", "lead": 40.0, "from": 0.0},
}
## Lines the tutorial has no words (or voice) for.
const OWN_LINES := {"run_ridge":
	"A rock ridge right across the track. Press Space to jump it, and press early."}
const GAP_M := 15.0   # road between two lessons

var _run: Mission
var _done := {}
var _last := -INF


func _init(run: Mission) -> void:
	name = "PresentCoach"
	_run = run


func _process(_delta: float) -> void:
	if HUD.is_teaching():
		return
	var shown := Link.displayed_state()
	if shown.is_empty():
		return
	var d := float(shown["distance"])
	var id := due(d)
	if id != "":
		_teach(id, d)


## The lesson owed at `d` metres, once each; "" for none.
func due(d: float) -> String:
	if d - _last < GAP_M:
		return ""
	for id: String in BEATS:
		var beat: Dictionary = BEATS[id]
		if not _done.has(id) and d >= beat["from"] and _ahead(beat["kind"], d, beat["lead"]):
			_done[id] = true
			_last = d
			return id
	return ""


## Is there a `kind` within `lead` metres beyond `d`?
func _ahead(kind: String, d: float, lead: float) -> bool:
	if kind == "":
		return true
	var level: RunLevel = _run.true_rover().level
	var spots: Array = []
	match kind:
		"pad":
			spots = level.pads
		"patch":
			spots = level.patches.map(func(p: Dictionary) -> float: return p["at"])
		"falling_rock":
			spots = level.events.filter(func(e: Dictionary) -> bool: return e["type"] == kind) \
					.map(func(e: Dictionary) -> float: return e["at"])
		_:
			spots = level.hazards.filter(func(h: Dictionary) -> bool: return h["type"] == kind) \
					.map(func(h: Dictionary) -> float: return h["at"])
	return spots.any(func(at: float) -> bool: return at > d and at - d <= lead)


func _teach(id: String, d: float) -> void:
	var kind: String = BEATS[id]["kind"]
	if kind != "":
		var focus := RunTutorial.focus_on(kind, d, _run.course(), _run.get("_sky"), _run.get("_cargo"))
		HUD.teach_focus = func() -> Rect2: return RunTutorial.screen_rect(_run.get("_feed"), focus)
	var text: String = OWN_LINES.get(id, StoryText.text("teach", id))
	Audio.voice(text, "control", "teach:" + id)
	HUD.teach("speed" if kind == "" else "world", text)
