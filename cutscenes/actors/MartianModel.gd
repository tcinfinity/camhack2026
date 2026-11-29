class_name MartianModel
extends RefCounted
## A hostile martian: the model at `path` (art/enemies/, CB-004) once it is in
## the project, until then the Echo placeholder.


static func make(path: String) -> Node3D:
	if path != "" and ResourceLoader.exists(path):
		return (load(path) as PackedScene).instantiate()
	return EchoActor.new()
