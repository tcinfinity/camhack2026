class_name Pursuer
extends Node3D
## CB-004 §2: the chase pursuer, the sculpted Martian boss. The origin is on the
## ground between its feet and it faces -Z, the way the road runs.
##
## The caller moves the node; `set_speed` says how fast it is moving and `play`
## picks "walk", "run" or "idle". The skeleton (built by tools/blender/
## build_boss.py) is posed here: each foot follows a path that moves back at
## exactly the ground speed while planted, and the leg is solved to reach it, so
## the feet do not slide at any speed.

const MODEL := preload("res://art/enemies/martian_boss_game.glb")
const HEIGHT := 2.4
const GAITS: Array[String] = ["idle", "walk", "run"]
const BLEND_S := 0.25   # between gaits
const EYE_LIGHT := Color("ff3a1e")
## Per quality, Low .. Ultra: [energy, range m].
const EYE_LIGHTS: Array = [[0.0, 0.0], [0.5, 2.5], [0.8, 3.2], [1.1, 4.0]]

# Gait shape. Lengths are in the model's own metres (it is 3.09 tall before
# scaling to HEIGHT), angles in radians, `cadence` in strides (two steps) per
# second as base + per_mps * speed. `duty` is the most of a stride a foot spends
# on the road; `reach` the longest it travels while there.
const WALK := {"cadence": 0.6, "per_mps": 0.45, "duty": 0.62, "reach": 1.05, "ahead": 0.5,
	"lift": 0.24, "crouch": 0.17, "bob": 0.05, "lean": 0.06, "twist": 0.10, "sway": 0.06,
	"arm": 0.40, "arm_fwd": 0.0, "elbow": 0.30, "elbow_swing": 0.15, "heel": 0.55}
const RUN := {"cadence": 1.7, "per_mps": 0.07, "duty": 0.42, "reach": 1.15, "ahead": 0.42,
	"lift": 0.75, "crouch": 0.18, "bob": 0.11, "lean": 0.55, "twist": 0.18, "sway": 0.04,
	"arm": 0.95, "arm_fwd": 0.20, "elbow": 1.15, "elbow_swing": 0.35, "heel": 0.80}

## "idle", "walk" or "run"; set it with play().
var gait := "run"
## Ground speed in m/s; set it with set_speed().
var speed: float = Tuning.RUN_SPEEDS[1]
## 0 stands still whatever the gait; 1 is normal.
@export var pace := 1.0

var _skeleton: Skeleton3D
var _scale := 1.0       # model metres to metres
var _bone := {}         # name -> index
var _rest := {}         # name -> joint position at rest, model space (faces +Z)
var _phase := 0.0       # 0..1 through a stride; the left foot lands at 0
var _clock := 0.0
var _move := 1.0        # 0 standing .. 1 moving
var _run := 1.0         # 0 walk .. 1 run
var _duty := 0.4
var _planted := {"l": true, "r": true}
var _eye_light := OmniLight3D.new()


func _init() -> void:
	var model: Node3D = MODEL.instantiate()
	var box := AABB()
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		box = mesh.get_aabb() if box.size == Vector3.ZERO else box.merge(mesh.get_aabb())
	_scale = HEIGHT / box.size.y
	model.scale = Vector3.ONE * _scale
	model.rotation.y = PI  # the sculpt faces +Z
	model.position.y = -box.position.y * _scale
	add_child(model)
	_skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	for i in _skeleton.get_bone_count():
		var id := _skeleton.get_bone_name(i)
		_bone[id] = i
		_rest[id] = _skeleton.get_bone_global_rest(i).origin
	_add_eye_light(model)


func _ready() -> void:
	animate(0.0)


func _enter_tree() -> void:
	if not GameState.camera_tier_changed.is_connected(_on_look_changed):
		GameState.camera_tier_changed.connect(_on_look_changed)
	set_quality(GraphicsSettings.level())


func _exit_tree() -> void:
	if GameState.camera_tier_changed.is_connected(_on_look_changed):
		GameState.camera_tier_changed.disconnect(_on_look_changed)


func _on_look_changed(_tier: int) -> void:
	set_quality(GraphicsSettings.level())


## The eye light for graphics quality `q`.
func set_quality(q: int) -> void:
	var look: Array = EYE_LIGHTS[clampi(q, 0, EYE_LIGHTS.size() - 1)]
	_eye_light.light_energy = look[0]
	_eye_light.omni_range = maxf(look[1], 0.1)
	_eye_light.visible = float(look[0]) > 0.0


