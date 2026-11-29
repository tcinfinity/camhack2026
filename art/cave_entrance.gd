extends Node3D
## A natural cave mouth in a cliff (CB-005 §2): a ragged rock arch the track runs
## into, banded strata above it, fallen boulders, a throat that falls away into
## black and dust drifting out. Nothing here is built. The face is at z = 0,
## towards +Z; the ground is y = 0.

const ROCK: Array[Color] = [Color("8e4a2e"), Color("a65c38"), Color("6f3823"), Color("b56c45"),
	Color("7d4029")]
const SHADE := Color("2b140c")
const BLACK := Color("040202")
const MOUTH := Vector2(6.8, 7.4)    # half width, height of the opening
const CLIFF := Vector2(40.0, 26.0)  # half width, height of the face
const SPANS := 40                   # round the arch
const RINGS := 14                   # from the lip out to the cliff's edge
const DEPTH_STEPS := 7
const DEPTH_STEP_M := 3.4

var _rock := FastNoiseLite.new()


func _ready() -> void:
	_rock.seed = 71
	_rock.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_rock.frequency = 0.11
	_rock.fractal_octaves = 4
	var face := _face()
	face.name = "Face"
	add_child(face)
	add_child(_throat())
	add_child(_floor_shade())
	_boulders()
	add_child(_dust())


## The lip of the arch at angle `a` (0 = right foot, PI = left foot), ragged.
func _lip(a: float) -> Vector2:
	var ragged := 1.0 + 0.16 * absf(_rock.get_noise_1d(a * 37.0)) + 0.05 * _rock.get_noise_1d(a * 140.0)
	# squarer than an ellipse low down, so the outer lanes stay clear
	var c := cos(a)
	var s := sin(a)
	return Vector2(MOUTH.x * signf(c) * pow(absf(c), 0.75), MOUTH.y * pow(maxf(s, 0.0), 0.8)) * ragged


## A point of the face, `t` from the lip (0) to the cliff's edge (1).
func _face_point(span: int, ring: int) -> Vector3:
	var a := PI * span / SPANS
	var t := pow(float(ring) / RINGS, 1.35)
	var dir := Vector2(cos(a), sin(a))
	var reach := minf(CLIFF.x / maxf(absf(dir.x), 0.001), CLIFF.y / maxf(dir.y, 0.001))
	var edge := dir * reach
	edge.y *= 1.0 + 0.35 * _rock.get_noise_1d(edge.x * 2.0)   # a broken skyline
	var p := _lip(a).lerp(edge, t)
	if span == 0 or span == SPANS:
		p.y = -1.0   # into the ground
	var lumps := 3.2 * _rock.get_noise_2d(p.x * 1.4, p.y * 2.2)
	var ledge := 0.9 * absf(_rock.get_noise_1d(p.y * 9.0))   # horizontal beds
	# the lip juts out; the cliff leans back as it rises
	var z := lumps + ledge + 1.6 * exp(-t * 9.0) - maxf(p.y - 6.0, 0.0) * 0.22
	return Vector3(p.x, p.y, z)


func _rock_colour(p: Vector3) -> Color:
	var bed := floori(p.y * 0.55 + 1.4 * _rock.get_noise_2d(p.x, p.y))
	var col: Color = ROCK[posmod(bed, ROCK.size())]
	return col.darkened(0.25 * clampf(-_rock.get_noise_2d(p.x * 4.0, p.y * 4.0) * 2.0, 0.0, 1.0))


func _face() -> MeshInstance3D:
	var st := _surface()
	for span in SPANS:
		for ring in RINGS:
			var a := _face_point(span, ring)
			var b := _face_point(span + 1, ring)
			var c := _face_point(span + 1, ring + 1)
			var d := _face_point(span, ring + 1)
			for tri: Array in [[a, b, c], [a, c, d]]:
				var colour := _rock_colour((tri[0] + tri[1] + tri[2]) / 3.0)
				if ring == 0:
					colour = colour.darkened(0.35)
				for v: Vector3 in [tri[0], tri[2], tri[1]]:
					st.set_color(colour)
					st.add_vertex(v)
	return _mesh(st, false)


