class_name LaunchTeach
extends RefCounted
## The tutorial's pause-and-teach beats (CB-002 §1.3), by time into the field.
## HUD.teach freezes the game until Space, so a beat is one call: the field
## (and this clock) simply stands still while it is up. Each beat fires once per
## mission; a checkpoint restart does not repeat them. --demo shows one beat.

## {id: its words in story/teach.json and its voice-over clip ("teach:<id>"),
## at: seconds into the field, element: HUD element to ring, easy_rock}
const BEATS: Array[Dictionary] = [
	{"id": "delay", "at": 2.0, "element": "delay"},
	{"id": "packet_line", "at": 6.5, "element": "packet_line"},
	{"id": "status_light", "at": 11.0, "element": "status_light"},
	{"id": "queue", "at": 15.5, "element": "queue"},
	{"id": "reticle", "at": 19.5, "element": "queue"},
	{"id": "rock_ahead", "at": 23.5, "element": "", "easy_rock": true},
]
const DEMO_BEATS: Array[Dictionary] = [
	{"id": "demo", "at": 2.0, "element": "delay"},
]

## The periapsis burn at Mars (MarsArrival shows it).
const ARRIVAL_BEATS: Array[Dictionary] = [{"id": "periapsis"}]

## Element ids shown so far, in order (tests).
var shown: Array[String] = []

var _beats: Array[Dictionary]
var _next := 0


func _init(demo: bool) -> void:
	_beats = DEMO_BEATS if demo else BEATS


## Seconds into the field before random asteroids start, so the lessons come in
## a calm sky. (The easy rock of the last beat arrives first.)
func calm_s() -> float:
	return 0.0 if _beats == DEMO_BEATS else float(_beats[-1]["at"]) + Tuning.LAUNCH_EASY_ROCK_CALM_S


## Call every frame with the seconds spent in the field.
func update(field_t: float, field: LaunchField, rocket: LaunchRocket) -> void:
	if _next >= _beats.size() or field_t < float(_beats[_next]["at"]) or HUD.is_teaching():
		return
	var beat := _beats[_next]
	_next += 1
	if beat.get("easy_rock", false):
		# on screen while the game is frozen, dead ahead of where the ship is now
		field.spawn_at(rocket.pos, Tuning.LAUNCH_EASY_ROCK_M, Tuning.LAUNCH_EASY_ROCK_SIZE)
	shown.append(str(beat["element"]))
	var text := StoryText.text("teach", str(beat["id"]))
	Audio.voice(text, "control", "teach:" + str(beat["id"]))   # Houston reads it out
	HUD.teach(str(beat["element"]), text)


func finished() -> bool:
	return _next >= _beats.size()
