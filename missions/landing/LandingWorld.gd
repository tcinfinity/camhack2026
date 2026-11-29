class_name LandingWorld
extends Node3D
## The 3D side of the landing: Mars ground under a camera that looks straight
## down from the lander's nose, the engine flames at the edges of the picture,
## the lander's shadow, dust thrown up near the ground and the storm closing in.
## update() takes the DISPLAYED state. Light and sky come from MarsEnvironment
## (CONTRACTS §9). Owner: E.
##
## World x = lander pos.x, world z = -pos.y (screen-up is -z), y = altitude.

const GROUND_SHADER := preload("res://missions/landing/mars_ground.gdshader")
const NOSE_M := 1.8             # camera height above the footpads
const DUST_FROM_M := 28.0       # engines start throwing dust below this
# Just inside the corners of the picture (camera 74 deg tall, 16:9).
const NOZZLES: Array[Vector3] = [Vector3(-1.75, -1.4, -0.88), Vector3(1.75, -1.4, -0.88),
	Vector3(-1.75, -1.4, 0.88), Vector3(1.75, -1.4, 0.88)]

var camera := Camera3D.new()

var _env := MarsEnvironment.new()
var _engines := Node3D.new()
var _plumes: Array[MeshInstance3D] = []
var _dust: GPUParticles3D
var _shadow := Node3D.new()
var _noise := FastNoiseLite.new()
var _time := 0.0


func _init() -> void:
	_noise.seed = 12
	_noise.frequency = 1.0
	_env.preset = "top_down"
	add_child(_env)
	_build_ground()
	_build_rocks()
	_build_pad()
	_build_lander()
	_build_dust()
	camera.fov = 74.0
	camera.near = 0.1
	camera.far = 900.0
	camera.current = true
	add_child(camera)


func update(state: Dictionary, dt: float) -> void:
	_time += dt
	var at: Vector3 = state["position"]
	var tilt: Vector2 = state["tilt"]
	var level: float = state["level"]
	var burning: bool = state["engines"]
	var alt := maxf(at.y, 0.0)
	var down := Vector3(at.x, alt + NOSE_M, -at.z)
	# Shake from the engines and the storm's buffeting.
	var amount := (0.02 if burning else 0.0) + 0.015 * (state["wind"] as Vector2).length()
	if state["outcome"] != "":
		amount = 0.0
	var shake := Vector3(_noise.get_noise_2d(_time * 17.0, 0.0), 0.0,
		_noise.get_noise_2d(_time * 21.0, 9.0)) * amount
	# Looking straight down; leaning tips the view towards the lean.
	var basis := Basis(Vector3.RIGHT, -PI * 0.5)
	basis = Basis(Vector3.BACK, tilt.x) * Basis(Vector3.RIGHT, tilt.y) * basis
	camera.position = down + shake
	camera.basis = basis
	_engines.position = camera.position
	_engines.basis = basis * Basis(Vector3.RIGHT, PI * 0.5)

	var flicker := 1.0 + 0.22 * _noise.get_noise_1d(_time * 31.0)
	for p in _plumes:
		p.visible = burning
		p.scale = Vector3(1.0, (0.45 + 0.8 * level) * flicker, 1.0)
		(p.material_override as ShaderMaterial).set_shader_parameter("power", 0.4 + 0.35 * level)

	var near := clampf(1.0 - alt / DUST_FROM_M, 0.0, 1.0)
	_dust.emitting = burning and near > 0.02
	_dust.amount_ratio = clampf(near * (0.5 + level), 0.05, 1.0)
	_dust.position = Vector3(down.x, 0.3, down.z)
	# The shadow slides under the lander as it comes down.
	_shadow.position = Vector3(down.x + alt * 0.22 + 1.4, 0.05, down.z - alt * 0.12 - 0.6)

	# The storm: visibility closes and opens in slow waves, worse up high.
	var wave := 0.5 + 0.5 * sin(_time * 0.7) * sin(_time * 0.23 + 1.0)
	var see := lerpf(1.5, 1.05, wave) * maxf(alt, 14.0) + 14.0
	_env.set_visibility(see * 0.25, see * 1.35)


func _build_ground() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = GROUND_SHADER
	mat.set_shader_parameter("noise", EarthFx.noise_texture(29, 0.03))
	var plane := PlaneMesh.new()
	plane.size = Vector2(1400, 1400)
	add_child(ArtKit.part(plane, mat))


