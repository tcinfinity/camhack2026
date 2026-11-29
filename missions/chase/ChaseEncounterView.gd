extends "res://missions/chase/ChaseView.gd"
## The "encounter" chase as Earth sees it. The camera faces up the road all the
## way, so left stays left: behind the rover on the approach, up and back for a
## better look, then over the reversing rover at the Echo chasing it.

const Rules := preload("res://missions/chase/ChaseEncounterRules.gd")
const EASE_S := 1.5
## [height, metres behind the rover, aimed this far up the road from it]
const SHOTS := {
	"drive": Vector3(Tuning.RUN_CAM_HEIGHT, Tuning.RUN_CAM_BACK, Tuning.RUN_CAM_LOOK_AHEAD),
	"look": Vector3(8.0, 11.0, 13.0),
	"chase": Vector3(7.5, 11.0, 8.0),
}
const SHOT_OF := {"approach": "drive", "stop": "drive", "look": "look", "charge": "look",
	"chase": "chase"}

var pivot := 0.0               # road distance where the rover turned back; 0 before

var _shot := "drive"
var _from: Vector3 = SHOTS["drive"]
var _now: Vector3 = SHOTS["drive"]
var _eased := 1.0              # 0..1 of the way from _from to the shot


## The road behind the rover's turn: `hazards` are in metres travelled.
func reverse(turned_at: float, hazards: Array[Dictionary]) -> void:
	pivot = turned_at
	add_hazards(hazards)
	# The command markers are laid out in metres travelled: mirror them.
	_markers.scale.z = -1.0
	_markers.position.z = -2.0 * pivot
	_dust.rotation.y = PI      # thrown out the other end


func update(shown: Dictionary, delta: float) -> void:
	super(shown, delta)
	# A held command does nothing, so it gets no marker.
	_markers.visible = not Rules.HELD.has(shown["phase"])
	if shown["phase"] != "chase":
		_pulse.set_closeness(0.0)


func camera_shot() -> Vector3:
	return _now


func road_m(travelled: float) -> float:
	return Rules.road_m(travelled, pivot)


func _echo_m(shown: Dictionary) -> float:
	if shown["phase"] == "chase":
		return super(shown)
	return -(shown["position"] as Vector3).z + float(shown["ahead"])


func _echo_gait(shown: Dictionary) -> String:
	return "walk" if shown["phase"] in ["approach", "stop", "look"] else "run"


func _place_echo(echo: Node3D, x: float, d: float, delta: float) -> void:
	super(echo, x, d, delta)
	echo.rotation.y = PI       # it comes down the road at the rover


func _aim_camera(rover_x: float, d: float, shown: Dictionary, delta: float) -> void:
	var shot: String = SHOT_OF[shown["phase"]]
	if shot != _shot:
		_shot = shot
		_from = _now
		_eased = 0.0
	_eased = minf(_eased + delta / EASE_S, 1.0)
	_now = _from.lerp(SHOTS[_shot], smoothstep(0.0, 1.0, _eased))
	var cam_x := rover_x * Tuning.RUN_CAM_LANE_FOLLOW
	_camera.position = Vector3(cam_x, _now.x, -d + _now.y)
	_camera.look_at(Vector3(cam_x, 0.0, -d - _now.z))
