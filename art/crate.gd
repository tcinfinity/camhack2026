extends Node3D
## Half-buried supply crate: rounded grey metal box with a red stripe and
## glowing Lumenite crystals beside it. Sits beside the road, never in a lane.

const BOX := Color("9a9ca4")
const STRIPE := Color("ff5b5b")
const LUMENITE := ArtKit.CRYSTAL


func _ready() -> void:
	var crate := ArtKit.part(ArtKit.rounded_box(Vector3(1.8, 1.1, 1.3), 0.1),
		ArtKit.material(BOX, 0.5, 0.35, 0.0, 0.3), Vector3(0.0, 0.3, 0.0))
	crate.rotation = Vector3(0.12, 0.4, -0.15)   # tipped, half in the dirt
	add_child(crate)
	crate.add_child(ArtKit.part(ArtKit.rounded_box(Vector3(1.84, 0.22, 1.34), 0.06),
		ArtKit.material(STRIPE, 0.6), Vector3(0.0, 0.15, 0.0)))
	var shard := PrismMesh.new()
	shard.size = Vector3(0.3, 0.7, 0.3)
	for i in 3:
		var piece := LowPoly.part(shard, LUMENITE, Vector3(1.1 + 0.25 * i, 0.3, -0.3 + 0.3 * i), ArtKit.CRYSTAL_GLOW)
		piece.rotation.z = -0.3 + 0.3 * i
		add_child(piece)
