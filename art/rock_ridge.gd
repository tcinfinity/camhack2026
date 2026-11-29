extends Node3D
## The run's jump hazard on rocky ground: one lane's length of a low, jagged
## ridge that breaks out of the road. It is drawn with the road's own material,
## its foot takes the road's colour and sinks just under the surface, and rubble
## lies along it, so it reads as terrain. Lanes side by side join up.
## Set `at` (x, distance along the road) and `ground` before adding it. One
## piece is built per frame, so a road full of them does not stall the start.

const WIDTH := 3.0            # one lane, so neighbours meet
const DEPTH := 2.0            # along the road, foot to foot
const HEIGHT := 0.62          # tallest teeth; the jump clears 1.6 m
const COLS := 11
const ROWS := 8
const BURIED := -0.12         # the foot: under the road's bumps and ruts
const ROCK := Color("4a2418")
const ROCK_LIT := Color("9a5633")
const RUBBLE := [6, 10, 16, 22]   # stones by graphics quality

var at := Vector2.ZERO
var ground: Material

static var _noise: FastNoiseLite
static var _built_frame := -1

## The road's colour under the piece, sampled once (per vertex is too slow).
var _road: Array[Color] = []


func _process(_delta: float) -> void:
	if _built_frame == Engine.get_process_frames():
		return
	_built_frame = Engine.get_process_frames()
	set_process(false)
	build()


func build() -> void:
	RunTerrain.warm_up()
	if _noise == null:
		_noise = FastNoiseLite.new()
		_noise.seed = 53
		_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
		_noise.frequency = 1.0
	for i in 15:   # 5 across, 3 along
		_road.append(RunTerrain.colour(at.x + (i % 5 - 2) * WIDTH * 0.25,
			at.y + (i / 5 - 1) * DEPTH * 0.5))
	add_child(_mesh(_spine()))
	add_child(_mesh(_stones()))


## World-space noise, so the crest line runs on from lane to lane.
func _n(x: float, z: float, scale: float) -> float:
	return _noise.get_noise_2d((at.x + x) * scale, (z - at.y) * scale)


func _height(x: float, z: float) -> float:
	var crest := _n(x, 0.0, 0.8) * 0.35              # the spine wanders
	var off := (z - crest) / (DEPTH * 0.5 - absf(crest))
	var body := clampf(1.0 - absf(off), 0.0, 1.0)
	# uneven skyline: a long swell with teeth on it
	var teeth := 0.62 + 0.5 * _n(x, 7.0, 0.75) + 0.7 * absf(_n(x, 0.0, 2.3))
	var broken := _n(x, z, 3.7) * 0.22
	var h := (HEIGHT * clampf(teeth, 0.4, 1.15) * pow(body, 1.3) + broken * body) * _taper(x)
	return lerpf(BURIED, h, smoothstep(0.0, 0.25, body))


## The ridge dies away into the ground at the road's edges.
func _taper(x: float) -> float:
	var edge := Tuning.RUN_LANE_WIDTH * Tuning.RUN_LANES * 0.5
	return lerpf(0.3, 1.0, smoothstep(0.0, 1.4, edge - absf(at.x + x)))


func _colour(x: float, z: float, y: float) -> Color:
	var road := _road[clampi(roundi(x / (WIDTH * 0.25)) + 2, 0, 4)
		+ 5 * clampi(roundi(-z / (DEPTH * 0.5)) + 1, 0, 2)]
	var rock := ROCK.lerp(ROCK_LIT, clampf(0.5 + _n(x, z, 2.9), 0.0, 1.0))
	if _n(x, y * 3.0, 4.5) > 0.25:
		rock = rock.darkened(0.35)                    # bedding and cracks
	var share := smoothstep(0.03, 0.24, y + _n(x, z, 5.0) * 0.08)
	# wind-blown dust lying in patches up the flanks
	share *= 1.0 - 0.7 * smoothstep(0.0, 0.35, _n(x, z, 1.6)) * (1.0 - smoothstep(0.15, 0.5, y))
	return road.lerp(RunTerrain.DUST, 0.35 * (1.0 - share)).lerp(rock, share)


func _spine() -> Array[PackedVector3Array]:
	var points := []
	for r in ROWS + 1:
		var row := PackedVector3Array()
		for c in COLS + 1:
			var x := -WIDTH * 0.5 + WIDTH * c / COLS
			var z := -DEPTH * 0.5 + DEPTH * r / ROWS
			# jittered, so no grid shows; the edge columns stay put to meet
			if c > 0 and c < COLS:
				x += _n(x, z, 7.1) * WIDTH / COLS * 0.7
				z += _n(z, x, 6.3) * DEPTH / ROWS * 0.7
			row.append(Vector3(x, _height(x, z), z))
		points.append(row)
	var tris: Array[PackedVector3Array] = []
	for r in ROWS:
		for c in COLS:
			var a: Vector3 = points[r][c]
			var b: Vector3 = points[r][c + 1]
			var d: Vector3 = points[r + 1][c]
			var e: Vector3 = points[r + 1][c + 1]
			tris.append(PackedVector3Array([a, b, e]))
			tris.append(PackedVector3Array([a, e, d]))
	return tris


## Broken blocks: lumpy, half-sunk octahedra along the crest and at its foot.
func _stones() -> Array[PackedVector3Array]:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(roundi(at.x * 10.0), roundi(at.y * 10.0)))
	var tris: Array[PackedVector3Array] = []
	var count: int = RUBBLE[GraphicsSettings.level()]
	for i in count:
		var on_crest := i % 3 == 0
		var x := rng.randf_range(-0.47, 0.47) * WIDTH
		var z := rng.randf_range(-0.2, 0.2) if on_crest \
			else rng.randf_range(0.35, 0.68) * DEPTH * (1.0 if rng.randf() < 0.6 else -1.0)
		var size := rng.randf_range(0.1, 0.27) if on_crest else rng.randf_range(0.04, 0.16)
		size *= _taper(x)
		var y := maxf(_height(x, z), 0.08) - size * 0.2
		var basis := Basis.from_euler(Vector3(rng.randf(), rng.randf(), rng.randf()) * TAU)
		var v: Array[Vector3] = []
		for axis: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN,
				Vector3.BACK, Vector3.FORWARD]:
			v.append(Vector3(x, y, z) + basis * axis * size * rng.randf_range(0.6, 1.4))
		for f: Array in [[0, 2, 4], [4, 2, 1], [1, 2, 5], [5, 2, 0],
				[4, 3, 0], [1, 3, 4], [5, 3, 1], [0, 3, 5]]:
			var t := PackedVector3Array([v[f[0]], v[f[1]], v[f[2]]])
			# Godot's front faces are clockwise: turn each one outwards
			if (t[1] - t[0]).cross(t[2] - t[0]).dot((t[0] + t[1] + t[2]) / 3.0 - Vector3(x, y, z)) > 0.0:
				t = PackedVector3Array([t[0], t[2], t[1]])
			tris.append(t)
	return tris


## Flat-shaded, so the broken faces catch the low sun.
func _mesh(tris: Array[PackedVector3Array]) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for t in tris:
		for p in t:
			st.set_color(_colour(p.x, p.z, p.y))
			st.set_uv(Vector2.ZERO)
			st.add_vertex(p)
	st.generate_normals()
	var mi := RunRoad.instance(st.commit())   # the road's own shared material
	mi.name = "Rock"
	if ground != null:
		mi.material_override = ground
	return mi
