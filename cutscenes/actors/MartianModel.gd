class_name MartianModel
extends RefCounted
## A hostile martian: the model at `path` (art/enemies/, CB-004) once it is in
## the project, until then the Echo placeholder. Either way it stands on its
## origin, faces +Z and is EchoActor.HEIGHT tall, so a cutscene's positions,
## yaws and scales hold for both.

const Pose := preload("res://cutscenes/actors/MartianPose.gd")


## `height` is the model's own height in metres; `turn` the degrees about Y that
## make it face +Z, `pose` one of MartianPose.POSES ("" = as it was rigged).
static func make(path: String, height := EchoActor.HEIGHT, turn := 0.0, pose := "") -> Node3D:
	if path == "" or not ResourceLoader.exists(path):
		return EchoActor.new()
	var model: Node3D = (load(path) as PackedScene).instantiate()
	var pivot := Node3D.new()
	pivot.rotation_degrees.y = turn
	pivot.scale = Vector3.ONE * (EchoActor.HEIGHT / maxf(height, 0.1))
	pivot.add_child(model)
	# Bones only take a pose once on stage: set earlier, the skin stays at rest.
	model.ready.connect(Pose.apply.bind(model, pose), CONNECT_ONE_SHOT)
	var root := Node3D.new()
	root.add_child(pivot)
	return root
