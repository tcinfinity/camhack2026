extends Node3D
## A small impact crater across one lane (about 2.8 m wide and 3.2 m along the
## road): a dark ragged bowl inside a raised rim of pale ejecta, with rubble on
## the lip so it reads from far away. It must be jumped.

const FLOOR := Color("170a05")
const WALL := Color("5a2b18")
const LIP := Color("d08a5c")
const HALF := Vector2(1.4, 1.6)
const SIDES := 18


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	var ragged := PackedFloat32Array()
	for i in SIDES:
		ragged.append(rng.randf_range(0.86, 1.08))
	# lifted clear of the road's bumps and ruts (about ±8 cm)
	add_child(_ring(ragged, 0.0, 0.5, 0.09, 0.09, FLOOR, true))
	add_child(_ring(ragged, 0.5, 0.82, 0.09, 0.12, WALL))
	add_child(_ring(ragged, 0.82, 1.0, 0.12, 0.36, LIP))
	add_child(_ring(ragged, 1.0, 1.24, 0.36, 0.07, LIP.darkened(0.2)))
	var rubble := ArtKit.material(LIP.darkened(0.35), 0.95)
	for i in 7:
		var a := TAU * (i + rng.randf()) / 7.0
		var stone := ArtKit.part(ArtKit.sphere(0.14, 0.22, 8), rubble,
			Vector3(cos(a) * HALF.x * 1.05, 0.3, sin(a) * HALF.y * 1.05))
		stone.scale = Vector3.ONE * rng.randf_range(0.6, 1.3)
		add_child(stone)


## A band between radius shares `inner` (at height y0) and `outer` (at y1).
func _ring(ragged: PackedFloat32Array, inner: float, outer: float, y0: float, y1: float,
		color: Color, flat := false) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in SIDES:
		var j := (i + 1) % SIDES
		var p: Array[Vector3] = []
		for corner: Array in [[i, inner, y0], [j, inner, y0], [j, outer, y1], [i, outer, y1]]:
			var a: float = TAU * corner[0] / SIDES
			var r: float = corner[1] * ragged[corner[0]]
			p.append(Vector3(cos(a) * HALF.x * r, corner[2], sin(a) * HALF.y * r))
		for v: int in [0, 2, 1, 0, 3, 2]:
			st.add_vertex(p[v])
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := ArtKit.material(color, 0.95)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if flat:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = mat
	return mi
