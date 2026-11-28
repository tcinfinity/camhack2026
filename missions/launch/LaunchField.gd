class_name LaunchField
extends Node3D
## Debris (climb) and asteroids (field) flying at the rocket.
##
## Rocks are drawn LIVE (Earth tracks them). Each one is checked against the
## TRUE rocket once, as it crosses the rocket's plane (z = 0). Some are aimed
## near where the TRUE rocket is when they spawn, so the player has to steer
## under the delay.
##
## Rock: {node, pos: Vector3, radius, track, crossed}.

const ASTEROID := preload("res://art/asteroid.tscn")
const DESPAWN_Z := 15.0

## "" (nothing spawns) | "debris" | "asteroids"
var mode := ""
var rocks: Array[Dictionary] = []
var rng := RandomNumberGenerator.new()
## Random rocks wait this long after the mode starts (the tutorial's calm start).
var hold_s := 0.0

var _spawn_in := 0.0


func _init() -> void:
	rng.seed = 2026


## Removes every rock (checkpoint restart).
func clear() -> void:
	for rock in rocks:
		_untrack(rock)
		rock["node"].queue_free()
	rocks.clear()
	_spawn_in = 0.0
	hold_s = 0.0


## One asteroid straight at (x, y) `distance` metres ahead (the tutorial's easy one).
func spawn_at(at: Vector2, distance: float, size: float) -> Dictionary:
	return _add_rock(Vector3(at.x, at.y, -distance), size, false)


## Mars side, every physics tick: spawn, move, and hit the TRUE rocket.
func step(dt: float, rocket: LaunchRocket) -> void:
	hold_s = maxf(hold_s - dt, 0.0)
	if mode != "" and hold_s <= 0.0:
		_spawn_in -= dt
		if _spawn_in <= 0.0:
			_spawn_in += Tuning.LAUNCH_DEBRIS_EVERY if mode == "debris" else Tuning.LAUNCH_ASTEROID_EVERY
			_spawn(rocket)
	for rock in rocks:
		var before: float = rock["pos"].z
		rock["pos"].z += Tuning.LAUNCH_ROCK_SPEED * dt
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


## Earth side, every frame: place the rocks (live) and track the near ones.
func update_view() -> void:
	for rock in rocks:
		var node: Node3D = rock["node"]
		node.position = rock["pos"]
		node.rotate_y(0.02)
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
			best = minf(best, -rock["pos"].z / Tuning.LAUNCH_ROCK_SPEED)
	return best


func _spawn(rocket: LaunchRocket) -> void:
	var box := Tuning.LAUNCH_BOX
	var at := Vector2(rng.randf_range(-box.x, box.x), rng.randf_range(-box.y, box.y))
	if rng.randf() < Tuning.LAUNCH_AIM_SHARE:
		var spread := Tuning.LAUNCH_AIM_SPREAD
		at = rocket.pos + Vector2(rng.randf_range(-spread, spread), rng.randf_range(-spread, spread))
	var sizes := Tuning.LAUNCH_DEBRIS_SIZE if mode == "debris" else Tuning.LAUNCH_ASTEROID_SIZE
	var size := rng.randf_range(sizes.x, sizes.y)
	_add_rock(Vector3(at.x, at.y, -Tuning.LAUNCH_SPAWN_Z), size, mode == "debris")


func _add_rock(pos: Vector3, size: float, debris: bool) -> Dictionary:
	var node: Node3D = ASTEROID.instantiate()
	node.debris = debris
	node.scale = Vector3.ONE * size
	add_child(node)
	var rock := {"node": node, "pos": pos, "radius": size * 0.5, "track": -1, "crossed": false}
	node.position = pos
	rocks.append(rock)
	return rock


func _untrack(rock: Dictionary) -> void:
	if rock["track"] >= 0:
		HUD.untrack(rock["track"])
		rock["track"] = -1
