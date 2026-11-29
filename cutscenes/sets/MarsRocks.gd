extends RefCounted
## Broken rock for the Mars cutscene sets: a few lumpy, faceted meshes, coloured
## per vertex so they take the run's ground material. Seeded and cached.

const VARIANTS := 4
const TONES: Array[Color] = [Color("5e3424"), Color("74402a"), Color("8a4b2e")]

static var _meshes := {}


## About 2 m across at scale 1, centred on its origin.
static func mesh(variant: int) -> ArrayMesh:
	var v := posmod(variant, VARIANTS)
	if _meshes.has(v):
		return _meshes[v]
	var noise := FastNoiseLite.new()
	noise.seed = 61 + v
	noise.frequency = 1.0
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 11
	sphere.rings = 6
	var arrays := sphere.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)   # flat facets
	for i: int in arrays[Mesh.ARRAY_INDEX]:
		var dir := verts[i].normalized()
		var p := dir * (1.0 + 0.7 * noise.get_noise_3dv(dir * 1.3) + 0.3 * noise.get_noise_3dv(dir * 3.5))
		p.y = maxf(p.y * 0.75, -0.35)
		st.set_color(TONES[0].lerp(TONES[1 + v % 2], clampf(0.5 + dir.y * 0.6, 0.0, 1.0)))
		st.set_uv(Vector2.ZERO)   # open ground, no track
		st.add_vertex(p)
	st.generate_normals()
	_meshes[v] = st.commit()
	return _meshes[v]
