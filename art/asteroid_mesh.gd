class_name AsteroidMesh
extends RefCounted
## Irregular cratered rock shapes with a mean radius of 0.5 (the hit radius at
## scale 1), built once and shared. Vertex colour r = 1 on open surface, lower
## inside craters (the shader shades them).

const VARIANTS := 5
const SUBDIVISIONS := 4
const CRATERS := 9
const SHADER := preload("res://art/asteroid_rock.gdshader")

static var _meshes := {}
static var _material: ShaderMaterial


static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = SHADER
	return _material


static func get_mesh(variant: int) -> ArrayMesh:
	if not _meshes.has(variant):
		_meshes[variant] = _build(variant)
	return _meshes[variant]


static func _build(variant: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 900 + variant
	var noise := FastNoiseLite.new()
	noise.seed = 40 + variant
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.9
	noise.fractal_octaves = 4
	var craters: Array = []   # [direction, angular radius, depth]
	for i in CRATERS:
		var dir := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		var size := rng.randf_range(0.18, 0.6) if i > 1 else rng.randf_range(0.6, 0.8)
		craters.append([dir, size, size * rng.randf_range(0.12, 0.2)])
	var stretch := Vector3(rng.randf_range(0.85, 1.2), rng.randf_range(0.75, 1.0),
		rng.randf_range(0.85, 1.15))

	var sphere := _icosphere(SUBDIVISIONS)
	var dirs: PackedVector3Array = sphere[0]
	var indices: PackedInt32Array = sphere[1]
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var total := 0.0
	for dir in dirs:
		var r := 1.0 + 0.32 * noise.get_noise_3dv(dir) + 0.07 * noise.get_noise_3dv(dir * 4.0)
		var open := 1.0
		for c: Array in craters:
			var t: float = dir.angle_to(c[0]) / float(c[1])
			if t < 1.0:
				r -= float(c[2]) * (1.0 - t * t)
				open = minf(open, 0.25 + 0.75 * t * t)
			if t > 0.75 and t < 1.35:   # raised rim
				r += float(c[2]) * 0.35 * (1.0 - absf(t - 1.05) / 0.3) * float(absf(t - 1.05) < 0.3)
		var v := dir * r * stretch
		verts.append(v)
		colors.append(Color(open, open, open))
		total += v.length()
	var fit := 0.5 * verts.size() / total
	for i in verts.size():
		verts[i] *= fit

	var normals := PackedVector3Array()
	normals.resize(verts.size())
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i + 1]
		var c := indices[i + 2]
		var face := (verts[c] - verts[a]).cross(verts[b] - verts[a])
		normals[a] += face
		normals[b] += face
		normals[c] += face
	for i in normals.size():
		normals[i] = normals[i].normalized()

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## [unit vertices, triangle indices], wound clockwise seen from outside.
static func _icosphere(levels: int) -> Array:
	var t := (1.0 + sqrt(5.0)) / 2.0
	var verts: Array[Vector3] = []
	for v: Vector3 in [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
			Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
			Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]:
		verts.append(v.normalized())
	var faces := [0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2,
		10, 7, 6, 7, 1, 8, 3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10,
		8, 6, 7, 9, 8, 1]
	for level in levels:
		var mids := {}
		var next := []
		for i in range(0, faces.size(), 3):
			var corner := [faces[i], faces[i + 1], faces[i + 2]]
			var mid := []
			for k in 3:
				var a: int = corner[k]
				var b: int = corner[(k + 1) % 3]
				var key := Vector2i(mini(a, b), maxi(a, b))
				if not mids.has(key):
					mids[key] = verts.size()
					verts.append((verts[a] + verts[b]).normalized())
				mid.append(mids[key])
			next.append_array([corner[0], mid[0], mid[2], corner[1], mid[1], mid[0],
				corner[2], mid[2], mid[1], mid[0], mid[1], mid[2]])
		faces = next
	var indices := PackedInt32Array()
	for i in range(0, faces.size(), 3):   # the table above is counter-clockwise
		indices.append_array([faces[i], faces[i + 2], faces[i + 1]])
	return [PackedVector3Array(verts), indices]
