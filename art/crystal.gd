extends Node3D
## Lumenite ore: a small cluster of glowing cyan crystals that turns slowly.

const LUMENITE := Color("5ce1e6")
const SPIN := 1.2  # radians per second


func _ready() -> void:
	var tall := PrismMesh.new()
	tall.size = Vector3(0.45, 1.1, 0.45)
	add_child(LowPoly.part(tall, LUMENITE, Vector3(0.0, 0.75, 0.0), 1.2))
	var short := PrismMesh.new()
	short.size = Vector3(0.35, 0.7, 0.35)
	var left := LowPoly.part(short, LUMENITE, Vector3(-0.3, 0.55, 0.1), 1.2)
	left.rotation.z = 0.35
	add_child(left)
	var right := LowPoly.part(short, LUMENITE, Vector3(0.3, 0.5, -0.1), 1.2)
	right.rotation.z = -0.4
	add_child(right)


func _process(delta: float) -> void:
	rotate_y(SPIN * delta)
