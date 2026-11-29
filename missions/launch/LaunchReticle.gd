class_name LaunchReticle
extends Node3D
## The targeting crosshair: where the commands already sent will take the ship
## (if a held key were let go now). White holding still, yellow while the ship is
## on its way, green once it is inside, red when that path meets an asteroid.
## Launch calls update() every frame.

const WHITE := Color(0.95, 0.97, 1.0)
const YELLOW := Color(1.0, 0.85, 0.2)
const GREEN := Color(0.35, 1.0, 0.5)
const RED := Color(1.0, 0.25, 0.2)
const STEP_S := 1.0 / 60.0    # the physics tick, so the prediction is exact
const RING_SEGMENTS := 32
const THICK := 0.045

## "idle" | "moving" | "inside" | "blocked"
var state := "idle"
## The rock that makes it red; {} when none does.
var blocking := {}
## Where the ship will come to rest, in the steering box.
var target := Vector2.ZERO

var _material := StandardMaterial3D.new()
var _green_left := 0.0
var _was_moving := false


func _init() -> void:
	name = "Reticle"
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.no_depth_test = true    # never hidden behind the ship
	_material.render_priority = 10
	_material.disable_fog = true
	var mesh := MeshInstance3D.new()
	mesh.mesh = _crosshair()
	mesh.material_override = _material
	add_child(mesh)


## `rocket` is the ship as it is, `shown` as the picture has it, `sent` is
## Link.in_flight_commands() and `rocks` the field's.
func update(rocket: LaunchRocket, shown: Vector2, sent: Array, delay: float,
		rocks: Array[Dictionary], dt: float) -> void:
	var steering := sent.any(func(e: Dictionary) -> bool: return e["cmd"].get("type", "") == "axis")
	var moving := steering or rocket.axis != Vector2.ZERO or not rocket.vel.is_zero_approx()
	var path := predict(rocket, sent, delay)
	target = path[-1]
	position = Vector3(target.x, target.y, 0.0)
	_green_left = Tuning.LAUNCH_RETICLE_GREEN_S if _was_moving and not moving \
		else maxf(_green_left - dt, 0.0)
	_was_moving = moving
	blocking = _blocker(path, rocks)
	if not blocking.is_empty():
		state = "blocked"
	elif moving:
		state = "inside" if shown.distance_to(target) <= Tuning.LAUNCH_RETICLE_INSIDE_M else "moving"
	else:
		state = "inside" if _green_left > 0.0 else "idle"
	_material.albedo_color = colour()


func colour() -> Color:
	return {"moving": YELLOW, "inside": GREEN, "blocked": RED}.get(state, WHITE)


## The ship's position every STEP_S from now until it rests: each command applies
## when it arrives; a key still held at the end is let go one `delay` from now.
static func predict(rocket: LaunchRocket, sent: Array, delay: float) -> PackedVector2Array:
	var ship := LaunchRocket.new()
	ship.launched = true
	ship.pos = rocket.pos
	ship.vel = rocket.vel
	ship.axis = rocket.axis
	var waiting := sent.duplicate()
	var release := delay
	for e: Dictionary in sent:
		release = maxf(release, e["remaining"])
	var path := PackedVector2Array([ship.pos])
	var t := 0.0
	while true:
		while not waiting.is_empty() and waiting[0]["remaining"] <= t:
			ship.apply(waiting.pop_front()["cmd"])
		if t >= release:
			ship.axis = Vector2.ZERO
			if waiting.is_empty() and ship.vel.is_zero_approx():
				break
		ship.step(STEP_S)
		t += STEP_S
		path.append(ship.pos)
	return path


## A rock will meet the ship somewhere along that path.
static func _blocked(path: PackedVector2Array, rocks: Array[Dictionary]) -> bool:
	return not _blocker(path, rocks).is_empty()


## The first such rock; {} if none.
static func _blocker(path: PackedVector2Array, rocks: Array[Dictionary]) -> Dictionary:
	for rock in rocks:
		if rock["crossed"]:
			continue
		var pos: Vector3 = rock["pos"]
		var t := -pos.z / LaunchField.speed_of(rock)
		if t < 0.0 or t > Tuning.LAUNCH_RETICLE_LOOK_S:
			continue
		var there := path[mini(roundi(t / STEP_S), path.size() - 1)]
		if there.distance_to(Vector2(pos.x, pos.y)) < float(rock["radius"]) + Tuning.LAUNCH_ROCKET_RADIUS:
			return rock
	return {}


## A ring with four ticks, open in the middle.
static func _crosshair() -> ArrayMesh:
	var r := Tuning.LAUNCH_RETICLE_RADIUS
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in RING_SEGMENTS:
		var a := Vector2.from_angle(TAU * i / RING_SEGMENTS) * r
		var b := Vector2.from_angle(TAU * (i + 1) / RING_SEGMENTS) * r
		_quad(st, a, b)
	for dir: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		_quad(st, dir * r * 0.45, dir * r * 1.5)
	return st.commit()


static func _quad(st: SurfaceTool, a: Vector2, b: Vector2) -> void:
	var side := (b - a).orthogonal().normalized() * THICK * 0.5
	for v: Vector2 in [a - side, b - side, b + side, a - side, b + side, a + side]:
		st.add_vertex(Vector3(v.x, v.y, 0.0))
