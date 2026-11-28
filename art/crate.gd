extends Node3D
## Half-buried supply crate: grey box with a red stripe and glowing Lumenite
## crystals beside it. Sits beside the road, never in a lane.

const BOX := Color("9a9ca4")
const STRIPE := Color("ff5b5b")
const LUMENITE := Color("5ce1e6")


func _ready() -> void:
	var body := BoxMesh.new()
	body.size = Vector3(1.8, 1.1, 1.3)
	var crate := LowPoly.part(body, BOX, Vector3(0.0, 0.3, 0.0))
	crate.rotation = Vector3(0.12, 0.4, -0.15)   # tipped, half in the dirt
	add_child(crate)
	var band := BoxMesh.new()
	band.size = Vector3(1.84, 0.22, 1.34)
	crate.add_child(LowPoly.part(band, STRIPE, Vector3(0.0, 0.15, 0.0)))
	var shard := PrismMesh.new()
	shard.size = Vector3(0.3, 0.7, 0.3)
	for i in 3:
		var piece := LowPoly.part(shard, LUMENITE, Vector3(1.1 + 0.25 * i, 0.3, -0.3 + 0.3 * i), 1.2)
		piece.rotation.z = -0.3 + 0.3 * i
		add_child(piece)
