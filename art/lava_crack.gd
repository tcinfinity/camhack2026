extends Node3D
## A glowing lava crack across one lane (about 2.6 m wide, 2 m deep along the
## road) with a few glowing shards sticking up so it reads from far away.

const LAVA := Color("ff8a3d")
const RIM := Color("2a120b")
const WIDTH := 2.6
const ZIGS := 6


func _ready() -> void:
	# lifted clear of the road's bumps and ruts (about ±8 cm)
	add_child(_strip(RIM, 2.0, 0.09, 0.0))
	add_child(_strip(LAVA, 1.0, 0.1, 3.0))
	var shard := PrismMesh.new()
	shard.size = Vector3(0.3, 0.55, 0.3)
	for i in 3:
		var piece := LowPoly.part(shard, LAVA, Vector3(-0.8 + 0.8 * i, 0.25, 0.15 * (i - 1)), 3.0)
		piece.rotation.z = 0.3 * (i - 1)
		add_child(piece)


## Zig-zag band across the lane, `depth` metres deep along the road.
func _strip(color: Color, depth: float, lift: float, emission: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for i in ZIGS:
		var x0 := -WIDTH * 0.5 + WIDTH * i / ZIGS
		var x1 := x0 + WIDTH / ZIGS
		var z0 := 0.35 if i % 2 == 0 else -0.35
		var z1 := -z0
		var a := Vector3(x0, lift, z0 - depth * 0.5)
		var b := Vector3(x1, lift, z1 - depth * 0.5)
		var c := Vector3(x1, lift, z1 + depth * 0.5)
		var d := Vector3(x0, lift, z0 + depth * 0.5)
		for v: Vector3 in [a, b, c, a, c, d]:
			st.add_vertex(v)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := LowPoly.material(color, emission)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	return mi
