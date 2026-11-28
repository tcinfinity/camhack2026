extends Node3D
## Launch pad on Earth: concrete slab, a service tower and dusty ground.

const GROUND := Color("8a7f70")
const CONCRETE := Color("9a9ca4")
const TOWER := Color("c9ccd4")
const STRIPE := Color("ff5b5b")


func _ready() -> void:
	var ground := PlaneMesh.new()
	ground.size = Vector2(600.0, 600.0)
	add_child(LowPoly.part(ground, GROUND, Vector3(0.0, -0.3, 0.0)))
	var slab := BoxMesh.new()
	slab.size = Vector3(8.0, 0.6, 8.0)
	add_child(LowPoly.part(slab, CONCRETE, Vector3.ZERO))
	var leg := BoxMesh.new()
	leg.size = Vector3(0.5, 7.0, 0.5)
	for x: float in [-3.4, -2.2]:
		for z: float in [-0.6, 0.6]:
			add_child(LowPoly.part(leg, TOWER, Vector3(x, 3.8, z)))
	var bar := BoxMesh.new()
	bar.size = Vector3(1.7, 0.25, 1.7)
	for i in 4:
		add_child(LowPoly.part(bar, STRIPE if i % 2 == 0 else TOWER, Vector3(-2.8, 1.5 + i * 1.7, 0.0)))
	var arm := BoxMesh.new()
	arm.size = Vector3(1.8, 0.2, 0.3)
	add_child(LowPoly.part(arm, TOWER, Vector3(-1.4, 5.2, 0.0)))
