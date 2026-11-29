class_name WreckScene
extends Node3D
## The 3D half of the "Rover lost" page: the rover still on Mars ground at dusk,
## the camera drifting slowly round it. `mangled` (destroyed): a wheel off, the
## mast bent, panels torn, scorch marks, smoke and sparks. Otherwise (flat
## battery) it is whole, dusty and dark. Call setup(), then update(t). Owner: D.

const Rover := preload("res://art/rover.tscn")
const SET_YAW := 2.4  # shows the camera the front and the left side
const LOOK_AT := Vector3(0.0, 0.55, 0.0)  # low, so the rover sits above the words
const EYE := Vector3(0.4, 2.8, 7.6)
const DRIFT_RAD := 0.2
const DRIFT_RATE := 0.12  # radians of the drift's sine per second
const LOST_WHEEL := Vector3(-1.02, 0.4, -0.9)  # front left
const CHAR := Color("1d1614")
const DUST := Color("8a5a44")

var mangled := true
var rover: Node3D
var mast: Node3D
var camera: Camera3D
var _set: Node3D  # rover, debris and effects, turned for the camera
var _soft: GradientTexture2D


func setup(is_mangled: bool) -> void:
	mangled = is_mangled
	_soft = _blob()
	_build_ground()
	_set = Node3D.new()
	_set.rotation.y = SET_YAW
	add_child(_set)
	rover = Rover.instantiate()
	_set.add_child(rover)
	_build_mast()
	_weather(0.45 if mangled else 0.4)
	if mangled:
		_wreck()
		_add_smoke(Vector3(-0.35, 1.15, 0.3))
		_add_sparks(Vector3(-0.95, 0.65, -0.95))
	camera = Camera3D.new()
	camera.fov = 42.0
	add_child(camera)
	camera.current = true
	update(0.0)


func update(t: float) -> void:
	var eye := (EYE - LOOK_AT).rotated(Vector3.UP, DRIFT_RAD * sin(t * DRIFT_RATE)) + LOOK_AT
	camera.position = eye
	camera.basis = Basis.looking_at(LOOK_AT - eye)


## The mast and camera head, on a pivot at the mast's foot.
func _build_mast() -> void:
	var foot := Vector3(0.0, 1.22, -0.72)
	mast = Node3D.new()
	mast.name = "MastPivot"
	mast.position = foot
	for part: Node3D in rover.get_children():
		if part.position.y > 1.3 and part.position.z < -0.55 and absf(part.position.x) < 0.4:
			rover.remove_child(part)
			part.position -= foot
			mast.add_child(part)
	rover.add_child(mast)


## Every light out, and dust (or soot) over the paint.
func _weather(amount: float) -> void:
	var done := {}
	for part: MeshInstance3D in rover.find_children("*", "MeshInstance3D", true, false):
		var mat := part.material_override as StandardMaterial3D
		if mat == null:
			continue
		if not done.has(mat):
			var dull: StandardMaterial3D = mat.duplicate()
			dull.emission_enabled = false
			dull.albedo_color = mat.albedo_color.lerp(CHAR if mangled else DUST, amount)
			dull.roughness = maxf(mat.roughness, 0.7)
			done[mat] = dull
		part.material_override = done[mat]


