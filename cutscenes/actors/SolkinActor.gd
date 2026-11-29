class_name SolkinActor
extends Node3D
## A Solkin up close (CB-003 §7.1): tall (about 3.2 m), slender, softly glowing
## Lumenite cyan, slow gestures. It talks with the light in its chest and crown:
## set_glow(0..1) is one pulse, set_gesture(0..1) raises the right arm, open.
## art/solkin.gd stays the distant road-side figure of the runner.

const GLOW := Color("66e0eb")
const SKIN := Color("5f98a6")
const REST_ENERGY := 0.5
const PULSE_ENERGY := 3.2

var _core: StandardMaterial3D
var _light: OmniLight3D
var _arm: Node3D        # right shoulder pivot
var _forearm: Node3D
var _head: Node3D
var _age := 0.0


func _init() -> void:
	var skin := ArtKit.material(SKIN, 0.55, 0.1, 0.0, 0.8)
	skin.emission_enabled = true
	skin.emission = GLOW
	skin.emission_energy_multiplier = 0.16
	_core = ArtKit.material(GLOW, 0.4, 0.0, REST_ENERGY)
	for x: float in [-0.14, 0.14]:
		_limb(self, skin, Vector3(x, 1.7, 0.0), Vector3(x * 1.7, 0.0, 0.04), 0.06)
	# A narrow waist widening to the shoulders.
	_limb(self, skin, Vector3(0.0, 1.65, 0.0), Vector3(0.0, 2.0, 0.0), 0.11)
	_limb(self, skin, Vector3(0.0, 2.0, 0.0), Vector3(0.0, 2.45, 0.0), 0.17)
	_limb(self, skin, Vector3(-0.27, 2.47, 0.0), Vector3(0.27, 2.47, 0.0), 0.07)
	_limb(self, skin, Vector3(0.0, 2.45, 0.0), Vector3(0.0, 2.75, 0.0), 0.045)
	var heart := ArtKit.part(ArtKit.sphere(0.085, 0.24), _core, Vector3(0.0, 2.22, 0.14))
	add_child(heart)

	_head = Node3D.new()
	_head.position.y = 2.75
	add_child(_head)
	_head.add_child(ArtKit.part(ArtKit.sphere(0.17, 0.52), skin, Vector3(0.0, 0.22, 0.0)))
	_head.add_child(ArtKit.part(ArtKit.sphere(0.035, 0.24, 12), _core, Vector3(0.0, 0.5, 0.0)))
	for x: float in [-0.07, 0.07]:
		_head.add_child(ArtKit.part(ArtKit.sphere(0.03, 0.035, 10), _core, Vector3(x, 0.22, 0.155)))

	# Left arm hangs; the right one has a shoulder and an elbow to move.
	_limb(self, skin, Vector3(-0.27, 2.47, 0.0), Vector3(-0.38, 1.85, 0.0), 0.04)
	_limb(self, skin, Vector3(-0.38, 1.85, 0.0), Vector3(-0.4, 1.15, 0.06), 0.03)
	_arm = Node3D.new()
	_arm.position = Vector3(0.27, 2.47, 0.0)
	add_child(_arm)
	_limb(_arm, skin, Vector3.ZERO, Vector3(0.0, -0.63, 0.0), 0.04)
	_forearm = Node3D.new()
	_forearm.position.y = -0.63
	_arm.add_child(_forearm)
	_limb(_forearm, skin, Vector3.ZERO, Vector3(0.0, -0.66, 0.0), 0.03)
	_forearm.add_child(ArtKit.part(ArtKit.sphere(0.055, 0.12, 12), _core, Vector3(0.0, -0.72, 0.0)))

	_light = OmniLight3D.new()
	_light.light_color = GLOW
	_light.omni_range = 7.0
	_light.position = Vector3(0.0, 2.2, 0.6)
	add_child(_light)
	set_glow(0.0)
	set_gesture(0.0)


## 0 = resting glimmer, 1 = the peak of a pulse.
func set_glow(level: float) -> void:
	_core.emission_energy_multiplier = lerpf(REST_ENERGY, PULSE_ENERGY, level)
	_light.light_energy = lerpf(0.35, 2.4, level)


func set_gesture(g: float) -> void:
	_arm.rotation = Vector3(-0.9 * g, 0.0, 0.14 + 0.45 * g)
	_forearm.rotation.x = -1.1 * g


func _process(delta: float) -> void:
	_age += delta
	# A slow sway and nod: nothing a Solkin does is quick.
	rotation.z = sin(_age * 0.7) * 0.012
	_head.rotation.x = sin(_age * 0.45) * 0.05


func _limb(parent: Node3D, mat: Material, from: Vector3, to: Vector3, radius: float) -> void:
	var along := to - from
	var capsule := CapsuleMesh.new()
	capsule.radius = radius
	capsule.height = along.length() + radius * 2.0
	capsule.radial_segments = 16
	var mi := ArtKit.part(capsule, mat, (from + to) * 0.5)
	mi.basis = Basis(Quaternion(Vector3.UP, along.normalized()))
	parent.add_child(mi)
