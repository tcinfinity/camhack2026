class_name VolcanicCone
extends Node3D
## An erupting cone beside the track: a black basalt flank with lava running
## down it, a glowing crater, a lava fountain and a tall ash column. The origin
## is the middle of its base. The rim glows with the crater's heat, a halo hangs
## over the crater, and from High up (LavaFX) the crater lights the flank.

const ROCK := Color("2b201e")
const SIDES := 56
const RINGS := 18
## Smooth bumps on the jagged outline, then gullies down it (fractions of the radius).
const JAG := 0.16
const GULLY := 0.05
## Smoke and sparks draw before the ash veil (-1) and the command markers (0).
const UNDER_VEIL := -2

var radius := 15.0
var height := 20.0
var _name := "cinder"

static var _soft: GradientTexture2D


func _init(cone_radius := 15.0, cone_height := 20.0, preset := "cinder", seed_value := 1) -> void:
	radius = cone_radius
	height = cone_height
	_name = preset
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	# a jagged outline that is smooth round the cone (no single-side spikes)
	var outline := FastNoiseLite.new()
	outline.seed = seed_value
	outline.frequency = 0.9
	outline.fractal_octaves = 3
	var gullies := FastNoiseLite.new()
	gullies.seed = seed_value + 7
	gullies.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	gullies.frequency = 2.6
	gullies.fractal_octaves = 2
	var jag: Array[float] = []
	for i in SIDES:
		var a := TAU * i / SIDES
		jag.append(1.0 + JAG * outline.get_noise_2d(cos(a), sin(a))
			- GULLY * (0.5 + 0.5 * gullies.get_noise_2d(cos(a), sin(a))))
	add_child(_flank(jag))
	for i in 4:
		add_child(_streak(rng.randi_range(0, SIDES - 1), rng.randf_range(0.45, 1.0), jag,
			rng.randf_range(0.9, 2.2)))
	var pool := ArtKit.part(ArtKit.cylinder(radius * 0.2, 0.5, SIDES),
		VolcanicLook.lava_material(_name, radius * 0.4, 0.4))
	pool.position.y = height - 0.8
	add_child(pool)
	add_child(_spit(60, 2.2, 6.0, 13.0, 24.0, 0.0))    # a steady spatter ...
	add_child(_spit(44, 2.8, 10.0, 18.0, 15.0, 0.85))  # ... and gouts
	add_child(_ash())
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * radius * 1.5
	quad.material = LavaFX.halo_material(Color(1.0, 0.42, 0.1, 0.7), 1.0)
	var halo := MeshInstance3D.new()
	halo.mesh = quad
	halo.position.y = height + radius * 0.15
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(halo)
	var light := LavaLight.new(LavaFX.LIGHT, 9.0, radius * 1.4, GraphicsSettings.HIGH)
	light.position.y = height + 2.5
	light.distance_fade_begin = 140.0
	light.distance_fade_length = 40.0
	add_child(light)


## Where lava bombs leave from, in this node's space.
func crater() -> Vector3:
	return Vector3(0.0, height, 0.0)


## A point on the flank: side `i`, `t` 0 at the foot .. 1 at the crater rim.
func _point(i: int, t: float, jag: Array[float], out := 0.0) -> Vector3:
	var a := TAU * i / SIDES
	# concave profile: steep near the top, spreading at the foot
	var r := lerpf(radius, radius * 0.26, pow(t, 0.7)) * lerpf(jag[i % SIDES], 1.0, t * 0.6) + out
	# a ragged rim: some sides stand a little higher than others
	var notch := 1.0 - 0.35 * (1.0 - jag[(i * 7) % SIDES]) * t * t
	return Vector3(cos(a) * r, height * t * notch, sin(a) * r)


func _flank(jag: Array[float]) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# a shared grid, so the normals are smooth and no facet shows
	for ring in RINGS + 1:
		for i in SIDES + 1:
			st.add_vertex(_point(i, float(ring) / RINGS, jag))
	var w := SIDES + 1
	for ring in RINGS:
		for i in SIDES:
			var k := ring * w + i
			for v: int in [k, k + w, k + w + 1, k, k + w + 1, k + 1]:
				st.add_index(v)
	st.generate_normals()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://art/volcanic/cone_rock.gdshader")
	mat.set_shader_parameter("rock", ROCK)
	mat.set_shader_parameter("warm", VolcanicLook.colour(VolcanicLook.preset(_name)["lava"]["warm"]))
	mat.set_shader_parameter("height", height)
	return ArtKit.part(st.commit(), LavaFX.track(mat))


