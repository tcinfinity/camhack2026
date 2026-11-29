class_name BaseTerrain
extends RefCounted
## The plateau, dunes and terraced mesas, with rocks, gravel, crystals, solar
## panels and marker lights: tools/blender/base_scene.py in Godot. Owner: WS-1.

const K := preload("res://art/base/BaseKit.gd")
const GROUND_SHADER := preload("res://art/base/base_ground.gdshader")
const CELLS := 240
const X0 := -220.0
const X1 := 220.0
const Y0 := -90.0
const Y1 := 330.0
## [from, to, width] in Blender x, y.
const PATHS := [
	[Vector2(-4, -60), Vector2(0, 2), 3.4], [Vector2(0, 2), Vector2(-16, -6), 2.6],
	[Vector2(0, 2), Vector2(12, -6), 2.6], [Vector2(0, 2), Vector2(-22, 10), 2.2],
	[Vector2(0, 2), Vector2(14, 13), 2.2], [Vector2(-16, -6), Vector2(-29, -5), 2.0],
	[Vector2(-4, -40), Vector2(-25, -70), 2.6],
]

## The ground takes about half a second to generate and never changes, so it is
## made once for the whole game, on a worker thread if warm() asked in time.
static var _mesh: ArrayMesh
static var _task := -1
static var _made: Array = []  # the worker's arrays, until they become _mesh

## Where the marker lights glow (Godot space), filled by build().
var lamps: Array[Vector3] = []

var _noise := FastNoiseLite.new()
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_noise.noise_type = FastNoiseLite.TYPE_VALUE_CUBIC
	_noise.frequency = 1.0
	_noise.fractal_octaves = 4


func build() -> Node3D:
	_rng.seed = 7
	var root := Node3D.new()
	root.name = "Terrain"
	root.add_child(_ground())
	_scatter(root)
	_solar_farm(root)
	_lights(root)
	BaseArt.rover(root, -4.2, -24.0, 0.06)
	return root


## Starts making the ground on a worker thread; safe to repeat.
static func warm() -> void:
	if _task < 0 and not is_warm():
		_task = WorkerThreadPool.add_task(_generate, false, "base ground")


## Waits for warm()'s thread, if one is running.
static func settle() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


## True once the ground needs no more generating.
static func is_warm() -> bool:
	if _task >= 0:
		return WorkerThreadPool.is_task_completed(_task)
	return _mesh != null or not _made.is_empty()


## Tests: as if no ground had been made yet.
static func forget() -> void:
	settle()
	_mesh = null
	_made = []


static func ground_mesh() -> ArrayMesh:
	if _mesh == null:
		settle()
		if _made.is_empty():
			_generate()
		_mesh = ArrayMesh.new()
		_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _made)
		_made = []
	return _mesh


## Arrays only, no rendering resources: this runs off the main thread.
static func _generate() -> void:
	_made = BaseTerrain.new()._ground_arrays()


## Ground height at Blender (x, y).
func height(x: float, y: float) -> float:
	var flat := 1.0
	for id: String in BaseArt.PLOTS:
		var plot: Vector2 = BaseArt.PLOTS[id][0]
		var r: float = BaseArt.PLOTS[id][1] * 0.7
		flat *= smoothstep(r * 0.75, r + 6.0, Vector2(x, y).distance_to(plot))
	var ellipse := Vector2(x / 46.0, (y - 4.0) / 30.0).length()
	var plateau := (_n(x + 40, y + 70, 14) * 1.3 + _n(x, y, 3) * 0.2) * flat
	var dunes := _n(x + 300, y + 300, 40) * 3.0 + _n(x + 500, y, 6) * 0.4
	var h := lerpf(plateau, -1.6 + dunes, smoothstep(1.0, 1.35, ellipse))
	# terraced mesas far behind and to the sides
	var m := pow(_n01(x, y, 70), 1.6) * 34.0 * smoothstep(150.0, 250.0, y) \
			+ pow(_n01(x + 900, y, 50), 1.4) * 40.0 * smoothstep(110.0, 200.0, absf(x))
	return h + floorf(m / 4.0) * 4.0 + pow(fposmod(m, 4.0) / 4.0, 4.0) * 4.0


func _n(x: float, y: float, scale: float) -> float:
	return _noise.get_noise_2d(x / scale, y / scale)


func _n01(x: float, y: float, scale: float) -> float:
	return clampf(_n(x, y, scale) * 0.9 + 0.5, 0.0, 1.0)