func _wreck() -> void:
	# Down on the corner that lost its wheel.
	rover.rotation = Vector3(-0.17, 0.0, 0.22)
	rover.position.y = -0.17
	var debris := Node3D.new()
	debris.name = "Debris"
	add_child(debris)
	debris.rotation.y = SET_YAW
	for part: Node3D in rover.get_children():
		if (part.name.begins_with("Wheel") or part.name.begins_with("Hub")) \
				and part.position.is_equal_approx(LOST_WHEEL):
			rover.remove_child(part)
			debris.add_child(part)
			part.position = Vector3(-2.2, 0.17, 1.3)  # flat on its side
			part.rotation = Vector3(0.1, 0.5, PI * 0.5)
		elif part.name.begins_with("Solar") and part.position.x < 0.0:
			part.position += Vector3(-0.22, 0.24, 0.1)  # one wing peeled up
			part.rotation = Vector3(0.12, 0.35, -0.55)
		elif part.name == "Deck":
			part.position += Vector3(0.06, 0.0, 0.04)  # knocked askew
			part.rotation.y = 0.12
		elif (part.name.begins_with("Wheel") or part.name.begins_with("Hub")) \
				and part.position.x < 0.0 and part.position.z > 0.5:
			part.rotation = Vector3(0.0, 0.3, 0.42)  # the back one splayed
		elif part.name == "Spine":
			part.position += Vector3(0.18, 0.08, 0.1)
			part.rotation = Vector3(-0.1, 0.5, 0.0)
		elif part.name.begins_with("Dish"):
			part.position += Vector3(0.12, -0.12, 0.0)
			part.rotation += Vector3(0.9, 0.0, -0.7)
		elif part.name == "Whip":
			part.position += Vector3(-0.2, -0.12, 0.0)
			part.rotation.z = 1.0
		elif part.name.begins_with("SidePanel") and part.position.x < 0.0 and part.position.z < 0.0:
			part.position += Vector3(-0.12, -0.12, 0.0)  # hanging off
			part.rotation = Vector3(0.5, 0.0, -0.45)
	mast.rotation = Vector3(0.8, 0.0, 0.85)
	# Shards of deck and solar panel thrown about.
	var paint := ArtKit.material(ArtKit.ROVER.lerp(CHAR, 0.35), 0.6, 0.2)
	var cells := ArtKit.material(Color("243766"), 0.3, 0.4)
	for i in 14:
		var shard := PrismMesh.new()
		shard.size = Vector3(0.1 + 0.28 * _noise(i, 1), 0.08 + 0.22 * _noise(i, 2), 0.03)
		var angle := TAU * _noise(i, 3)
		var away := 1.5 + 1.6 * _noise(i, 4)
		var piece := ArtKit.part(shard, cells if i % 3 == 0 else paint,
				Vector3(cos(angle) * away, 0.04, sin(angle) * away))
		piece.rotation = Vector3(PI * 0.5 + 0.3 * _noise(i, 5), TAU * _noise(i, 6), 0.0)
		debris.add_child(piece)
	# Scorch: on the ground under it, on the deck, the nose and down the left side.
	var up := Vector3(-PI * 0.5, 0.0, 0.0)
	var left := Vector3(0.0, -PI * 0.5, 0.0)
	_scorch(_set, Vector3(-0.5, 0.012, -0.3), Vector2(4.6, 4.0), up, 0.9)
	_scorch(_set, Vector3(-2.2, 0.014, 1.3), Vector2(1.6, 1.4), up, 0.7)
	_scorch(rover, Vector3(-0.4, 1.31, -0.4), Vector2(1.4, 1.3), up, 1.0)
	_scorch(rover, Vector3(0.2, 1.3, 0.35), Vector2(1.2, 1.4), up, 0.9)
	_scorch(rover, Vector3(-0.765, 0.92, -0.4), Vector2(1.3, 0.75), left, 1.0)
	_scorch(rover, Vector3(-0.77, 0.85, 0.6), Vector2(0.9, 0.6), left, 0.9)
	_scorch(rover, Vector3(-0.3, 0.9, -1.15), Vector2(1.0, 0.6), Vector3(0.0, PI, 0.0), 0.95)


func _scorch(parent: Node3D, at: Vector3, size: Vector2, facing: Vector3, strength: float) -> void:
	var quad := QuadMesh.new()
	quad.size = size
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.disable_fog = true  # the haze would wash it out
	mat.albedo_texture = _soft
	mat.albedo_color = Color(0.02, 0.012, 0.01, strength)
	var mark := ArtKit.part(quad, mat, at)
	mark.name = "Scorch"
	mark.rotation = facing
	parent.add_child(mark, true)