## A tongue of lava from the rim down side `i`, `reach` of the way to the foot.
func _streak(i: int, reach: float, jag: Array[float], width: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 10
	var pts: Array = []
	var along := 0.0
	var last := Vector3.ZERO
	for s in steps + 1:
		var t := 1.0 - reach * s / steps
		var centre := _point(i, t, jag, 0.35).lerp(_point(i + 1, t, jag, 0.35), 0.5)
		var side := Vector3(-centre.z, 0.0, centre.x).normalized() * width * 0.5
		side *= 0.5 + 0.5 * sin(s * 1.9 + i) * 0.4 + float(s) / steps * 0.5
		if s > 0:
			along += centre.distance_to(last)
		last = centre
		pts.append([centre - side, centre + side, along])
	for s in steps:
		var a: Array = pts[s]
		var b: Array = pts[s + 1]
		for v: Array in [[a[0], 0.0, a[2]], [b[0], 0.0, b[2]], [b[1], 1.0, b[2]],
				[a[0], 0.0, a[2]], [b[1], 1.0, b[2]], [a[1], 1.0, a[2]]]:
			st.set_uv(Vector2(v[1], v[2]))
			st.add_vertex(v[0])
	return ArtKit.part(st.commit(), VolcanicLook.lava_material(_name, width, 1.6))


## Lava drops spat from the top, falling back on ballistic arcs.
func _spit(amount: int, lifetime: float, slow: float, fast: float, spread: float,
		bursts: float) -> CPUParticles3D:
	var drops := LavaSpray.drops(amount, lifetime, slow, fast, spread, 0.26)
	drops.preprocess = lifetime
	drops.explosiveness = bursts
	drops.randomness = 0.6
	drops.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	drops.emission_sphere_radius = radius * 0.1
	drops.position.y = height - 0.5
	return drops


func _ash() -> CPUParticles3D:
	var ash := CPUParticles3D.new()
	ash.amount = 84
	ash.lifetime = 11.0
	ash.preprocess = 11.0
	ash.randomness = 0.5
	ash.scale_amount_min = 0.6
	ash.scale_amount_max = 1.25
	ash.draw_order = CPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	ash.position.y = height
	ash.direction = Vector3.UP
	ash.spread = 9.0
	ash.gravity = Vector3(0.35, 0.0, 0.0)   # the wind leans the column over
	ash.initial_velocity_min = 3.2
	ash.initial_velocity_max = 4.6
	ash.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	ash.emission_sphere_radius = radius * 0.12
	ash.angle_min = -180.0
	ash.angle_max = 180.0
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.35))
	grow.add_point(Vector2(1.0, 1.0))
	ash.scale_amount_curve = grow
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.12, 0.35, 1.0])
	ramp.colors = PackedColorArray([Color(1.0, 0.42, 0.1, 0.9), Color(0.34, 0.1, 0.05, 0.9),
		Color(0.1, 0.07, 0.07, 0.8), Color(0.12, 0.08, 0.08, 0.0)])
	ash.color_ramp = ramp
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * radius * 0.85
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://art/volcanic/ash_puff.gdshader")
	mat.render_priority = UNDER_VEIL
	quad.material = mat
	ash.mesh = quad
	return ash


static func _soft_texture() -> GradientTexture2D:
	if _soft == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
		g.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.75), Color(1, 1, 1, 0.0)])
		_soft = GradientTexture2D.new()
		_soft.gradient = g
		_soft.fill = GradientTexture2D.FILL_RADIAL
		_soft.fill_from = Vector2(0.5, 0.5)
		_soft.fill_to = Vector2(0.5, 0.0)
	return _soft


## A soft round blob for smoke and ash particles; their colour tints it.
static func puff_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.render_priority = UNDER_VEIL
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _soft_texture()
	return mat


## A glowing round billboard for sparks and embers: `tint` times `gain` times
## the lava's gain (HDR, so glow picks it up; LavaFX keeps it per quality).
static func glow_material(tint: Color, gain: float) -> StandardMaterial3D:
	var mat := LavaFX.glow_material(Color(tint, 1.0), gain)
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.render_priority = UNDER_VEIL
	mat.albedo_texture = _soft_texture()
	return mat
