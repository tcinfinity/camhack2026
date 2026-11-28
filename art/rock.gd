extends Node3D
## Road rock (about 2.4 m across, 1.9 m tall): smooth dark domes (CB-001 §2, 09).

const ROCK := ArtKit.BOULDER
const ROCK_LIGHT := Color("54403a")


func _ready() -> void:
	var big := ArtKit.part(ArtKit.sphere(1.2, 1.9), ArtKit.material(ROCK, 0.85, 0.0, 0.0, 0.25),
		Vector3(0.0, 0.7, 0.0))
	big.scale = Vector3(1.0, 0.95, 0.9)
	big.rotation = Vector3(0.15, 0.5, 0.1)
	add_child(big)
	var small := ArtKit.part(ArtKit.sphere(0.5, 0.8, 16), ArtKit.material(ROCK_LIGHT, 0.9),
		Vector3(0.8, 0.25, 0.45))
	add_child(small)
