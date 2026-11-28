class_name RunRoad
extends RefCounted
## Builds the road and the ground beside it as one smooth-shaded, vertex-coloured
## grid mesh. The road runs along -Z; heights and colours come from RunTerrain
## (packed-dirt track with bumps, ruts, dust drifts and a soft edge, CB-001 §3).
## No painted lines: lanes read from RunLaneGuides.
##
## The mesh is cached per level and range: tests and checkpoint restarts reuse it.

const SLICE_M := 1.0          # grid spacing along the road
const FINE_M := 0.3           # grid spacing across the track and its edge
const FINE_REACH_M := 7.2     # fine columns out to this |x|
## Coarser ground columns beyond, as |x| in metres.
## Denser between 40 and 110 m, where the terraced canyon walls rise.
const GROUND_XS: Array[float] = [8.5, 10.5, 13.0, 17.0, 22.0, 28.0, 34.0, 40.0, 44.0, 48.0,
	52.0, 55.0, 58.0, 61.0, 64.0, 67.0, 70.0, 73.0, 76.0, 79.0, 82.0, 86.0, 90.0, 95.0, 100.0,
	110.0, 140.0, 200.0, 400.0]

static var _cache := {}


## Road from distance `from` to distance `to` (metres along the road).
static func build(from: float, to: float, level: RunLevel) -> MeshInstance3D:
	var key := "%s|%.1f|%.1f|%.1f" % [level.name, level.length, from, to]
	if not _cache.has(key):
		_cache[key] = _mesh(from, to, level)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 1.0
	var road := MeshInstance3D.new()
	road.name = "Road"
	road.mesh = _cache[key]
	road.material_override = material
	return road


## x of every grid column, left to right.
static func columns() -> Array[float]:
	var xs: Array[float] = []
	for gx in range(GROUND_XS.size() - 1, -1, -1):
		xs.append(-GROUND_XS[gx])
	var n := ceili(FINE_REACH_M / FINE_M)
	for i in range(-n, n + 1):
		xs.append(i * FINE_REACH_M / n)
	for gx in GROUND_XS:
		xs.append(gx)
	return xs


static func _mesh(from: float, to: float, level: RunLevel) -> ArrayMesh:
	var xs := columns()
	var cols := xs.size()
	var first := floori(from / SLICE_M)
	var rows := ceili(to / SLICE_M) - first + 1
	var heights := PackedFloat32Array()
	heights.resize(rows * cols)
	var verts := PackedVector3Array()
	verts.resize(rows * cols)
	var colours := PackedColorArray()
	colours.resize(rows * cols)
	for r in rows:
		var d := (first + r) * SLICE_M
		for c in cols:
			var h := RunTerrain.height(level, xs[c], d)
			heights[r * cols + c] = h
			verts[r * cols + c] = Vector3(xs[c], h, -d)
			colours[r * cols + c] = RunTerrain.colour(xs[c], d)
	var normals := PackedVector3Array()
	normals.resize(rows * cols)
	for r in rows:
		for c in cols:
			var c0 := maxi(c - 1, 0)
			var c1 := mini(c + 1, cols - 1)
			var r0 := maxi(r - 1, 0)
			var r1 := mini(r + 1, rows - 1)
			var dhdx := (heights[r * cols + c1] - heights[r * cols + c0]) / (xs[c1] - xs[c0])
			# rows go along +d, which is -z
			var dhdd := (heights[r1 * cols + c] - heights[r0 * cols + c]) / ((r1 - r0) * SLICE_M)
			normals[r * cols + c] = Vector3(-dhdx, 1.0, dhdd).normalized()
	var indices := PackedInt32Array()
	for r in rows - 1:
		for c in cols - 1:
			var a := r * cols + c
			var b := a + 1
			var d0 := a + cols
			var e := d0 + 1
			indices.append_array([a, d0, e, a, e, b])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
