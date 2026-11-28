extends Node3D
## Road rock (about 2.4 m across, 1.9 m tall): two flat-shaded low-poly lumps.

const ROCK := Color("4e2617")
const ROCK_LIGHT := Color("6a3520")


func _ready() -> void:
	var big := SphereMesh.new()
	big.radius = 1.2
	big.height = 1.9
	big.radial_segments = 6
	big.rings = 3
	var lump := LowPoly.part(big, ROCK, Vector3(0.0, 0.8, 0.0))
	lump.rotation = Vector3(0.2, 0.5, 0.1)
	add_child(lump)
	var small := SphereMesh.new()
	small.radius = 0.5
	small.height = 0.8
	small.radial_segments = 5
	small.rings = 2
	add_child(LowPoly.part(small, ROCK_LIGHT, Vector3(0.8, 0.3, 0.45)))
