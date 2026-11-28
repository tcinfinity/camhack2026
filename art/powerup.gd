extends Node3D
## Power-up crystal: a floating green octahedron that bobs and turns, so it
## never reads as ore (cyan clusters on the ground) or a command marker.

const GREEN := Color("8cf5b5")   # CB-001 power-up green
const SPIN := 1.5
const BOB_M := 0.2
const BOB_HZ := 0.8

var _t := 0.0
var _gem: Node3D


func _ready() -> void:
	var octa := SphereMesh.new()
	octa.radial_segments = 4
	octa.rings = 2
	octa.radius = 0.55
	octa.height = 1.4
	_gem = LowPoly.part(octa, GREEN, Vector3(0.0, 1.3, 0.0), 1.8)
	add_child(_gem)


func _process(delta: float) -> void:
	_t += delta
	_gem.rotation.y += SPIN * delta
	_gem.position.y = 1.3 + BOB_M * sin(_t * TAU * BOB_HZ)