func _add_smoke(at: Vector3) -> void:
	var smoke := _particles(at, 44, 4.5, 0.6, Color(0.09, 0.07, 0.07, 0.8))
	smoke.name = "Smoke"
	smoke.direction = Vector3(0.25, 1.0, 0.0)
	smoke.spread = 12.0
	smoke.initial_velocity_min = 0.25
	smoke.initial_velocity_max = 0.5
	smoke.gravity = Vector3(0.06, 0.05, 0.0)
	smoke.scale_amount_min = 0.7
	smoke.scale_amount_max = 1.3
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.35))
	grow.add_point(Vector2(1.0, 1.0))
	smoke.scale_amount_curve = grow
	smoke.preprocess = 4.5  # already rising when the page opens


## Short bursts of hot streaks from the bare axle.
func _add_sparks(at: Vector3) -> void:
	var streak := BoxMesh.new()
	streak.size = Vector3(0.012, 0.13, 0.012)
	var hot := StandardMaterial3D.new()
	hot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hot.albedo_color = Color(4.0, 2.2, 0.6)  # bright enough to glow
	streak.material = hot
	var sparks := CPUParticles3D.new()
	sparks.name = "Sparks"
	sparks.mesh = streak
	sparks.position = at
	sparks.amount = 18
	sparks.lifetime = 0.9
	sparks.explosiveness = 0.85
	sparks.randomness = 0.6
	sparks.particle_flag_align_y = true
	sparks.direction = Vector3(-0.7, 0.8, -0.3)
	sparks.spread = 50.0
	sparks.initial_velocity_min = 1.2
	sparks.initial_velocity_max = 3.0
	sparks.gravity = Vector3(0.0, -3.7, 0.0)
	_set.add_child(sparks)


## Soft camera-facing puffs.
func _particles(at: Vector3, amount: int, lifetime: float, size: float,
		color: Color) -> CPUParticles3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size) * 2.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.albedo_texture = _soft
	mat.vertex_color_use_as_albedo = true
	quad.material = mat
	var p := CPUParticles3D.new()
	p.mesh = quad
	p.amount = amount
	p.lifetime = lifetime
	p.color = color
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.15, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color.WHITE, Color(1, 1, 1, 0.0)])
	p.color_ramp = fade
	p.position = at
	_set.add_child(p)
	return p


func _build_ground() -> void:
	var env := MarsEnvironment.new()
	add_child(env)
	env.apply_tier(4)
	env.set_visibility(25.0, 320.0)
	env.environment.tonemap_exposure = 0.62  # dusk
	var fill := DirectionalLight3D.new()  # back-lit by the low sun
	fill.light_color = Color("e8c4d0")
	fill.light_energy = 0.6
	fill.rotation_degrees = Vector3(-35.0, 25.0, 0.0)
	add_child(fill)
	add_child(ArtKit.part(ArtKit.rounded_box(Vector3(400.0, 1.0, 400.0), 0.05),
			ArtKit.material(Color("8a4f3a"), 0.95), Vector3(0.0, -0.5, 0.0)))
	var rock := ArtKit.material(Color("4c2c24"), 0.9, 0.0, 0.0, 0.4)
	for i in 110:
		var away := 3.0 + 30.0 * _noise(i, 7)
		var angle := TAU * _noise(i, 8)
		var size := 0.05 + 0.28 * _noise(i, 9) * _noise(i, 10)
		add_child(ArtKit.part(ArtKit.sphere(size, size * 1.3, 7), rock,
				Vector3(cos(angle) * away, 0.0, sin(angle) * away)))
	for i in 26:  # mesas on the horizon, lower where the sun sets
		var side := -100.0 + i * 8.0 + 4.0 * _noise(i, 13)
		var height := (2.0 + 7.0 * _noise(i, 11)) * clampf(absf(side - 14.0) / 40.0, 0.35, 1.0)
		add_child(ArtKit.part(ArtKit.rounded_box(Vector3(6.0 + 7.0 * _noise(i, 14), height, 8.0), 0.4),
				ArtKit.material(Color("6e3d33"), 0.95),
				Vector3(side, height * 0.5 - 0.5, -125.0 - 25.0 * _noise(i, 12))))


## A soft round alpha blob for smoke, sparks and scorch.
static func _blob() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.7), Color(1, 1, 1, 0.0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	return t


static func _noise(i: int, salt: int) -> float:
	return fposmod(sin(i * 12.9898 + salt * 78.233) * 43758.5453, 1.0)
