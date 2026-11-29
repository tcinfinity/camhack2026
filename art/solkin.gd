extends Node3D
## A Solkin: the same species as the Echo martian (art/enemies/martian/), on the
## friendly side. Its own green skin, arms held lower, and a lit
## collar and two antennae it talks with: set_glow(0..1) is one pulse,
## set_gesture(0..1) raises the right hand. Stands on its origin, faces +Z.

const MARTIAN := preload("res://art/enemies/martian/martian.tscn")
const SKIN := preload("res://art/solkin_mat.tres")
const GLOW := Color("4fd99a")
const ROAD_HEIGHT := 2.8
const REST_ENERGY := 0.25
const PULSE_ENERGY := 2.6
const ARM_EASE := 0.5   # radians each arm drops from the martian's spread rest pose
const RAISE := 1.5       # radians the right arm swings up and forward

var _core: StandardMaterial3D
var _light: OmniLight3D
var _skeleton: Skeleton3D
var _age := 0.0


func _init(height := ROAD_HEIGHT) -> void:
	var body: Node3D = MARTIAN.instantiate()
	for mesh: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = SKIN
	_skeleton = body.find_children("*", "Skeleton3D", true, false)[0]
	# Everything is laid out on the 2.2 m martian, then sized as one.
	var figure := Node3D.new()
	figure.scale = Vector3.ONE * (height / body.HEIGHT)
	add_child(figure)
	figure.add_child(body)

	_core = ArtKit.material(GLOW, 0.4, 0.0, REST_ENERGY)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.13
	ring.outer_radius = 0.18
	var collar := ArtKit.part(ring, _core, Vector3(0.0, 1.7, -0.01))
	collar.name = "Collar"
	collar.rotation.x = 0.3   # dips towards the chest
	figure.add_child(collar)
	var stalk := CylinderMesh.new()
	stalk.top_radius = 0.007
	stalk.bottom_radius = 0.014
	stalk.height = 0.25
	for side: float in [-1.0, 1.0]:
		var root := Vector3(0.045 * side, 1.93, 0.05)
		var tip := Vector3(0.15 * side, 2.15, 0.04)
		var antenna := ArtKit.part(stalk, SKIN, (root + tip) * 0.5)
		antenna.basis = Basis(Quaternion(Vector3.UP, (tip - root).normalized()))
		figure.add_child(antenna)
		figure.add_child(ArtKit.part(ArtKit.sphere(0.028, 0.056, 12), _core, tip))

	_light = OmniLight3D.new()
	_light.light_color = GLOW
	_light.omni_range = 5.0
	_light.position = Vector3(0.0, 1.6, 0.7)
	figure.add_child(_light)
	set_glow(0.0)
	set_gesture(0.0)


## 0 = resting glimmer, 1 = the peak of a pulse.
func set_glow(level: float) -> void:
	_core.emission_energy_multiplier = lerpf(REST_ENERGY, PULSE_ENERGY, level)
	_light.light_energy = lerpf(0.3, 1.8, level)


func set_gesture(g: float) -> void:
	_swing("mixamorig_LeftArm", Basis(Vector3.BACK, -ARM_EASE))
	_swing("mixamorig_RightArm",
			Basis(Vector3.RIGHT, -RAISE * g) * Basis(Vector3.BACK, ARM_EASE * (1.0 - g)))


func _process(delta: float) -> void:
	_age += delta
	rotation.z = sin(_age * 0.7) * 0.012   # nothing a Solkin does is quick


## Turns a bone from its rest pose by `by`, given in the skeleton's own axes.
func _swing(bone_name: String, by: Basis) -> void:
	var bone := _skeleton.find_bone(bone_name)
	var parent := _skeleton.get_bone_global_rest(_skeleton.get_bone_parent(bone)).basis.orthonormalized()
	var rest := _skeleton.get_bone_global_rest(bone).basis.orthonormalized()
	var local := parent.inverse() * by * rest
	_skeleton.set_bone_pose_rotation(bone, local.get_rotation_quaternion())
