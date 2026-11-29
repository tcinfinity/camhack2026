extends "res://missions/chase/ChaseView.gd"
## The "encounter" chase as Earth sees it. On the approach the camera is behind
## the rover with the Echo up the road; for a better look it lifts and zooms, the
## rover low in frame and the Echo filling more and more of it; and as the Echo
## arrives the screen fades through black to the other way round: the rover
## driving away up the screen, the Echo at the bottom of it, gaining.

const Rules := preload("res://missions/chase/ChaseEncounterRules.gd")
const EASE_S := 1.5
const FADE_S := 0.5
## The look's framing: this much sky over the Echo's head (radians), and the
## rover this far down the screen. The lens closes in as the Echo comes.
const HEADROOM := 0.09
const ROVER_AT := 0.8
const ROVER_MID_M := 1.0
## [height, metres behind the rover, aimed this far up the road from it]
const SHOTS := {
	"drive": Vector3(Tuning.RUN_CAM_HEIGHT, Tuning.RUN_CAM_BACK, Tuning.RUN_CAM_LOOK_AHEAD),
	"look": Vector3(8.0, 9.0, 8.0),
	"chase": Vector3(9.0, 28.0, 10.0),   # far back: the Echo is between it and the rover
}
const SHOT_OF := {"approach": "drive", "stop": "drive", "look": "look", "charge": "look",
	"chase": "chase"}

var _shot := "drive"
var _from: Vector3 = SHOTS["drive"]
var _now: Vector3 = SHOTS["drive"]
var _eased := 1.0              # 0..1 of the way from _from to the shot
var _black := ColorRect.new()
var _zoom := 0.0               # 0 the run's lens .. 1 framed on the Echo


func _ready() -> void:
	# A canvas layer inside the feed's viewport: over the 3D, under the HUD.
	var layer := CanvasLayer.new()
	add_child(layer)
	_black.set_anchors_preset(Control.PRESET_FULL_RECT)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_black.color = Color(0, 0, 0, 0)
	layer.add_child(_black)


func update(shown: Dictionary, delta: float) -> void:
	super(shown, delta)
	# A held command does nothing, so it gets no marker.
	_markers.visible = not Rules.HELD.has(shown["phase"])
	if shown["phase"] != "chase":
		_pulse.set_closeness(0.0)
	_fade(shown, delta)


## 0 clear .. 1 black.
func fade() -> float:
	return _black.color.a


func camera_shot() -> Vector3:
	return _now


func _echo_m(shown: Dictionary) -> float:
	if shown["phase"] == "chase":
		return super(shown)
	return -(shown["position"] as Vector3).z + float(shown["ahead"])


func _echo_gait(shown: Dictionary) -> String:
	return "walk" if shown["phase"] in ["approach", "stop", "look"] else "run"


func _echo_speed(shown: Dictionary) -> float:
	match shown["phase"]:
		"approach", "stop", "look":
			return Tuning.CHASE_ENC_WALK_MPS
		"charge":
			return Tuning.CHASE_ENC_RUN_MPS
	# Behind, and gaining: a little faster than the rover.
	return float(shown["speed"]) \
		+ (Tuning.CHASE_ENC_GAP_M - Tuning.CHASE_ENC_END_GAP_M) / Tuning.CHASE_ENC_SECONDS


func _place_echo(echo: Node3D, x: float, d: float, delta: float) -> void:
	super(echo, x, d, delta)
	echo.rotation.y = 0.0 if _shot == "chase" else PI   # at the rover, either way


func _aim_camera(rover_x: float, d: float, shown: Dictionary, delta: float) -> void:
	var shot: String = SHOT_OF[shown["phase"]]
	if shot != _shot:
		_shot = shot
		_from = _now
		_eased = 1.0 if shot == "chase" else 0.0   # the turn is a cut, under black
	_eased = minf(_eased + delta / EASE_S, 1.0)
	_now = _from.lerp(SHOTS[_shot], smoothstep(0.0, 1.0, _eased))
	var cam_x := rover_x * Tuning.RUN_CAM_LANE_FOLLOW
	_camera.position = Vector3(cam_x, _now.x, -d + _now.y)
	_camera.look_at(Vector3(cam_x, 0.0, -d - _now.z))
	var want := 1.0 if _shot == "look" else 0.0
	_zoom = want if _shot == "chase" else move_toward(_zoom, want, delta / EASE_S)
	_frame_echo(shown, smoothstep(0.0, 1.0, _zoom))


## Blends the lens towards the one that holds the Echo's head near the top of
## the frame and the rover near the bottom of it.
func _frame_echo(shown: Dictionary, weight: float) -> void:
	_camera.fov = Tuning.RUN_CAM_FOV
	if weight <= 0.0:
		return
	# Angles below level, from the camera.
	var head := atan2(_now.x - Pursuer.HEIGHT, _now.y + float(shown["ahead"]))
	var low := atan2(_now.x - ROVER_MID_M, _now.y)
	var top := head - HEADROOM
	var fov := minf((low - top) / ROVER_AT, deg_to_rad(Tuning.RUN_CAM_FOV))
	_camera.fov = lerpf(Tuning.RUN_CAM_FOV, rad_to_deg(fov), weight)
	_camera.rotation.x = lerpf(_camera.rotation.x, -(top + fov * 0.5), weight)


## Black as the charge arrives, clearing on the other side.
func _fade(shown: Dictionary, delta: float) -> void:
	if shown["phase"] == "charge":
		var left := (float(shown["ahead"]) - Tuning.CHASE_ENC_CLOSE_M) / Tuning.CHASE_ENC_RUN_MPS
		_black.color.a = clampf(1.0 - (left - 0.1) / FADE_S, 0.0, 1.0)   # black just before the cut
	elif shown["phase"] == "chase":
		_black.color.a = maxf(_black.color.a - delta / FADE_S, 0.0)