func _add_eye_light(model: Node3D) -> void:
	var eyes := model.find_child("Eyes", true, false) as MeshInstance3D
	var at := Vector3(0.0, HEIGHT * 0.88, -0.25)
	if eyes != null:
		at = model.transform * eyes.get_aabb().get_center() + Vector3(0.0, 0.0, -0.3)
	_eye_light.name = "EyeLight"
	_eye_light.light_color = EYE_LIGHT
	_eye_light.omni_attenuation = 1.5
	_eye_light.shadow_enabled = false
	_eye_light.position = at
	_eye_light.set_meta(GraphicsQuality.MANAGED, true)   # set_quality does it
	add_child(_eye_light)


func play(id: String) -> void:
	if id in GAITS:
		gait = id


func set_speed(m_per_s: float) -> void:
	speed = maxf(m_per_s, 0.0)


func _process(delta: float) -> void:
	animate(delta)


## True while that foot ("l" or "r") is on the road.
func planted(side: String) -> bool:
	return _planted[side]


## How far through a stride, 0..1; the left foot lands at 0.
func phase() -> float:
	return _phase


## Where a bone's joint is now, in this node's space.
func bone_position(id: String) -> Vector3:
	var model: Node3D = get_child(0)
	var xf := Transform3D.IDENTITY
	var node: Node3D = _skeleton
	while node != model:
		xf = node.transform * xf
		node = node.get_parent()
	return model.transform * (xf * _skeleton.get_bone_global_pose(_bone[id]).origin)


## Advances the gait by `delta` seconds and poses the skeleton.
func animate(delta: float) -> void:
	var moving := gait != "idle" and pace > 0.0
	_move = move_toward(_move, 1.0 if moving else 0.0, delta / BLEND_S)
	if moving:
		_run = move_toward(_run, 1.0 if gait == "run" else 0.0, delta / BLEND_S)
	var g := {}
	for key: String in WALK:
		g[key] = lerpf(WALK[key], RUN[key], _run)
	var ground := speed * pace / _scale   # model metres per second
	var cadence: float = g["cadence"] + g["per_mps"] * speed * pace
	_duty = minf(g["duty"], g["reach"] * cadence / maxf(ground, 0.01))
	_clock += delta
	if _move > 0.0:
		_phase = fposmod(_phase + delta * cadence, 1.0)
	var stride := ground * _duty / cadence   # how far a planted foot travels
	_pose_trunk(g)
	_pose_leg("l", _phase, g, stride)
	_pose_leg("r", fposmod(_phase + 0.5, 1.0), g, stride)
	_pose_arm("l", 1.0, g)
	_pose_arm("r", -1.0, g)


func _pose_trunk(g: Dictionary) -> void:
	var m := _move
	var turn := cos(TAU * _phase)                     # 1 as the left foot lands
	var dip := cos(2.0 * TAU * (_phase - _duty * 0.5))  # 1 at the middle of each step on the road
	# A walker vaults over the planted leg; a runner sinks onto it.
	var bob: float = g["bob"] * dip * lerpf(1.0, -1.0, _run)
	var breathe := sin(_clock * 1.7) * (1.0 - m)
	var lean: float = g["lean"] * m
	var hips: int = _bone["hips"]
	_skeleton.set_bone_pose_position(hips, _rest["hips"] + Vector3(
			g["sway"] * m * sin(TAU * _phase), (bob - g["crouch"]) * m + breathe * 0.008, 0.0))
	var twist: float = g["twist"] * m * turn
	_rotate("hips", Vector3(lean * 0.35, -twist * 0.5, 0.0))
	_rotate("spine", Vector3(lean * 0.35 - 0.03 * m * dip, twist * 0.7, 0.0))
	_rotate("chest", Vector3(lean * 0.30 + breathe * 0.02, twist * 0.8, 0.0))
	# The head stays level and on the rover.
	_rotate("neck", Vector3(-lean * 0.45, -twist * 0.6, 0.0))
	_rotate("head", Vector3(-lean * 0.35 + 0.04 * m * dip, -twist * 0.4, 0.0))