## Boulders and pebbles, as two MultiMeshes so they are cheap.
func _build_rocks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 212
	for spec: Array in [[260, 110.0, 0.5, 2.6], [900, 45.0, 0.08, 0.45]]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = ArtKit.sphere(0.5, 1.0, 10)
		mm.instance_count = spec[0]
		for i in mm.instance_count:
			var at := Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * float(spec[1])
			var s := rng.randf_range(spec[2], spec[3])
			var turn := Basis(Vector3.UP, rng.randf() * TAU).scaled(
				Vector3(s, s * rng.randf_range(0.35, 0.65), s * rng.randf_range(0.6, 1.0)))
			mm.set_instance_transform(i, Transform3D(turn, Vector3(at.x, s * 0.08, at.y)))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = ArtKit.material(ArtKit.BOULDER.lightened(0.08), 0.9)
		add_child(mi)


## The landing pad at the centre: a bright ring, a cross and four beacons.
func _build_pad() -> void:
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color = Color(0.45, 0.92, 1.0)
	var radius := Tuning.LANDING_PAD_M
	for spec: Array in [[radius, 0.45], [radius * 0.4, 0.25]]:
		var ring := TorusMesh.new()
		ring.outer_radius = spec[0]
		ring.inner_radius = float(spec[0]) - float(spec[1])
		ring.rings = 64
		var mi := ArtKit.part(ring, paint, Vector3(0.0, 0.4, 0.0))
		mi.scale.y = 0.15
		add_child(mi)
	for arm: Vector3 in [Vector3(radius * 0.6, 0.05, 0.25), Vector3(0.25, 0.05, radius * 0.6)]:
		add_child(ArtKit.part(ArtKit.rounded_box(arm, 0.02), paint, Vector3(0.0, 0.4, 0.0)))
	for i in 4:
		var a := TAU * i / 4.0 + PI * 0.25
		add_child(ArtKit.part(ArtKit.sphere(0.35, 0.7, 10), paint,
			Vector3(cos(a), 0.0, sin(a)) * radius + Vector3(0.0, 0.6, 0.0)))


## What the nose camera sees of its own craft: four engines and their flames,
## and the lander's shadow on the ground.
func _build_lander() -> void:
	add_child(_engines)
	var metal := ArtKit.material(Color("6c6a70"), 0.4, 0.85)
	var bell := EarthFx.lathe(PackedVector2Array([Vector2(0.17, -0.18), Vector2(0.12, 0.0),
		Vector2(0.07, 0.18)]), 18)
	for at in NOZZLES:
		_engines.add_child(ArtKit.part(bell, metal, at))
		var strut := ArtKit.part(ArtKit.cylinder(0.04, 1.0, 8), metal, at * Vector3(1.12, 1.0, 1.12))
		strut.rotation = Vector3(at.z * 0.4, 0.0, -at.x * 0.3)
		_engines.add_child(strut)
		var plume := EarthFx.plume(0.065, 1.4)
		plume.position = at + Vector3(0.0, -0.18, 0.0)
		# Thin blue-white descent engines: they show against the orange ground
		# and frame the view without washing it out.
		var mat := plume.material_override as ShaderMaterial
		mat.set_shader_parameter("core", Color(0.85, 0.92, 1.0))
		mat.set_shader_parameter("edge", Color(0.25, 0.4, 1.0))
		_engines.add_child(plume)
		_plumes.append(plume)

	var shade := StandardMaterial3D.new()
	shade.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shade.albedo_color = Color(0.06, 0.02, 0.02, 0.55)
	add_child(_shadow)
	_shadow.add_child(ArtKit.part(ArtKit.cylinder(0.8, 0.02, 24), shade))
	for i in 4:
		var a := TAU * i / 4.0 + PI * 0.25
		var dir := Vector3(cos(a), 0.0, sin(a))
		var leg := ArtKit.part(ArtKit.rounded_box(Vector3(0.9, 0.02, 0.14), 0.01), shade, dir * 1.1)
		leg.rotation.y = -a
		_shadow.add_child(leg)
		_shadow.add_child(ArtKit.part(ArtKit.cylinder(0.24, 0.02, 12), shade, dir * 1.65))


func _build_dust() -> void:
	_dust = EarthFx.particles({"amount": 260, "life": 1.7, "direction": Vector3(1, 0.05, 0),
		"spread": 180.0, "flatness": 0.94, "speed": Vector2(5.0, 13.0), "damping": Vector2(1.5, 3.0),
		"gravity": Vector3(0.0, 0.5, 0.0), "size": 1.7, "grow": Vector2(0.5, 2.8),
		"box": Vector3(1.2, 0.1, 1.2), "turbulence": 1.5,
		"colors": [Color(0.85, 0.55, 0.36, 0.0), Color(0.85, 0.55, 0.36, 0.38), Color(0.8, 0.55, 0.4, 0.0)],
		"offsets": [0.0, 0.15, 1.0]})
	add_child(_dust)
