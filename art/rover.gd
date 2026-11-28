extends Node3D
## The rover (CB-001 §2): rounded light body #C7CCD6 with a warm rim light, dark
## solar deck, mast with camera head, glowing red tail light, six wheels.
## Built in _init so the parts exist as soon as the scene is instantiated (Run's
## predictor ghost restyles the direct children straight away).

const BODY := ArtKit.ROVER
const DECK := Color("dfe2e8")
const TRIM := Color("2c3346")
const PANEL := Color("27324f")
const TYRE := Color("221e1d")
const HUB := Color("8e939c")
const TAIL := Color("ff4a4a")


func _init() -> void:
	# a faint self-light stands in for fill light: the sun is behind the rover
	var body := ArtKit.material(BODY, 0.45, 0.1, 0.12, 0.6)
	var trim := ArtKit.material(TRIM, 0.6, 0.2)
	_add("Chassis", ArtKit.rounded_box(Vector3(1.75, 0.6, 2.3), 0.14), body, Vector3(0, 0.78, 0))
	_add("Trim", ArtKit.rounded_box(Vector3(1.79, 0.07, 2.34), 0.03), trim, Vector3(0, 1.06, 0))
	_add("Deck", ArtKit.rounded_box(Vector3(1.85, 0.08, 2.05), 0.04),
		ArtKit.material(DECK, 0.5, 0.05, 0.0, 0.4), Vector3(0, 1.12, 0))
	_add("SolarPanel", ArtKit.rounded_box(Vector3(1.55, 0.04, 1.65), 0.02),
		ArtKit.material(PANEL, 0.25, 0.55), Vector3(0, 1.17, 0.05))
	_add("Mast", ArtKit.cylinder(0.06, 0.95, 12), body, Vector3(0, 1.62, -0.7))
	_add("Head", ArtKit.rounded_box(Vector3(0.75, 0.22, 0.28), 0.08), body, Vector3(0, 2.12, -0.7))
	_add("TailLight", ArtKit.rounded_box(Vector3(0.45, 0.13, 0.05), 0.03),
		ArtKit.material(TAIL, 0.4, 0.0, 3.0), Vector3(0.4, 0.8, 1.16))
	var tyre := ArtKit.material(TYRE, 0.95)
	var hub := ArtKit.material(HUB, 0.35, 0.7)
	for side: float in [-1.0, 1.0]:
		for z: float in [-0.85, 0.0, 0.85]:
			var wheel := _add("Wheel", ArtKit.cylinder(0.4, 0.32), tyre, Vector3(side, 0.4, z))
			wheel.rotation.z = PI * 0.5
			var cap := _add("Hub", ArtKit.cylinder(0.17, 0.34, 12), hub, Vector3(side, 0.4, z))
			cap.rotation.z = PI * 0.5


func _add(part_name: String, mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := ArtKit.part(mesh, mat, pos)
	mi.name = part_name
	add_child(mi, true)
	return mi
