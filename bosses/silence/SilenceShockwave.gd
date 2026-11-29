extends Node3D
## The Silence's shockwave: the ground itself rippling down the road at the
## rover. The road mesh is displaced by its shader (ground_wave.gdshaderinc, set
## through `ground`); dust and grit fly off the crest, loose rocks hop as it
## goes under them and the camera shakes as it passes. All of it is drawn from
## the strike's own clock: the crest is under the rover exactly at `t`, which is
## when the rules strike. Visual only. Owner: final boss.
##
## `left` is seconds until the strike as Earth sees it (negative once past).

const View := preload("res://bosses/silence/SilenceView.gd")

const HEIGHT_M := 1.15         # ground_wave.gdshaderinc, as are the two below
const FULL_X := 6.5
const END_X := 11.5
const RISE_M := 9.0            # it grows over this as it leaves the jammer
const PASS_S := 0.5            # still full this long after it strikes ...
const GONE_S := 1.0            # ... and flat again by now
const SHAKE_PEAK := 0.85
## The road is cut finer than RunRoad builds it, out to the widest the wave reaches.
const REFINE_MAX_X := 12.5
## Per quality, Low .. Ultra: slices per road slice, loose rocks, the crest's light.
const REFINE: Array[int] = [3, 4, 4, 5]
const ROCKS: Array[int] = [90, 160, 240, 320]
const LIGHT: Array[float] = [0.0, 0.8, 1.1, 1.4]
const ROCK_CELL_M := 16.0      # loose rocks repeat their scatter over this length
const ROCK_AHEAD_M := 13.0     # rocks are drawn this far behind the crest ...
const ROCK_BEFORE_M := 6.0     # ... and this far ahead of it
const HOP_S := 0.5

var ground: ShaderMaterial     # VolcanicLook.ground_material, on every road piece

var _waves: Array[float] = []  # strike times, oldest first
var _front := Vector2(0.0, 0.0)   # crest distances, as given to the shader
var _amp := Vector2.ZERO
var _rumble := 0.0
var _dust: CPUParticles3D
var _grit: CPUParticles3D
var _rocks := MultiMeshInstance3D.new()
var _scatter: Array[Dictionary] = []
var _light := OmniLight3D.new()
var _light_gain := 0.0


# --- The shape (pure) ---------------------------------------------------------

## How far up the road from the rover the crest is.
static func crest_ahead(left: float) -> float:
	return View.WAVE_MPS * left


## 0 before it has left the jammer, 1 as it comes and strikes, 0 once spent.
static func amplitude(left: float) -> float:
	var rising := clampf((View.BOSS_AHEAD_M - crest_ahead(left)) / RISE_M, 0.0, 1.0)
	return rising * (1.0 - smoothstep(PASS_S, GONE_S, -left))


## Camera shake strength: it builds as the wave comes and peaks as it goes past.
static func rumble(left: float) -> float:
	var near := exp(-pow((left + 0.12) / (0.45 if left > -0.12 else 0.3), 2.0))
	return SHAKE_PEAK * near * amplitude(left) if near > 0.01 else 0.0


## Height (in crest heights) `u` metres beyond the crest, up the road from it.
static func profile(u: float) -> float:
	return _bell(u, 0.0, 0.75 if u < 0.0 else 1.4) \
			- 0.30 * _bell(u, -2.1, 0.9) \
			- 0.45 * _bell(u, 3.2, 1.2) \
			+ 0.34 * _bell(u, 6.2, 1.3) \
			- 0.20 * _bell(u, 9.2, 1.4) \
			+ 0.12 * _bell(u, 12.2, 1.5)


static func _bell(u: float, at: float, wide: float) -> float:
	var k := (u - at) / wide
	return exp(-k * k)


## Metres the ground at sideways `x`, `d` along the road, is lifted by a wave of
## strength `amp` whose crest is at `crest_d`.
static func height(x: float, d: float, crest_d: float, amp: float) -> float:
	var taper := 1.0 - smoothstep(FULL_X, END_X, absf(x))
	if taper <= 0.0 or amp <= 0.0:
		return 0.0
	var ragged := 0.30 * sin(x * 1.7) + 0.16 * sin(x * 4.3 + 1.1)
	var rough := 1.0 + 0.18 * sin(x * 2.9 + 0.6) * sin(x * 1.13 + 2.0) + 0.09 * sin(x * 6.7)
	return amp * profile(d - crest_d - ragged) * HEIGHT_M * taper * rough


