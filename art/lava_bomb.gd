extends Node3D
## A glowing lava bomb thrown by the volcano (about 1.6 m across).

const LAVA := Color("ff8a3d")
const CRUST := Color("4e2617")


func _ready() -> void:
	var core := SphereMesh.new()
	core.radius = 0.8
	core.height = 1.6
	core.radial_segments = 6
	core.rings = 3
	add_child(LowPoly.part(core, LAVA, Vector3.ZERO, 3.0))
	var crust := BoxMesh.new()
	crust.size = Vector3(0.9, 0.5, 0.9)
	var plate := LowPoly.part(crust, CRUST, Vector3(0.2, 0.5, 0.1))
	plate.rotation = Vector3(0.4, 0.7, 0.2)
	add_child(plate)
