class_name RunDressing
extends Node3D
## Scatters background dressing (art/Dressing.gd) along both sides of the road,
## on the terrain (RunTerrain), with crystal clusters beside some boulders. The
## canyon walls in RunTerrain replace the old hills and mesas. Never in the lanes.
## The same seed gives the same landscape every run.

const SEED := 4242


func build(level: RunLevel, from: float, to: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var road_edge := Tuning.RUN_LANES * Tuning.RUN_LANE_WIDTH * 0.5 + 1.5
	var d := from
	while d < to:
		for side: float in [-1.0, 1.0]:
			var kind: String = Dressing.KINDS[rng.randi() % Dressing.KINDS.size()]
			var x := side * (road_edge + Tuning.RUN_CRATE_X + rng.randf_range(0.0, 30.0))
			var at := d + rng.randf_range(-4.0, 4.0)
			_place(Dressing.make(kind, rng), level, at, x, rng)
			if kind == "boulder" and rng.randf() < Tuning.RUN_DRESSING_CRYSTAL_CHANCE:
				_place(Dressing.make("crystals", rng), level, at + 1.2, x - side * 1.6, rng)
		d += Tuning.RUN_DRESSING_STEP_M


func _place(piece: Node3D, level: RunLevel, distance: float, x: float,
		rng: RandomNumberGenerator) -> void:
	piece.position = Vector3(x, RunTerrain.height(level, x, distance), -distance)
	piece.rotation.y = rng.randf() * TAU
	add_child(piece)
