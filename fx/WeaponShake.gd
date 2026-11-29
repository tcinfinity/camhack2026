class_name WeaponShake
extends Node
## The one shake hook for the big weapons (Timothy: lasers and missiles should
## shake the screen): ChaseShake's motion plus a low rumble, scaled by the
## weapon's size and how far off it lands. One per view:
##
##   WeaponShake.of(node_in_the_view).kick("earth_missiles", where)
##   ... .tremor("laser_array", charge_0_to_1)   # every frame while it charges
##
## It adds to whatever else moves the camera's h_offset / v_offset, and stops
## under the guards of the view's GlitchFX when it is a FeedView (and with the
## "glitches" flag off). The flash of an impact is ChaseBlast's.

const NODE := "WeaponShake"
const SIZES := {"chase_interceptor": 0.75, "orbital_interceptor": 0.8, "laser_array": 0.95,
		"earth_missiles": 1.0}
const NEAR_M := 25.0
const FAR_M := 160.0
const FAR_SHARE := 0.45        # of the strength left at FAR_M and beyond
const TREMOR := 0.35           # strength of a full charge, as a share of the size

## Tests set this to false and call step().
var auto_step := true
var sfx := ArsenalSfx.new()

var _shake := ChaseShake.new()
var _probe := Camera3D.new()   # ChaseShake writes its offsets here
var _feed: FeedView            # the view's, if it has one
var _floor := 0.0
var _added := Vector2.ZERO
var _written := Vector2.ZERO
var _camera: Camera3D


## The view's shaker, made on first use.
static func of(node: Node) -> WeaponShake:
	var view := node.get_viewport()
	var found: WeaponShake = view.get_node_or_null(NODE)
	if found == null:
		found = WeaponShake.new()
		found.name = NODE
		var up := view.get_parent()
		while up != null and not up is FeedView:
			up = up.get_parent()
		found._feed = up as FeedView
		view.add_child(found)
	return found


## 0..1 for `weapon` landing `distance` metres from the camera; 0 for the rest.
static func strength(weapon: String, distance: float) -> float:
	var far := clampf(inverse_lerp(NEAR_M, FAR_M, distance), 0.0, 1.0)
	return float(SIZES.get(weapon, 0.0)) * lerpf(1.0, FAR_SHARE, far)


func _init() -> void:
	process_priority = 100     # after the mission has placed its camera


func _ready() -> void:
	add_child(sfx)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(_probe):
		_probe.free()


## An impact (or a big launch) at `at`.
func kick(weapon: String, at: Vector3) -> void:
	var camera := get_viewport().get_camera_3d()
	var s := strength(weapon, 0.0 if camera == null else camera.global_position.distance_to(at))
	if s <= 0.0 or not _fair():
		return
	_shake.add(s)
	sfx.play("rumble", linear_to_db(s))


## Holds a shake for this frame: a charge building, or a beam still burning.
func tremor(weapon: String, charge: float, share := TREMOR) -> void:
	_floor = maxf(_floor, float(SIZES.get(weapon, 0.0)) * clampf(charge, 0.0, 1.0) * share)


func _process(delta: float) -> void:
	if auto_step:
		step(delta)


func step(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	if camera != _camera:
		_camera = camera
		_added = Vector2.ZERO
	var fair := _fair()
	_shake.strength = maxf(_shake.strength, _floor if fair else 0.0)
	_floor = 0.0
	_shake.apply(_probe, delta, fair)
	# If someone else has set the offsets since our last frame, theirs are the
	# base; otherwise take our own last push back out.
	var now := Vector2(camera.h_offset, camera.v_offset)
	var base := now - _added if now.is_equal_approx(_written) else now
	_added = Vector2(_probe.h_offset, _probe.v_offset)
	camera.h_offset = base.x + _added.x
	camera.v_offset = base.y + _added.y
	_written = Vector2(camera.h_offset, camera.v_offset)


func _fair() -> bool:
	if is_instance_valid(_feed):
		return _feed.glitch.can_glitch()
	return GameState.flag("glitches") and not Link.is_blackout()
