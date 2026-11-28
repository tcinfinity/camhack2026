extends Node3D
## A distant volcano with a glowing crater. It sits beyond the fog, so it is
## drawn without fog and pre-hazed towards the fog colour instead.
## erupting = true adds a taller lava plume.

const SLOPE := Color("6b3324")
const LAVA := Color("ff8a3d")
const FOG := Color("d89a7c")
const HAZE := 0.45

var erupting := false: set = _set_erupting

var _plume: Node3D


func _ready() -> void:
	var cone := CylinderMesh.new()
	cone.top_radius = 7.0
	cone.bottom_radius = 48.0
	cone.height = 38.0
	cone.radial_segments = 8
	cone.rings = 1
	add_child(_hazy(LowPoly.part(cone, SLOPE.lerp(FOG, HAZE), Vector3(0.0, 19.0, 0.0))))
	var crater := CylinderMesh.new()
	crater.top_radius = 6.0
	crater.bottom_radius = 6.5
	crater.height = 1.0
	crater.radial_segments = 8
	add_child(_hazy(LowPoly.part(crater, LAVA, Vector3(0.0, 38.2, 0.0), 2.0)))
	_plume = Node3D.new()
	for i in 3:
		var jet := PrismMesh.new()
		jet.size = Vector3(3.0 - i * 0.6, 7.0 + i * 3.0, 3.0 - i * 0.6)
		var piece := LowPoly.part(jet, LAVA, Vector3(-3.0 + 3.0 * i, 42.0 + i * 1.5, 0.0), 2.5)
		_plume.add_child(_hazy(piece))
	_plume.visible = erupting
	add_child(_plume)


func _set_erupting(on: bool) -> void:
	erupting = on
	if _plume != null:
		_plume.visible = on


func _hazy(mi: MeshInstance3D) -> MeshInstance3D:
	(mi.material_override as StandardMaterial3D).disable_fog = true
	return mi
