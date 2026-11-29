class_name LaunchField
extends Node3D
## Debris (climb) and asteroids (field) flying at the rocket.
##
## Rocks are drawn LIVE (Earth tracks them). Each one is checked against the
## TRUE rocket once, as it crosses the rocket's plane (z = 0). Some are aimed
## near where the TRUE rocket is when they spawn, so the player has to steer
## under the delay.
##
## Rock: {node, pos: Vector3, radius, track, crossed, speed}.
##
## Asteroids come gently at first, then (LAUNCH_RAMP_S) faster and two at a time.
## Over the last LAUNCH_BLIND_S (demo: _DEMO_S; no crosshair) they keep closing up, each new one
## flies faster, and they come in threes.
##
## The asteroid field also times itself (it only steps while the game is not
## paused): over its last LAUNCH_MARS_APPROACH_S Houston calls Mars and the
## planet grows to MarsPlanet.END_RADIUS at MarsPlanet.END_POS, and spawning
## stops early enough that the sky is clear at the end. Scenery (nebula, distant
## rocks, dust) is cosmetic and stays outside the steering box.

const ASTEROID := preload("res://art/asteroid.tscn")
const DESPAWN_Z := 15.0

## "" (nothing spawns) | "debris" | "asteroids"
var mode := ""
var rocks: Array[Dictionary] = []
var rng := RandomNumberGenerator.new()
## Random rocks wait this long after the mode starts (the tutorial's calm start).
var hold_s := 0.0
## True once the Mars call has gone out (again after clear()).
var mars_called := false
var mars := MarsPlanet.new()

var _spawn_in := 0.0
var _t := 0.0   # seconds of asteroid field so far
var _length_s: float = Tuning.pick(Tuning.LAUNCH_FIELD_S, Tuning.LAUNCH_FIELD_DEMO_S)
var _approach_s: float = Tuning.pick(Tuning.LAUNCH_MARS_APPROACH_S, Tuning.LAUNCH_MARS_APPROACH_DEMO_S)
var _ramp_s: Vector2 = Tuning.pick(Tuning.LAUNCH_RAMP_S, Tuning.LAUNCH_RAMP_DEMO_S)
var _blind_s: float = Tuning.pick(Tuning.LAUNCH_BLIND_S, Tuning.LAUNCH_BLIND_DEMO_S)
var _scenery := SpaceScenery.new()


func _init() -> void:
	rng.seed = 2026
	add_child(_scenery)
	add_child(mars)
	_scenery.visible = false
	mars.visible = false


## Removes every rock (checkpoint restart).
func clear() -> void:
	for rock in rocks:
		_untrack(rock)
		rock["node"].queue_free()
	rocks.clear()
	_spawn_in = 0.0
	hold_s = 0.0
	_t = 0.0
	mars_called = false
	mars.approach(0.0)
	mars.visible = false
	_scenery.visible = false


## Where the distant scenery rocks are (tests).
func scenery_positions() -> PackedVector3Array:
	return _scenery.rock_positions


## One asteroid straight at (x, y) `distance` metres ahead (the tutorial's easy one).
func spawn_at(at: Vector2, distance: float, size: float) -> Dictionary:
	return _add_rock(Vector3(at.x, at.y, -distance), size, false)


## Mars side, every physics tick: spawn, move, and hit the TRUE rocket.
func step(dt: float, rocket: LaunchRocket) -> void:
	hold_s = maxf(hold_s - dt, 0.0)
	if mode == "asteroids":
		_step_approach(dt)
	if _spawning() and hold_s <= 0.0:
		_spawn_in -= dt
		if _spawn_in <= 0.0:
			_spawn_in += Tuning.LAUNCH_DEBRIS_EVERY if mode == "debris" \
				else _every()
			_spawn(rocket)
	for rock in rocks:
		var before: float = rock["pos"].z
		rock["pos"].z += speed_of(rock) * dt
		if not rock["crossed"] and before < 0.0 and rock["pos"].z >= 0.0:
			rock["crossed"] = true
			var reach: float = rock["radius"] + Tuning.LAUNCH_ROCKET_RADIUS
			if Vector2(rock["pos"].x, rock["pos"].y).distance_to(rocket.pos) < reach:
				rocket.damage()
	for i in range(rocks.size() - 1, -1, -1):
		if rocks[i]["pos"].z > DESPAWN_Z:
			_untrack(rocks[i])
			rocks[i]["node"].queue_free()
			rocks.remove_at(i)


func _step_approach(dt: float) -> void:
	_t += dt
	_scenery.visible = true
	_scenery.scroll(_t)
	mars.visible = true
	var left := _length_s - _t
	mars.approach(1.0 - clampf(left / _approach_s, 0.0, 1.0))
	if not mars_called and left <= _approach_s:
		mars_called = true
		Link.radio("launch_mars_ahead")


## 0 in the gentle first stretch of the field, 1 in the rush.
func _ramp() -> float:
	return clampf((_t - _ramp_s.x) / (_ramp_s.y - _ramp_s.x), 0.0, 1.0)


