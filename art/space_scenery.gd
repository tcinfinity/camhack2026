class_name SpaceScenery
extends Node3D
## Cosmetic surroundings of the asteroid field: the nebula backdrop, a belt of
## distant rocks and streaming dust. Nothing here collides or is tracked, and
## the rocks keep LAUNCH_SCENERY_CLEAR_M away from the flight axis so none can
## be read as a threat.

const SKY := preload("res://art/space_sky.gdshader")
const SKY_RADIUS := 700.0      # behind Mars and the launch stars
const SEGMENT := 150.0         # rocks repeat every this many metres
const DUST_SEGMENT := 60.0
const ROCK_DRIFT := 5.0        # m/s past the ship (slow: they are far away)
const DUST_SPEED := 22.0

## Centres of the belt rocks of one segment.
var rock_positions := PackedVector3Array()

var _belt := Node3D.new()
var _dust := Node3D.new()


func _init() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	_make_sky()
	add_child(_belt)
	add_child(_dust)
	_make_belt(rng)
	_make_dust(rng)


## Move the belt and dust for `t` seconds of flight (they wrap seamlessly).
func scroll(t: float) -> void:
	_belt.position.z = fmod(t * ROCK_DRIFT, SEGMENT)
	_dust.position.z = fmod(t * DUST_SPEED, DUST_SEGMENT)


func _make_sky() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = SKY_RADIUS
	sphere.height = SKY_RADIUS * 2.0
	var mat := ShaderMaterial.new()
	mat.shader = SKY
	var mi := MeshInstance3D.new()
	mi.mesh = sphere
	mi.material_override = mat
	add_child(mi)


func _make_belt(rng: RandomNumberGenerator) -> void:
	var shapes := 3
	var per_shape := Tuning.LAUNCH_SCENERY_ROCKS / shapes
	var material := AsteroidMesh.material().duplicate() as ShaderMaterial
	material.set_shader_parameter("brightness", 0.45)   # dimmer than the threats
	material.set_shader_parameter("haze_start", 20.0)
	material.set_shader_parameter("haze_end", 230.0)
	for shape in shapes:
		var placed: Array[Transform3D] = []
		for i in per_shape:
			var angle := rng.randf_range(0.0, TAU)
			var out := Tuning.LAUNCH_SCENERY_CLEAR_M + pow(rng.randf(), 1.6) * 95.0
			var at := Vector3(cos(angle) * out * 1.25, sin(angle) * out, -rng.randf_range(0.0, SEGMENT))
			var size := rng.randf_range(0.8, 3.5) if rng.randf() < 0.9 else rng.randf_range(7.0, 12.0)
			var turn := Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU))
			placed.append(Transform3D(turn.scaled(Vector3.ONE * size), at))
			rock_positions.append(at)
		# three copies: behind the ship, the visible stretch and the far one
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = AsteroidMesh.get_mesh(shape)
		multi.instance_count = placed.size() * 2
		for i in placed.size():
			multi.set_instance_transform(i, placed[i])
			multi.set_instance_transform(i + placed.size(),
				placed[i].translated(Vector3(0.0, 0.0, -SEGMENT)))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = multi
		mi.material_override = material
		_belt.add_child(mi)


func _make_dust(rng: RandomNumberGenerator) -> void:
	var mote := SphereMesh.new()
	mote.radius = 0.5
	mote.height = 1.0
	mote.radial_segments = 4
	mote.rings = 2
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mote
	multi.instance_count = Tuning.LAUNCH_DUST * 2
	for i in Tuning.LAUNCH_DUST:
		var angle := rng.randf_range(0.0, TAU)
		var out := rng.randf_range(4.0, 28.0)
		var at := Vector3(cos(angle) * out * 1.4, sin(angle) * out, -rng.randf_range(0.0, DUST_SEGMENT))
		var size := rng.randf_range(0.015, 0.05)
		# drawn out along the direction of travel
		var t := Transform3D(Basis.from_scale(Vector3(size, size, size * 9.0)), at)
		multi.set_instance_transform(i, t)
		multi.set_instance_transform(i + Tuning.LAUNCH_DUST,
			t.translated(Vector3(0.0, 0.0, -DUST_SEGMENT)))
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.75, 0.68, 0.62, 0.35)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = multi
	mi.material_override = mat
	_dust.add_child(mi)