## `side_sign` is +1 for the left arm, which swings back as the left foot lands.
func _pose_arm(side: String, side_sign: float, g: Dictionary) -> void:
	var swing := side_sign * cos(TAU * _phase)   # +1 fully back
	var back: float = (g["arm"] * swing - g["arm_fwd"]) * _move
	var elbow: float = (g["elbow"] - g["elbow_swing"] * swing) * _move
	_rotate("upper_arm_" + side, Vector3(back, 0.0, side_sign * 0.10 * _move))
	_rotate("forearm_" + side, Vector3(-elbow, 0.0, 0.0))
	_rotate("hand_" + side, Vector3(-elbow * 0.2, 0.0, 0.0))


## Puts the toe joint on its path and solves thigh and shin to get it there.
## Legs only bend in the plane they run in (about X).
func _pose_leg(side: String, p: float, g: Dictionary, stride: float) -> void:
	var thigh := "thigh_" + side
	var shin := "shin_" + side
	var foot := "foot_" + side
	var toe := "toe_" + side
	var home: Vector3 = _rest[toe]
	var front: float = stride * g["ahead"]
	var z := 0.0       # ahead of the rest stance
	var y := 0.0       # above the road
	var heel := 0.0    # pitch of the metatarsus: + lifts the hock
	var down := p < _duty
	if down:
		var u := p / _duty
		z = front - stride * u
		heel = lerpf(-0.10, g["heel"], u * u)
	else:
		var u := (p - _duty) / (1.0 - _duty)
		# Leaves and meets the road moving with it, so neither end snaps.
		var tangent := -minf(stride * (1.0 - _duty) / _duty, 1.2)
		z = _hermite(front - stride, front, tangent, tangent, u)
		y = g["lift"] * sin(PI * pow(u, 0.75))
		heel = lerpf(g["heel"], -0.10, smoothstep(0.0, 1.0, u)) + 0.7 * sin(PI * u)
	_planted[side] = down or _move <= 0.0
	z *= _move
	y *= _move
	heel *= _move
	var target := Vector3(home.x, home.y + y, home.z + z)

	var hips := _skeleton.get_bone_global_pose(_bone["hips"])
	var hip_rest: Vector3 = _rest[thigh] - _rest["hips"]
	var local := hips.affine_inverse() * target - hip_rest   # from the hip joint
	var pitch := hips.basis.get_euler().x
	# the metatarsus, then where that puts the hock
	var meta: Vector3 = _rest[toe] - _rest[foot]
	var hock := local - meta.rotated(Vector3.RIGHT, heel - pitch)
	var upper: Vector3 = _rest[shin] - _rest[thigh]
	var lower: Vector3 = _rest[foot] - _rest[shin]
	var a := Vector2(upper.y, upper.z)
	var b := Vector2(lower.y, lower.z)
	var to := Vector2(hock.y, hock.z)
	var reach := clampf(to.length(), absf(a.length() - b.length()) + 0.001, a.length() + b.length() - 0.001)
	to = to.normalized() * reach
	var bend := acos(clampf((a.length_squared() + reach * reach - b.length_squared())
			/ (2.0 * a.length() * reach), -1.0, 1.0))
	var thigh_way := to.angle() - bend             # the knee points ahead
	var knee := Vector2.from_angle(thigh_way) * a.length()
	var t := wrapf(thigh_way - a.angle(), -PI, PI)
	var s := wrapf((to - knee).angle() - b.angle() - t, -PI, PI)
	var f := heel - pitch - t - s
	_rotate(thigh, Vector3(t, 0.0, 0.0))
	_rotate(shin, Vector3(s, 0.0, 0.0))
	_rotate(foot, Vector3(f, 0.0, 0.0))
	# Toes flat while planted, curled under in the swing.
	var curl := 0.0 if down else 0.5 * sin(PI * (p - _duty) / (1.0 - _duty)) * _move
	_rotate(toe, Vector3(curl - heel, 0.0, 0.0))


static func _hermite(from: float, to: float, out: float, into: float, u: float) -> float:
	var u2 := u * u
	var u3 := u2 * u
	return (2.0 * u3 - 3.0 * u2 + 1.0) * from + (u3 - 2.0 * u2 + u) * out \
			+ (-2.0 * u3 + 3.0 * u2) * to + (u3 - u2) * into


func _rotate(id: String, euler: Vector3) -> void:
	_skeleton.set_bone_pose_rotation(_bone[id], Quaternion.from_euler(euler))
