extends Node3D
## A distant shield volcano (CB-001 §3): broad and low, gentle stepped flanks and
## a glowing summit caldera. It sits beyond the fog, so it is drawn without fog
## and pre-hazed towards the fog colour instead.
## erupting = true adds a taller lava plume.

const SLOPE := Color("6b3324")
const LAVA := Color("ff8a3d")
const FOG := Color("d89a7c")
const HAZE := 0.45

var erupting := false: set = _set_erupting

var _plume: Node3D


func _ready() -> void:
	# three stacked shallow tiers make the broad shield profile
	# [bottom radius, top radius, height, centre y, haze]: the base dissolves into the haze
	var tiers := [[110.0, 70.0, 10.0, 5.0, 0.82], [70.0, 38.0, 9.0, 14.5, 0.62],
		[38.0, 18.0, 6.0, 22.0, HAZE]]
	for t: Array in tiers:
		var tier := CylinderMesh.new()
		tier.bottom_radius = t[0]
		tier.top_radius = t[1]
		tier.height = t[2]
		tier.radial_segments = 12
		tier.rings = 1
		add_child(_hazy(LowPoly.part(tier, SLOPE.lerp(FOG, t[4]), Vector3(0.0, t[3], 0.0))))
	var crater := CylinderMesh.new()
	crater.top_radius = 14.0
	crater.bottom_radius = 15.0
	crater.height = 0.8
	crater.radial_segments = 12
	add_child(_hazy(LowPoly.part(crater, LAVA, Vector3(0.0, 25.2, 0.0), 2.0)))
	_plume = Node3D.new()
	for i in 3:
		var jet := PrismMesh.new()
		jet.size = Vector3(3.0 - i * 0.6, 7.0 + i * 3.0, 3.0 - i * 0.6)
		var piece := LowPoly.part(jet, LAVA, Vector3(-3.0 + 3.0 * i, 29.0 + i * 1.5, 0.0), 2.5)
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
