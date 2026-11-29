class_name MartianModel
extends RefCounted
## A hostile martian: the model at `path` (art/enemies/, CB-004) once it is in
## the project, until then the Echo placeholder. Either way it stands on its
## origin, faces +Z and is EchoActor.HEIGHT tall, so a cutscene's positions,
## yaws and scales hold for both.


## `height` is the model's own height in metres; `turn` the degrees about Y that
## make it face +Z.
static func make(path: String, height := EchoActor.HEIGHT, turn := 0.0) -> Node3D:
	if path == "" or not ResourceLoader.exists(path):
		return EchoActor.new()
	var model: Node3D = (load(path) as PackedScene).instantiate()
	var pivot := Node3D.new()
	pivot.rotation_degrees.y = turn
	pivot.scale = Vector3.ONE * (EchoActor.HEIGHT / maxf(height, 0.1))
	pivot.add_child(model)
	var root := Node3D.new()
	root.add_child(pivot)
	return root