## RunRoad.arrays() with each slice along the road cut into `factor`, the new
## points on the old surface (it looks the same until something moves it).
## Only columns within REFINE_MAX_X need it, but a whole grid keeps it stitched,
## so the columns further out are dropped onto the coarse rows' straight edges.
static func refine(arrays: Array, cols: int, factor: int) -> Array:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var rows := verts.size() / cols
	var fine := (rows - 1) * factor + 1
	var v := PackedVector3Array()
	v.resize(fine * cols)
	var n := PackedVector3Array()
	n.resize(fine * cols)
	var c := PackedColorArray()
	c.resize(fine * cols)
	var t := PackedVector2Array()
	t.resize(fine * cols)
	for r in fine:
		var a := mini(r / factor, rows - 2)
		var k := float(r - a * factor) / factor
		for col in cols:
			var i := a * cols + col
			var j := i + cols
			var o := r * cols + col
			v[o] = verts[i].lerp(verts[j], k)
			n[o] = normals[i].lerp(normals[j], k).normalized()
			c[o] = colours[i].lerp(colours[j], k)
			t[o] = uvs[i].lerp(uvs[j], k)
	var indices := PackedInt32Array()
	indices.resize((fine - 1) * (cols - 1) * 6)
	var at := 0
	for r in fine - 1:
		for col in cols - 1:
			var a := r * cols + col
			var below := a + cols
			for index: int in [a, below, below + 1, a, below + 1, a + 1]:
				indices[at] = index
				at += 1
	var out := []   # only these: a mesh read back also carries empty tangents and such
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = v
	out[Mesh.ARRAY_NORMAL] = n
	out[Mesh.ARRAY_COLOR] = c
	out[Mesh.ARRAY_TEX_UV] = t
	out[Mesh.ARRAY_INDEX] = indices
	return out


## Gives a road piece the finer mesh the wave needs.
static func refine_piece(piece: MeshInstance3D) -> void:
	piece.mesh = RunRoad.commit("", refine(piece.mesh.surface_get_arrays(0),
			RunRoad.columns().size(), REFINE[GraphicsSettings.level()]))


# --- The waves ----------------------------------------------------------------

func start(t: float) -> void:
	_waves.append(t)
	while _waves.size() > 2:
		_waves.pop_front()


## Calls off the waves that have not reached the rover yet.
func cancel(seen: float) -> void:
	_waves.assign(_waves.filter(func(t: float) -> bool: return t <= seen))


## How much the ground under the drawn rover, at (x, d), is lifted.
func height_at(x: float, d: float) -> float:
	return height(x, d, _front.x, _amp.x) + height(x, d, _front.y, _amp.y)


## Camera shake strength now.
func shaking() -> float:
	return _rumble


## `d` the drawn rover's distance, `speed` its speed, `seen` Earth's clock.
func update(d: float, speed: float, seen: float) -> void:
	_waves.assign(_waves.filter(func(t: float) -> bool: return seen - t < GONE_S))
	_front = Vector2.ZERO
	_amp = Vector2.ZERO
	_rumble = 0.0
	var lead := -1        # the wave that gets the dust and rocks: the nearest
	var nearest := INF
	for i in _waves.size():
		var left := _waves[i] - seen
		_front[i] = d + crest_ahead(left)
		_amp[i] = amplitude(left)
		_rumble = maxf(_rumble, rumble(left))
		if _amp[i] > 0.0 and absf(left) < nearest:
			nearest = absf(left)
			lead = i
	if ground != null:
		ground.set_shader_parameter("wave_d", _front)
		ground.set_shader_parameter("wave_amp", _amp)
	var on := lead >= 0
	var crest: float = _front[lead] if on else 0.0
	var amp: float = _amp[lead] if on else 0.0
	_dust.emitting = on and amp > 0.4
	_grit.emitting = _dust.emitting
	_rocks.visible = on
	_light.visible = on and _light_gain > 0.0
	if not on:
		return
	_dust.position = Vector3(0.0, HEIGHT_M * amp * 0.45, -(crest + 0.7))
	_grit.position = Vector3(0.0, HEIGHT_M * amp * 0.8, -crest)
	_light.position = Vector3(-3.0, 2.6, -(crest - 1.4))
	_light.light_energy = _light_gain * amp
	_throw_rocks(crest, amp, View.WAVE_MPS + speed)


## Loose rocks lie on the road; each is kicked up as the crest goes under it.
func _throw_rocks(crest: float, amp: float, passing_mps: float) -> void:
	var mesh := _rocks.multimesh
	var from := crest - ROCK_BEFORE_M
	for i in _scatter.size():
		var rock := _scatter[i]
		var d: float = from + fposmod(float(rock["d"]) - from, ROCK_CELL_M)
		var x: float = rock["x"]
		var size: float = rock["size"]
		var since := (d - crest) / passing_mps    # since the crest went under it
		var hop := 0.0
		var spin := 0.0
		var span: float = HOP_S * float(rock["hang"])
		if since > 0.0:
			var k := minf(since / span, 1.0)
			hop = 4.0 * float(rock["kick"]) * amp * k * (1.0 - k)
			spin = k * float(rock["spin"])
		var y := RunTerrain.bump(x, d) + height(x, d, crest, amp) + size * 0.5 + hop
		var basis := Basis(rock["axis"], spin + float(rock["turn"])).scaled(Vector3.ONE * size
				* smoothstep(0.0, 2.0, d - from) * (1.0 - smoothstep(ROCK_AHEAD_M, ROCK_CELL_M, d - from)))
		mesh.set_instance_transform(i, Transform3D(basis, Vector3(x, y, -d)))


