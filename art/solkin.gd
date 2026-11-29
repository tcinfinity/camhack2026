extends Node3D
## A Solkin: a tall, slender figure (about 2.8 m) with a soft violet glow.
## Placeholder shapes; swap for a real model later.

const SKIN := Color("e6d3b3")
const GLOW := Color("b48cff")


func _ready() -> void:
	var body := PrismMesh.new()
	body.size = Vector3(0.7, 1.9, 0.45)
	add_child(LowPoly.part(body, SKIN, Vector3(0.0, 1.0, 0.0)))
	var head := SphereMesh.new()
	head.radial_segments = 4
	head.rings = 2
	head.radius = 0.28
	head.height = 0.75
	add_child(LowPoly.part(head, SKIN, Vector3(0.0, 2.35, 0.0)))
	var eye := BoxMesh.new()
	eye.size = Vector3(0.09, 0.05, 0.05)
	for x: float in [-0.1, 0.1]:
		add_child(LowPoly.part(eye, GLOW, Vector3(x, 2.38, 0.24), 3.0))
	var arm := BoxMesh.new()
	arm.size = Vector3(0.09, 1.3, 0.09)
	for side: float in [-1.0, 1.0]:
		var a := LowPoly.part(arm, SKIN, Vector3(side * 0.3, 1.25, 0.0))
		a.rotation.z = side * 0.18
		add_child(a)
	var halo := CylinderMesh.new()
	halo.top_radius = 0.75
	halo.bottom_radius = 0.75
	halo.height = 0.03
	halo.radial_segments = 8
	add_child(LowPoly.part(halo, GLOW, Vector3(0.0, 0.03, 0.0), 1.5))
