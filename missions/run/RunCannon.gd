class_name RunCannon
extends Node
## F on a surface run. With no Echo to shoot at, the fitted weapon fires down
## the lane Earth sees the rover in, at the first rock the shot can still beat,
## and breaks it. The shot goes through Combat, so it lands late. With nothing
## to fire, F says why. The first armed run stops once to teach it.

const NO_WEAPON := "NO WEAPON FITTED"
const AUTO_ONLY := "AUTO-TURRET FIRES BY ITSELF"
const RANGE_M := 80.0         # furthest rock it aims at
const MARGIN_M := 3.0         # beyond where the rover will be when the shot lands
const HIT_HALF_M := 2.0       # along the road
const TEACH_AFTER_S := 2.0

## What F last told the player instead of firing.
var last_note := ""

var _course: RunCourse
var _level: RunLevel
var _echo: EchoEncounter
var _markers: TargetMarkers   # null when the Echo's draw every shot already
var _broken: Array[Dictionary] = []   # {at: Link time, item}: not on the feed yet
var _elapsed := 0.0


func setup(level: RunLevel, course: RunCourse, echo: EchoEncounter, world: Node3D) -> void:
	_level = level
	_course = course
	_echo = echo
	if echo == null:
		Combat.reset()
		_markers = TargetMarkers.new()
		world.add_child(_markers)
	Combat.impact.connect(_on_impact)


func _exit_tree() -> void:
	Combat.impact.disconnect(_on_impact)
	if _echo == null:
		Combat.reset()


## The weapon F fires, by EchoEncounter's order; "" with none to aim.
func weapon() -> String:
	if _echo != null:
		return _echo.trigger()
	var fallback := ""
	for id in EchoEncounter.TRIGGER_ORDER:
		if id in Loadout.fitted_weapons():
			if Combat.can_fire(id)["ok"]:
				return id
			fallback = id
	return fallback


## F, with the rover as Earth sees it.
func press(shown: Dictionary) -> void:
	var id := weapon()
	if id == "":
		var turret := "auto_turret" in Loadout.fitted_weapons()
		_note(AUTO_ONLY if turret else NO_WEAPON, "" if turret else "fit one in the loadout")
		return
	var ready: Dictionary = Combat.can_fire(id)
	if not ready["ok"]:
		_note(str(ready["reason"]))
		return
	if _echo != null and _echo.hurler.active:
		_echo.press_fire()
		return
	var from := float(shown["distance"])
	var lane := int(shown["lane"])
	var soonest := from + float(shown["speed"]) * Combat.lead_time(id) + MARGIN_M
	var at := minf(soonest, from + RANGE_M)
	for item in _course.items:
		if item["type"] == "rock" and not item["hit"] and lane in item["lanes"] \
				and item["at"] >= soonest and item["at"] <= from + RANGE_M:
			at = item["at"]
			break
	Combat.fire(id, Vector3(RunRover.lane_x(lane), _level.height_at(at), -at))


func update(delta: float) -> void:
	_elapsed += delta
	if _markers != null:
		_markers.update()
	while not _broken.is_empty() and Link.now >= _broken[0]["at"]:
		var item: Dictionary = _broken.pop_front()["item"]
		if is_instance_valid(item["view"]):
			item["view"].visible = false
			for track: int in item["tracks"]:
				HUD.untrack(track)
			item["tracks"].clear()
			HUD.notify("ROCK DESTROYED", "pickup", 2.0)
			Audio.sfx("impact")
	_teach()


func _teach() -> void:
	if GameState.demo_mode or HUD.is_teaching() or _elapsed < TEACH_AFTER_S \
			or GameState.story.get("taught_fire", false) or weapon() == "":
		return
	GameState.story["taught_fire"] = true
	var text := StoryText.text("teach", "run_fire")
	Audio.voice(text, "control", "teach:run_fire")
	HUD.teach("delay", text)


## Mars side: the shot has landed. Rocks under it are gone for the true rover.
func _on_impact(shot: Dictionary, _hits: Array) -> void:
	var pos: Vector3 = shot["pos"]
	var lane := Combat.lane_of(pos)
	for item in _course.items:
		if item["type"] == "rock" and not item["hit"] and item["lanes"].size() == 1 \
				and lane in item["lanes"] and absf(item["at"] + pos.z) <= HIT_HALF_M:
			item["hit"] = true
			_broken.append({"at": shot["shown_at"], "item": item})


func _note(text: String, sub := "") -> void:
	last_note = text
	HUD.notify(text, "info", 2.0, sub)