# --- What it is made of -------------------------------------------------------

func _init() -> void:
	_dust = _cloud(150, 0.8, 0.95, Color(0.27, 0.14, 0.09, 0.42), Color(0.11, 0.07, 0.07, 0.0))
	_dust.direction = Vector3(0.0, 1.0, 0.0)
	_dust.spread = 50.0
	_dust.initial_velocity_min = 0.3
	_dust.initial_velocity_max = 2.0
	_dust.gravity = Vector3(0.0, -1.8, 0.0)
	add_child(_dust)
	_grit = CPUParticles3D.new()
	_grit.amount = 90
	_grit.lifetime = 0.6
	_grit.local_coords = false
	_grit.emitting = false
	_grit.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_grit.emission_box_extents = Vector3(FULL_X * 0.85, 0.1, 0.5)
	_grit.direction = Vector3.UP
	_grit.spread = 50.0
	_grit.initial_velocity_min = 2.0
	_grit.initial_velocity_max = 6.0
	_grit.gravity = Vector3(0.0, -14.0, 0.0)
	_grit.scale_amount_min = 0.4
	_grit.scale_amount_max = 1.3
	_grit.mesh = _stone(0.06, 5, Color(0.3, 0.17, 0.11))
	add_child(_grit)
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = _stone(0.5, 9, Color(0.22, 0.14, 0.11))
	multi.instance_count = ROCKS[GraphicsSettings.ULTRA]
	_rocks.multimesh = multi
	_rocks.custom_aabb = AABB(Vector3(-END_X, -2.0, -1.0e6), Vector3(END_X * 2.0, 8.0, 2.0e6))
	_rocks.visible = false
	add_child(_rocks)
	for i in multi.instance_count:
		_scatter.append({"d": rng.randf() * ROCK_CELL_M, "x": rng.randf_range(-FULL_X, FULL_X),
			"size": 0.08 + 0.3 * pow(rng.randf(), 2.5), "kick": rng.randf_range(0.25, 1.3),
			"hang": rng.randf_range(0.7, 1.4), "spin": rng.randf_range(-7.0, 7.0),
			"turn": rng.randf() * TAU,
			"axis": Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized()})
	_light.light_color = Color("ff7a2e")
	_light.omni_range = 9.0
	_light.omni_attenuation = 1.2
	_light.shadow_enabled = false
	_light.visible = false
	_light.set_meta(GraphicsQuality.MANAGED, true)   # set_quality does it
	add_child(_light)
	set_quality(GraphicsSettings.level())


func set_quality(q: int) -> void:
	q = clampi(q, 0, ROCKS.size() - 1)
	_rocks.multimesh.visible_instance_count = ROCKS[q]
	_light_gain = LIGHT[q]


func _cloud(amount: int, lifetime: float, size: float, from: Color, to: Color) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = lifetime
	p.local_coords = false
	p.emitting = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(FULL_X * 0.9, 0.15, 0.5)
	p.angle_max = 360.0
	p.scale_amount_min = 0.35
	p.scale_amount_max = 1.5
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.35))
	grow.add_point(Vector2(1.0, 1.4))
	p.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.12, 1.0])
	fade.colors = PackedColorArray([Color(from, 0.0), from, to])
	p.color_ramp = fade
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	var mat := VolcanicCone.puff_material()
	mat.albedo_texture = _ragged_texture()
	quad.material = mat
	p.mesh = quad
	return p


## A torn wisp of dust: noise inside a soft round edge, so no two puffs (each
## turned and sized its own way) read as the same ball.
static func _ragged_texture() -> ImageTexture:
	var noise := FastNoiseLite.new()
	noise.seed = 17
	noise.frequency = 0.055
	noise.fractal_octaves = 4
	var image := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var r := Vector2(x - 31.5, y - 31.5).length() / 31.5
			var wisp := clampf(0.5 + 1.3 * noise.get_noise_2d(x, y), 0.0, 1.0)
			image.set_pixel(x, y, Color(1, 1, 1, wisp * (1.0 - smoothstep(0.3, 1.0, r))))
	return ImageTexture.create_from_image(image)


## A flat-faced lump of basalt.
func _stone(radius: float, seed_value: int, colour: Color) -> ArrayMesh:
	var mesh := LavaRock.mesh_for(radius, seed_value)
	mesh.surface_set_material(0, ArtKit.material(colour, 0.95))
	return mesh
