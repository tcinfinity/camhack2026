class_name LaunchTeach
extends RefCounted
## The tutorial's pause-and-teach beats (CB-002 §1.3), by time into the field.
## HUD.teach freezes the game until Space, so a beat is one call: the field
## (and this clock) simply stands still while it is up. Each beat fires once per
## mission; a checkpoint restart does not repeat them. --demo shows one beat.

## {at: seconds into the field, element: HUD element to ring, text, easy_rock}
const BEATS: Array[Dictionary] = [
	{"at": 2.0, "element": "delay",
		"text": "That number is how long our signals take to reach you. It grows the further you go."},
	{"at": 6.5, "element": "packet_line",
		"text": "This is the link. Your commands go out to the ship, its telemetry comes back."},
	{"at": 11.0, "element": "status_light",
		"text": "Every command shows here. Red: on its way. Yellow: the ship has it. Green: you can see it happen."},
	{"at": 15.5, "element": "telemetry_tag",
		"text": "The ship on your screen is where it was. The dashed outline is where it is now."},
	{"at": 20.0, "element": "", "easy_rock": true,
		"text": "Rock ahead. Steer early with W A S D: your command takes a moment to arrive."},
]
const DEMO_BEATS: Array[Dictionary] = [
	{"at": 2.0, "element": "telemetry_tag",
		"text": "The ship you see is where it was. The dashed outline is where it is now. Steer early."},
]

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
	Audio.voice(str(beat["text"]), "control")   # Houston reads the beat out
	HUD.teach(str(beat["element"]), str(beat["text"]))


func finished() -> bool:
	return _next >= _beats.size()
