extends Node3D
## A low-poly asteroid about 1 m across (scale it). `debris` makes a smaller
## grey metal chunk instead (climb-out debris).

const ROCK := Color("6b5a50")
const ROCK_DARK := Color("4a3c36")
const METAL := Color("8a8f99")

@export var debris := false


func _ready() -> void:
	if debris:
		var plate := BoxMesh.new()
		plate.size = Vector3(1.0, 0.25, 0.7)
		var p := LowPoly.part(plate, METAL)
		p.rotation = Vector3(0.6, 0.3, 0.9)
		add_child(p)
		var rod := BoxMesh.new()
		rod.size = Vector3(0.15, 0.9, 0.15)
		add_child(LowPoly.part(rod, METAL.darkened(0.3), Vector3(0.2, 0.1, 0.0)))
		return
	var body := SphereMesh.new()
	body.radius = 0.5
	body.height = 0.85
	body.radial_segments = 6
	body.rings = 3
	var lump := LowPoly.part(body, ROCK)
	lump.rotation = Vector3(0.4, 0.9, 0.2)
	add_child(lump)
	var knob := SphereMesh.new()
	knob.radius = 0.25
	knob.height = 0.4
	knob.radial_segments = 5
	knob.rings = 2
	add_child(LowPoly.part(knob, ROCK_DARK, Vector3(0.3, 0.15, 0.2)))
