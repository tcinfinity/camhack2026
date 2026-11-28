extends Node3D
## The launch rocket, nose up (+Y), about 5 m tall. `flame` (0..1) sets the
## exhaust length.

const BODY := Color("c9ccd4")
const ACCENT := Color("3e64a6")
const STRIPE := Color("ff5b5b")
const DARK := Color("2a2a30")
const FLAME := Color("ff8a3d")

var flame := 0.0: set = _set_flame

var _flame: Node3D


func _ready() -> void:
	var body := CylinderMesh.new()
	body.top_radius = 0.45
	body.bottom_radius = 0.5
	body.height = 3.4
	body.radial_segments = 8
	body.rings = 1
	add_child(LowPoly.part(body, BODY, Vector3(0.0, 2.0, 0.0)))
	var band := CylinderMesh.new()
	band.top_radius = 0.47
	band.bottom_radius = 0.48
	band.height = 0.3
	band.radial_segments = 8
	add_child(LowPoly.part(band, ACCENT, Vector3(0.0, 2.9, 0.0)))
	var nose := CylinderMesh.new()
	nose.top_radius = 0.02
	nose.bottom_radius = 0.45
	nose.height = 1.3
	nose.radial_segments = 8
	add_child(LowPoly.part(nose, BODY, Vector3(0.0, 4.35, 0.0)))
	var nozzle := CylinderMesh.new()
	nozzle.top_radius = 0.28
	nozzle.bottom_radius = 0.42
	nozzle.height = 0.4
	nozzle.radial_segments = 8
	add_child(LowPoly.part(nozzle, DARK, Vector3(0.0, 0.1, 0.0)))
	var fin := PrismMesh.new()
	fin.size = Vector3(0.9, 1.1, 0.08)
	for i in 3:
		var f := LowPoly.part(fin, STRIPE, Vector3.ZERO)
		var a := TAU * i / 3.0
		f.position = Vector3(sin(a) * 0.6, 0.75, cos(a) * 0.6)
		f.rotation.y = a + PI * 0.5
		add_child(f)
	var jet := CylinderMesh.new()
	jet.top_radius = 0.35
	jet.bottom_radius = 0.02
	jet.height = 1.0
	jet.radial_segments = 6
	_flame = LowPoly.part(jet, FLAME, Vector3.ZERO, 3.0)
	add_child(_flame)
	_set_flame(flame)


func _set_flame(v: float) -> void:
	flame = clampf(v, 0.0, 1.0)
	if _flame == null:
		return
	_flame.visible = flame > 0.02
	var length := lerpf(0.4, 3.2, flame)
	_flame.scale = Vector3(1.0, length, 1.0)
	_flame.position.y = -0.1 - length * 0.5
