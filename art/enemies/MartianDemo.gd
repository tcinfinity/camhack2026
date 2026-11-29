extends Node3D
## Look demo for a small crowd of the rigged martian under MarsEnvironment.
## Run: tools/godot.sh --path . art/enemies/MartianDemo.tscn
## Capture: ... -- --capture=out/martians.png --capture-after=3

const MARTIAN := preload("res://art/enemies/martian/martian.tscn")


func _ready() -> void:
	var env := MarsEnvironment.new()
	add_child(env)
	env.apply_tier(Tuning.CAMERA_TIERS.size())

	var ground := PlaneMesh.new()
	ground.size = Vector2(200.0, 200.0)
	add_child(ArtKit.part(ground, ArtKit.material(Color("a8603f"), 0.95)))

	for i in 5:
		var martian: Node3D = MARTIAN.instantiate()
		martian.position = Vector3((i - 2) * 1.9, 0.0, absf(i - 2) * 0.9)
		martian.rotation.y = PI  # it faces +Z; turn it to the camera
		add_child(martian)

	# Looking +Z, so the low sun is behind the camera and lights their fronts.
	var cam := Camera3D.new()
	cam.fov = 45.0
	add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 2.4, -9.0), Vector3(0.0, 1.2, 0.0))
	cam.current = true
