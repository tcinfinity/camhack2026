extends Node3D
## Road rock and falling asteroid (about 2.4 m across, 1.9 m tall): smooth dark
## domes (CB-001 §2, 09). Near-black basalt, as in the Ultra reference
## (docs/captures/feat-fx-graphics-quality-levels/0-reference.png), with a faint
## warm rim so the silhouette still reads against shadowed ground.

const ROCK := Color("141110")        # near-black basalt
const ROCK_LIGHT := Color("2b2421")  # the smaller stone beside it, a shade lighter
const RIM := 0.3


func _ready() -> void:
	var big := ArtKit.part(ArtKit.sphere(1.2, 1.9), ArtKit.material(ROCK, 0.75, 0.0, 0.0, RIM),
		Vector3(0.0, 0.7, 0.0))
	big.scale = Vector3(1.0, 0.95, 0.9)
	big.rotation = Vector3(0.15, 0.5, 0.1)
	add_child(big)
	var small := ArtKit.part(ArtKit.sphere(0.5, 0.8, 16), ArtKit.material(ROCK_LIGHT, 0.85, 0.0, 0.0, RIM),
		Vector3(0.8, 0.25, 0.45))
	add_child(small)
