class_name RunRoad
extends RefCounted
## Builds the road and the ground beside it as one smooth-shaded, vertex-coloured
## grid mesh. The road runs along -Z; heights and colours come from RunTerrain
## (packed-dirt track with bumps, ruts, dust drifts and a soft edge, CB-001 §3).
## No painted lines: lanes read from RunLaneGuides. The material
## (run_ground.gdshader) adds per-pixel detail: pebbles, grain, tread, ripples.
##
## Meshes are cached per level and range, so restarts and later runs reuse them.
## Run streams the road in chunks (RunRoadStream): arrays() is pure and
## thread-safe, so chunks are computed on worker threads in parallel.

const SLICE_M := 1.0          # grid spacing along the road
const FINE_M := 0.3           # grid spacing across the track and its edge
const FINE_PAST_EDGE_M := 2.7 # fine columns out to this far past the outer lane
## Coarser ground columns beyond, as |x| in metres. About 1.5 m apart out to
## 44 m so the craters there keep their rims, denser again between 44 and 110 m
## where the terraced canyon walls rise.
const GROUND_XS: Array[float] = [8.5, 9.75, 11.0, 12.25, 13.5, 14.75, 16.0, 17.5, 19.0, 20.5,
	22.0, 23.5, 25.0, 26.5, 28.0, 29.5, 31.0, 32.5, 34.0, 35.5, 37.0, 38.5, 40.0, 42.0, 44.0,
	48.0, 52.0, 55.0, 58.0, 61.0, 64.0, 67.0, 70.0, 73.0, 76.0, 79.0, 82.0, 86.0, 90.0, 95.0,
	100.0, 110.0, 140.0, 200.0, 400.0]
const SHADER := preload("res://missions/run/run_ground.gdshader")

static var _cache := {}
static var _material: ShaderMaterial


## Drops every cached mesh (tests and probes measure the cold path with it).
static func clear_cache() -> void:
	_cache.clear()


## Road from distance `from` to distance `to` (metres along the road), built
## now on the calling thread (tests and small pieces; Run uses RunRoadStream).
static func build(from: float, to: float, level: RunLevel) -> MeshInstance3D:
	var mesh := cached(from, to, level)
	if mesh == null:
		mesh = commit(key(from, to, level), arrays(from, to, level))
	return instance(mesh)


static func key(from: float, to: float, level: RunLevel) -> String:
	return "%s|%d|%.1f|%.1f|%.1f" % [level.name, Tuning.RUN_LANES, level.length, from, to]


static func cached(from: float, to: float, level: RunLevel) -> ArrayMesh:
	return _cache.get(key(from, to, level))


## Turns computed arrays into a mesh (main thread). An empty key does not cache
## (endless runs, whose road never repeats).
static func commit(k: String, mesh_arrays: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mesh_arrays)
	if k != "":
		_cache[k] = mesh
	return mesh


static func instance(mesh: Mesh) -> MeshInstance3D:
	if _material == null:
		_material = material()
	var road := MeshInstance3D.new()
	road.name = "Road"
	road.mesh = mesh
	road.material_override = _material
	return road


## The ground material: run_ground.gdshader with two tiling noise textures
## (grey value and a normal map of the same noise) built in code.
static func material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("noise_tex", _noise_texture(false))
	mat.set_shader_parameter("normal_tex", _noise_texture(true))
	mat.set_shader_parameter("detail", GraphicsSettings.level())
	return mat


## Sets the shared ground material's detail to a graphics quality (0 Low .. 3
## Ultra, see run_ground.gdshader). RunAtmosphere calls it when the look re-applies.
static func set_detail(quality: int) -> void:
	if _material != null:
		_material.set_shader_parameter("detail", quality)


static func _noise_texture(as_normal: bool) -> NoiseTexture2D:
	var noise := FastNoiseLite.new()
	noise.seed = 97
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.02
	noise.fractal_octaves = 4
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.generate_mipmaps = true
	tex.noise = noise
	if as_normal:
		tex.as_normal_map = true
		tex.bump_strength = 6.0
	else:
		tex.normalize = true
	return tex


## x of every grid column, left to right.
static func columns() -> PackedFloat32Array:
	var xs := PackedFloat32Array()
	var reach := Tuning.RUN_LANES * Tuning.RUN_LANE_WIDTH * 0.5 + FINE_PAST_EDGE_M
	var ground := Array(GROUND_XS).filter(func(gx: float) -> bool: return gx > reach + 1.0)
	for gx in range(ground.size() - 1, -1, -1):
		xs.append(-ground[gx])
	var n := ceili(reach / FINE_M)
	for i in range(-n, n + 1):
		xs.append(i * reach / n)
	for gx: float in ground:
		xs.append(gx)
	return xs


## The mesh arrays for [from, to]: pure and thread-safe (RunTerrain.warm_up()
## must have run on the main thread). One extra row is computed on each side
## for the normals, so neighbouring chunks meet without a crease.
static func arrays(from: float, to: float, level: RunLevel) -> Array:
	var xs := columns()
	var cols := xs.size()
	var ruts := PackedFloat32Array()
	ruts.resize(cols)
	for c in cols:
		ruts[c] = RunTerrain.rut(xs[c])
	var first := floori(from / SLICE_M)
	var rows := ceili(to / SLICE_M) - first + 1
	var all_rows := rows + 2
	var heights := PackedFloat32Array()
	heights.resize(all_rows * cols)
	var all_colours := PackedColorArray()
	all_colours.resize(all_rows * cols)
	var all_shares := PackedFloat32Array()
	all_shares.resize(all_rows * cols)
	for r in all_rows:
		RunTerrain.fill_row(level, (first + r - 1) * SLICE_M, xs, ruts, heights, all_colours,
			r * cols, all_shares)
	var verts := PackedVector3Array()
	verts.resize(rows * cols)
	var normals := PackedVector3Array()
	normals.resize(rows * cols)
	var colours := PackedColorArray()
	colours.resize(rows * cols)
	var uvs := PackedVector2Array()   # (rut on the track, track share) for the shader
	uvs.resize(rows * cols)
	for r in rows:
		var d := (first + r) * SLICE_M
		var hr := (r + 1) * cols   # this row in the padded height grid
		for c in cols:
			var c0 := maxi(c - 1, 0)
			var c1 := mini(c + 1, cols - 1)
			var dhdx := (heights[hr + c1] - heights[hr + c0]) / (xs[c1] - xs[c0])
			# rows go along +d, which is -z
			var dhdd := (heights[hr + cols + c] - heights[hr - cols + c]) / (2.0 * SLICE_M)
			var i := r * cols + c
			verts[i] = Vector3(xs[c], heights[hr + c], -d)
			normals[i] = Vector3(-dhdx, 1.0, dhdd).normalized()
			colours[i] = all_colours[hr + c]
			var share := all_shares[hr + c]
			uvs[i] = Vector2(ruts[c] * share, share)
	var indices := PackedInt32Array()
	indices.resize((rows - 1) * (cols - 1) * 6)
	var k := 0
	for r in rows - 1:
		for c in cols - 1:
			var a := r * cols + c
			var b := a + 1
			var d0 := a + cols
			var e := d0 + 1
			indices[k] = a
			indices[k + 1] = d0
			indices[k + 2] = e
			indices[k + 3] = a
			indices[k + 4] = e
			indices[k + 5] = b
			k += 6
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = verts
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_COLOR] = colours
	out[Mesh.ARRAY_TEX_UV] = uvs
	out[Mesh.ARRAY_INDEX] = indices
	return out