## 0 until the blind stretch, 1 by its last wave (spawning stops early).
func _surge() -> float:
	var waves_s := _blind_s \
		- (Tuning.LAUNCH_SPAWN_Z + DESPAWN_Z) / Tuning.LAUNCH_ROCK_SPEED_BLIND
	return clampf((_t - (_length_s - _blind_s)) / waves_s, 0.0, 1.0)


## Seconds between asteroid waves now.
func _every() -> float:
	var rushing := lerpf(Tuning.LAUNCH_ASTEROID_EVERY, Tuning.LAUNCH_ASTEROID_EVERY_PEAK, _ramp())
	return lerpf(rushing, Tuning.LAUNCH_ASTEROID_EVERY_BLIND, _surge())


## How fast a rock spawned now flies.
func _speed() -> float:
	return lerpf(Tuning.LAUNCH_ROCK_SPEED, Tuning.LAUNCH_ROCK_SPEED_BLIND, _surge())


## m/s towards the rocket.
static func speed_of(rock: Dictionary) -> float:
	return rock.get("speed", Tuning.LAUNCH_ROCK_SPEED)


## A rock spawned now would be past the rocket and gone before the field ends.
func _spawning() -> bool:
	if mode == "asteroids":
		return _t < _length_s - (Tuning.LAUNCH_SPAWN_Z + DESPAWN_Z) / _speed()
	return mode != ""


## Earth side, every frame: place the rocks (live) and track the near ones.
func update_view() -> void:
	for rock in rocks:
		var node: Node3D = rock["node"]
		node.position = rock["pos"]
		if "spin_axis" in node:
			node.rotate(node.spin_axis, node.spin_step)
		if rock["track"] < 0 and rock["pos"].z > -Tuning.LAUNCH_SPAWN_Z * 0.7:
			var d: float = rock["radius"] * 2.0
			rock["track"] = HUD.track(node, "hazard", "DEBRIS" if mode == "debris" else "ASTEROID",
				{"size": Vector3(d, d, d)})
		elif rock["track"] >= 0 and rock["crossed"]:
			_untrack(rock)


## Seconds until the next rock reaches the rocket's plane close enough to
## `near` (the displayed rocket) to matter. Rocks passing far off are ignored,
## so the field still glitches between close calls.
func next_arrival_in(near: Vector2) -> float:
	var best := INF
	for rock in rocks:
		if rock["crossed"]:
			continue
		var reach: float = rock["radius"] + Tuning.LAUNCH_ROCKET_RADIUS + Tuning.LAUNCH_GLITCH_NEAR_M
		if Vector2(rock["pos"].x, rock["pos"].y).distance_to(near) <= reach:
			best = minf(best, -rock["pos"].z / speed_of(rock))
	return best


func _spawn(rocket: LaunchRocket) -> void:
	var box := Tuning.LAUNCH_BOX
	var at := Vector2(rng.randf_range(-box.x, box.x), rng.randf_range(-box.y, box.y))
	if rng.randf() < Tuning.LAUNCH_AIM_SHARE:
		var spread := Tuning.LAUNCH_AIM_SPREAD
		at = rocket.pos + Vector2(rng.randf_range(-spread, spread), rng.randf_range(-spread, spread))
	_spawn_rock(at)
	if mode == "asteroids" and _ramp() >= Tuning.LAUNCH_PAIR_AT:
		var gap := Tuning.LAUNCH_PAIR_GAP_M
		var second := Vector2(at.x + (gap if at.x < 0.0 else -gap), rng.randf_range(-box.y, box.y))
		_spawn_rock(second)
		if _surge() >= Tuning.LAUNCH_TRIO_AT:
			_spawn_rock(_clear_of([at, second]))


## A spot in the box at least LAUNCH_PAIR_GAP_M from each of `others`.
func _clear_of(others: Array[Vector2]) -> Vector2:
	var box := Tuning.LAUNCH_BOX
	var best := Vector2.ZERO
	var best_gap := -1.0
	for i in 32:
		var c := Vector2(rng.randf_range(-box.x, box.x), rng.randf_range(-box.y, box.y))
		var gap := INF
		for other in others:
			gap = minf(gap, c.distance_to(other))
		if gap >= Tuning.LAUNCH_PAIR_GAP_M:
			return c
		if gap > best_gap:
			best_gap = gap
			best = c
	return best


func _spawn_rock(at: Vector2) -> void:
	var sizes := Tuning.LAUNCH_DEBRIS_SIZE if mode == "debris" else Tuning.LAUNCH_ASTEROID_SIZE
	var size := rng.randf_range(sizes.x, sizes.y)
	_add_rock(Vector3(at.x, at.y, -Tuning.LAUNCH_SPAWN_Z), size, mode == "debris")


func _add_rock(pos: Vector3, size: float, debris: bool) -> Dictionary:
	var node: Node3D = ASTEROID.instantiate()
	node.debris = debris
	node.scale = Vector3.ONE * size
	add_child(node)
	var rock := {"node": node, "pos": pos, "radius": size * 0.5, "track": -1, "crossed": false,
		"speed": Tuning.LAUNCH_ROCK_SPEED if debris else _speed()}
	node.position = pos
	rocks.append(rock)
	return rock


func _untrack(rock: Dictionary) -> void:
	if rock["track"] >= 0:
		HUD.untrack(rock["track"])
		rock["track"] = -1
