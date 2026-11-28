class_name RunDressing
extends Node3D
## Scatters background dressing (art/Dressing.gd) along both sides of the road,
## on the terrain (RunTerrain), with crystal clusters beside some boulders. The
## canyon walls in RunTerrain replace the old hills and mesas. Never in the lanes.
## The same seed gives the same landscape every run.

const SEED := 4242


func build(level: RunLevel, from: float, to: float) -> void:
	_scatter(self, level, from, to, SEED)


## One more stretch of landscape as its own child, so it can be freed later.
func add_range(level: RunLevel, from: float, to: float) -> void:
	var stretch := Node3D.new()
	stretch.set_meta("to", to)
	add_child(stretch)
	_scatter(stretch, level, from, to, hash(Vector2(SEED, from)))


## Frees stretches that end before `before` metres (endless runs).
func prune(before: float) -> void:
	for child in get_children():
		if child.has_meta("to") and child.get_meta("to") < before:
			child.queue_free()


func _scatter(parent: Node3D, level: RunLevel, from: float, to: float, scatter_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = scatter_seed
	var road_edge := Tuning.RUN_LANES * Tuning.RUN_LANE_WIDTH * 0.5 + 1.5
	var d := from
	while d < to:
		for side: float in [-1.0, 1.0]:
			var kind: String = Dressing.KINDS[rng.randi() % Dressing.KINDS.size()]
			var x := side * (road_edge + Tuning.RUN_CRATE_X + rng.randf_range(0.0, 30.0))
			var at := d + rng.randf_range(-4.0, 4.0)
			_place(parent, Dressing.make(kind, rng), level, at, x, rng)
			if kind == "boulder" and rng.randf() < Tuning.RUN_DRESSING_CRYSTAL_CHANCE:
				_place(parent, Dressing.make("crystals", rng), level, at + 1.2, x - side * 1.6, rng)
		d += Tuning.RUN_DRESSING_STEP_M


func _place(parent: Node3D, piece: Node3D, level: RunLevel, distance: float, x: float,
		rng: RandomNumberGenerator) -> void:
	piece.position = Vector3(x, RunTerrain.height(level, x, distance), -distance)
	piece.rotation.y = rng.randf() * TAU
	parent.add_child(piece)
