extends Node3D
## Lumenite ore: a small cluster of glowing cyan crystals (about 0.9 m tall)
## that turns slowly, so it never reads as a flat command marker.

const LUMENITE := ArtKit.CRYSTAL
const SPIN := 0.6  # radians per second
const GLOW := ArtKit.CRYSTAL_GLOW
const SIZE := 0.75


func _ready() -> void:
	var tall := PrismMesh.new()
	tall.size = Vector3(0.45, 1.1, 0.45)
	add_child(LowPoly.part(tall, LUMENITE, Vector3(0.0, 0.75, 0.0), GLOW))
	var short := PrismMesh.new()
	short.size = Vector3(0.35, 0.7, 0.35)
	var left := LowPoly.part(short, LUMENITE, Vector3(-0.3, 0.55, 0.1), GLOW)
	left.rotation.z = 0.35
	add_child(left)
	var right := LowPoly.part(short, LUMENITE, Vector3(0.3, 0.5, -0.1), GLOW)
	right.rotation.z = -0.4
	add_child(right)


func _enter_tree() -> void:
	scale = Vector3.ONE * SIZE


func _process(delta: float) -> void:
	rotate_y(SPIN * delta)
