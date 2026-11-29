extends Node
## Look demo for the chase pursuer (CB-004): the Run's camera turned to look back
## down the road at the rover and the boss behind it, through the feed.
## Run: tools/godot.sh --path . art/enemies/PursuerDemo.tscn
## Capture: ... -- --capture=out/pursuer.png --capture-after=3 [--pursuer-mk1] [--pursuer-far]

const ROVER := preload("res://art/rover.tscn")


func _ready() -> void:
	GameState.camera_tier = 1 if GameState.has_arg("--pursuer-mk1") else 4
	var feed := FeedView.new()
	add_child(feed)
	var world := feed.world
	var env := MarsEnvironment.new()
	world.add_child(env)

	var ground := PlaneMesh.new()
	ground.size = Vector2(400.0, 400.0)
	world.add_child(ArtKit.part(ground, ArtKit.material(Color("a8603f"), 0.95)))
	var road := BoxMesh.new()
	road.size = Vector3(Tuning.RUN_LANE_WIDTH * Tuning.RUN_LANES, 0.02, 200.0)
	world.add_child(ArtKit.part(road, ArtKit.material(Color("7a432e"), 0.9), Vector3(0, 0.01, 0)))

	world.add_child(ROVER.instantiate())
	var pursuer := Pursuer.new()
	# One lane over, so the rover does not hide its legs.
	pursuer.position = Vector3(Tuning.RUN_LANE_WIDTH, 0.0,
			22.0 if GameState.has_arg("--pursuer-far") else 7.0)
	world.add_child(pursuer)

	var cam := Camera3D.new()
	cam.fov = Tuning.RUN_CAM_FOV
	world.add_child(cam)
	cam.look_at_from_position(Vector3(0.0, Tuning.RUN_CAM_HEIGHT, -Tuning.RUN_CAM_BACK),
			Vector3(0.0, 0.0, Tuning.RUN_CAM_LOOK_AHEAD))
	cam.current = true