func _ground_arrays() -> Array:
	var verts := PackedVector3Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()
	for i in CELLS + 1:
		for j in CELLS + 1:
			var x := lerpf(X0, X1, float(i) / CELLS)
			var y := lerpf(Y0, Y1, float(j) / CELLS)
			verts.append(K.at(x, y, height(x, y)))
			colours.append(Color(_path_mask(Vector2(x, y)), _pad_mask(Vector2(x, y)), 0.0))
	for i in CELLS:
		for j in CELLS:
			var a := i * (CELLS + 1) + j
			var b := a + CELLS + 1
			indices.append_array([a, a + 1, b + 1, a, b + 1, b])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = indices
	var st := SurfaceTool.new()
	st.create_from_arrays(arrays)
	st.generate_normals()
	return st.commit_to_arrays()


func _ground() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "Ground"
	mi.mesh = ground_mesh()
	var mat := ShaderMaterial.new()
	mat.shader = GROUND_SHADER
	mi.material_override = mat
	return mi


func _path_mask(p: Vector2) -> float:
	var mask := 0.0
	for path: Array in PATHS:
		var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, path[0], path[1]))
		var w: float = path[2]
		mask = maxf(mask, 1.0 - smoothstep(w / 2.0 - 0.4, w / 2.0 + 1.4, d))
	return mask


func _pad_mask(p: Vector2) -> float:
	var mask := 0.0
	for id: String in BaseArt.PLOTS:
		var r: float = BaseArt.PLOTS[id][1]
		mask = maxf(mask, 1.0 - smoothstep(r * 0.4, r * 0.8, p.distance_to(BaseArt.PLOTS[id][0])))
	return mask


func _on_a_plot(p: Vector2) -> bool:
	for id: String in BaseArt.PLOTS:
		if p.distance_to(BaseArt.PLOTS[id][0]) < BaseArt.PLOTS[id][1] * 0.75:
			return true
	return absf(p.x + 4.2) < 3.0 and absf(p.y + 24.0) < 3.0


func _stones(root: Node3D, count: int, size: Vector2, area: Rect2, outside: bool) -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 7
	sphere.rings = 3
	var transforms: Array[Transform3D] = []
	while transforms.size() < count:
		var p := Vector2(_rng.randf_range(area.position.x, area.end.x), _rng.randf_range(area.position.y, area.end.y))
		var on_plateau := Vector2(p.x / 46.0, (p.y - 4.0) / 30.0).length_squared() < 1.5
		if (outside and on_plateau) or _on_a_plot(p):
			continue
		var s := _rng.randf_range(size.x, size.y)
		var basis := Basis(Vector3.UP, _rng.randf() * TAU) \
				* Basis.from_scale(Vector3(s, s * _rng.randf_range(0.45, 0.8), s * _rng.randf_range(0.7, 1.3)))
		transforms.append(Transform3D(basis, K.at(p.x, p.y, height(p.x, p.y) + s * 0.12)))
		if outside and _rng.randf() < 0.1:
			for c in 3:
				var crystal := K.cyl(root, p.x + s * 0.9 + c * 0.3, p.y - s * 0.4, height(p.x, p.y) + 0.6 * s,
						0.22 * s, 1.3 * s, "crystal", 0.02)
				crystal.rotation = Vector3(_rng.randf_range(-0.4, 0.4), 0.0, _rng.randf_range(-0.4, 0.4))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = LowPoly.flat(sphere)
	mm.instance_count = count
	for i in count:
		mm.set_instance_transform(i, transforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = K.mat("rock")
	root.add_child(mmi)


func _scatter(root: Node3D) -> void:
	_stones(root, 70, Vector2(0.4, 2.6), Rect2(-110, -60, 220, 150), true)
	_stones(root, 500, Vector2(0.08, 0.4), Rect2(-60, -45, 120, 85), false)


func _solar_farm(root: Node3D) -> void:
	for i in 5:
		for j in 3:
			var x := 28.0 + i * 3.1
			var y := -4.0 + j * 4.2
			var panel := K.box(root, x, y, 0.9, 2.8, 1.8, 0.06, "panel", 0.0, 0.01)
			panel.rotation_degrees.x = 25
			K.rod(root, Vector3(x, y, 0), Vector3(x, y, 0.8), 0.05, "hull2")


func _lights(root: Node3D) -> void:
	for k in 22:
		var a := TAU * k / 22.0
		var x := 43.0 * cos(a)
		var y := 4.0 + 28.0 * sin(a)
		var g := height(x, y)
		K.rod(root, Vector3(x, y, g - 0.2), Vector3(x, y, g + 1.4), 0.05, "hull2")
		K.ball(root, x, y, g + 1.5, 0.13, "amber")
		lamps.append(K.at(x, y, g + 1.5))