## The passage behind the lip: unlit, darker with depth, closed with black.
func _throat() -> MeshInstance3D:
	var st := _surface()
	var ring_point := func(span: int, k: int) -> Vector3:
		var lip := _face_point(span, 0)
		var shrink := 1.0 - 0.055 * k
		var wobble := 0.9 * _rock.get_noise_2d(span * 5.0, k * 9.0) * minf(k, 1.0)
		return Vector3(lip.x * shrink + wobble + 0.12 * k * k * 0.2, lip.y * shrink + wobble,
			lip.z if k == 0 else -k * DEPTH_STEP_M)
	var tone := func(k: int) -> Color:
		return SHADE.lerp(BLACK, clampf(k / (DEPTH_STEPS - 2.0), 0.0, 1.0))
	for k in DEPTH_STEPS:
		for span in SPANS:
			var quad := [ring_point.call(span, k), ring_point.call(span + 1, k),
				ring_point.call(span + 1, k + 1), ring_point.call(span, k + 1)]
			var depth := [k, k, k + 1, k + 1]
			var facet := 1.0 + 0.5 * _rock.get_noise_2d(span * 11.0, k * 13.0)
			for i: int in [0, 1, 2, 0, 2, 3]:
				st.set_color((tone.call(depth[i]) as Color) * facet)
				st.add_vertex(quad[i])
	var back := -DEPTH_STEPS * DEPTH_STEP_M
	for span in SPANS:
		for v: Vector3 in [Vector3(0.0, -1.0, back), ring_point.call(span, DEPTH_STEPS),
				ring_point.call(span + 1, DEPTH_STEPS)]:
			st.set_color(BLACK)
			st.add_vertex(v)
	return _mesh(st, true)


## The light dying along the cave floor (the track itself runs on inside).
func _floor_shade() -> MeshInstance3D:
	var st := _surface()
	var depths := [2.5, -1.0, -5.0, -11.0, -DEPTH_STEPS * DEPTH_STEP_M]
	var alphas := [0.0, 0.45, 0.8, 0.97, 1.0]
	for k in depths.size() - 1:
		var half := MOUTH.x * 1.05
		var quad := [Vector3(-half, 0.16, depths[k]), Vector3(half, 0.16, depths[k]),
			Vector3(half, 0.16, depths[k + 1]), Vector3(-half, 0.16, depths[k + 1])]
		var a := [alphas[k], alphas[k], alphas[k + 1], alphas[k + 1]]
		for i: int in [0, 1, 2, 0, 2, 3]:
			st.set_color(Color(BLACK, a[i]))
			st.add_vertex(quad[i])
	var mi := _mesh(st, true)
	(mi.material_override as StandardMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return mi


## Rubble fallen from the face, heaped against the feet of the arch.
func _boulders() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 19
	for i in 34:
		var side := -1.0 if i % 2 == 0 else 1.0
		var size := rng.randf_range(0.35, 1.1) if i > 5 else rng.randf_range(1.4, 2.3)
		var x := side * (MOUTH.x + size * 0.4 + absf(rng.randfn(0.0, 5.0)))
		var stone := ArtKit.part(ArtKit.sphere(1.0, 1.5, 7),
			ArtKit.material(ROCK[rng.randi() % ROCK.size()].darkened(0.2), 1.0),
			Vector3(x, size * 0.3, rng.randf_range(0.5, 5.0)))
		stone.scale = Vector3(size, size * rng.randf_range(0.55, 0.9), size * rng.randf_range(0.7, 1.2))
		stone.rotation = Vector3(rng.randf_range(-0.4, 0.4), rng.randf() * TAU, rng.randf_range(-0.4, 0.4))
		add_child(stone)


## Fine dust breathing out of the dark.
func _dust() -> CPUParticles3D:
	var puff := QuadMesh.new()
	puff.size = Vector2(1.5, 1.0)
	var soft := GradientTexture2D.new()
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(0.5, 0.0)
	soft.gradient = Gradient.new()
	soft.gradient.colors = PackedColorArray([Color(1, 1, 1, 0.12), Color(1, 1, 1, 0.0)])
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = soft
	puff.material = mat
	var dust := CPUParticles3D.new()
	dust.mesh = puff
	dust.amount = 44
	dust.lifetime = 5.0
	dust.preprocess = 5.0
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = Vector3(MOUTH.x * 0.8, 0.6, 1.0)
	dust.position = Vector3(0.0, 0.6, 0.5)
	dust.direction = Vector3(0.0, 0.25, 1.0)
	dust.spread = 25.0
	dust.initial_velocity_min = 0.3
	dust.initial_velocity_max = 1.1
	dust.gravity = Vector3(0.0, 0.05, 0.0)
	dust.scale_amount_min = 0.6
	dust.scale_amount_max = 1.6
	dust.color = Color("b9744c")
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 1.0), Color(1, 1, 1, 0.0)])
	dust.color_ramp = fade
	return dust


static func _surface() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)   # faceted: rock, not clay
	return st


static func _mesh(st: SurfaceTool, unlit: bool) -> MeshInstance3D:
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 1.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if unlit:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.disable_fog = true
	mi.material_override = mat
	return mi
