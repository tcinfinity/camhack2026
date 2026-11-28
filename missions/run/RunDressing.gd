class_name RunDressing
extends Node3D
## Scatters background dressing (art/Dressing.gd) along both sides of the road:
## small pieces near the road, hills and mesas further out. Never in the lanes.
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
			_place(Dressing.make(kind, rng), level, d + rng.randf_range(-4.0, 4.0), x, rng)
		if rng.randf() < Tuning.RUN_DRESSING_BIG_CHANCE:
			var big := "hill" if rng.randf() < 0.6 else "mesa"
			var side := -1.0 if rng.randf() < 0.5 else 1.0
			var x := side * rng.randf_range(45.0, 85.0)
			_place(Dressing.make(big, rng), level, d, x, rng)
		d += Tuning.RUN_DRESSING_STEP_M


func _place(piece: Node3D, level: RunLevel, distance: float, x: float,
		rng: RandomNumberGenerator) -> void:
	piece.position = Vector3(x, level.height_at(distance), -distance)
	piece.rotation.y = rng.randf() * TAU
	add_child(piece)
