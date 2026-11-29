class_name EchoActor
extends Node3D
## An Echo up close (CB-003 §7.1): hunched and angular (about 2.6 m standing),
## the colour of the rock around it, flickering like a corrupted frame: whole
## frames drop out and horizontal slices of it slide sideways. set_flicker(t,
## amount) is a pure function of time, so every viewing tears the same way.
## set_gesture(0..1) swings the right arm up to throw.

const HIDE := Color("6e4a3e")
const DARK := Color("3b2b27")
const EYE := Color("ff6a3d")
const FRAMES_PER_S := 14.0
const SLICES := 5
const HEIGHT := 2.7

var _body: Node3D             # what flickers; the node itself follows the script
var _parts: Array[Node3D] = []
var _home: Array[float] = []  # each part's own x
var _arm: Node3D
var _forearm: Node3D


func _init() -> void:
	var skin := ArtKit.material(HIDE, 0.95, 0.0, 0.0, 0.35)
	var dark := ArtKit.material(DARK, 1.0)
	var eye := ArtKit.material(EYE, 0.5, 0.0, 2.5)
	_body = Node3D.new()
	add_child(_body)
	# Digitigrade legs: thigh forward, shin back, a blade of a foot.
	for x: float in [-0.32, 0.32]:
		_shard(_body, dark, Vector3(0.2, 0.75, 0.26), Vector3(x, 0.98, 0.14), Vector3(-0.55, 0.0, 0.0))
		_shard(_body, skin, Vector3(0.15, 0.75, 0.18), Vector3(x * 1.15, 0.4, 0.12), Vector3(0.6, 0.0, 0.0))
		_wedge(_body, dark, Vector3(0.2, 0.14, 0.55), Vector3(x * 1.2, 0.07, 0.1), Vector3.ZERO)
	_shard(_body, dark, Vector3(0.6, 0.3, 0.4), Vector3(0.0, 1.32, 0.0), Vector3(0.0, 0.4, 0.0))
	_wedge(_body, skin, Vector3(0.95, 0.95, 0.6), Vector3(0.0, 1.8, 0.05), Vector3(0.35, 0.0, PI))
	_wedge(_body, dark, Vector3(1.15, 0.45, 0.5), Vector3(0.0, 2.15, -0.06), Vector3(0.25, 0.0, 0.0))
	for i in 3:  # ridge of spines down the back
		_wedge(_body, skin, Vector3(0.18, 0.5, 0.22), Vector3((i - 1) * 0.3, 2.42 - absf(i - 1) * 0.1, -0.25),
				Vector3(-0.7, 0.0, (1 - i) * 0.35))
	_shard(_body, skin, Vector3(0.36, 0.3, 0.48), Vector3(0.0, 2.3, 0.36), Vector3(0.25, 0.0, 0.0))
	_shard(_body, eye, Vector3(0.28, 0.045, 0.04), Vector3(0.0, 2.31, 0.61), Vector3(0.25, 0.0, 0.0))
	# Long arms ending in blades; the right one throws.
	_shard(_body, skin, Vector3(0.17, 0.8, 0.2), Vector3(-0.66, 1.85, 0.05), Vector3(0.0, 0.0, -0.3))
	_wedge(_body, dark, Vector3(0.2, 1.0, 0.24), Vector3(-0.82, 1.03, 0.2), Vector3(-0.3, 0.0, PI))
	_arm = Node3D.new()
	_arm.position = Vector3(0.58, 2.14, 0.0)
	_body.add_child(_arm)
	_parts.append(_arm)
	_home.append(_arm.position.x)
	_shard(_arm, skin, Vector3(0.17, 0.8, 0.2), Vector3(0.1, -0.36, 0.0), Vector3(0.0, 0.0, 0.28))
	_forearm = Node3D.new()
	_forearm.position = Vector3(0.21, -0.72, 0.0)
	_arm.add_child(_forearm)
	_wedge(_forearm, dark, Vector3(0.2, 1.0, 0.24), Vector3(0.03, -0.46, 0.0), Vector3(0.0, 0.0, PI))
	set_gesture(0.0)


func set_gesture(g: float) -> void:
	_arm.rotation = Vector3(-2.6 * g, 0.0, 0.35 * g)
	_forearm.rotation.x = -0.4 - 0.9 * g


func set_flicker(t: float, amount: float) -> void:
	var frame := corruption(t, amount)
	_body.visible = frame["visible"]
	for i in _parts.size():
		var band := clampi(int(_parts[i].position.y / HEIGHT * SLICES), 0, SLICES - 1)
		_parts[i].position.x = _home[i] + frame["slices"][band]


## The frame shown at time t: {"visible": bool, "slices": [x offset, low to high]}.
static func corruption(t: float, amount: float) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(floori(t * FRAMES_PER_S))
	var slices: Array[float] = []
	slices.resize(SLICES)
	slices.fill(0.0)
	var roll := rng.randf()
	if roll < 0.18 * amount:
		return {"visible": false, "slices": slices}
	if roll < 0.65 * amount:
		for i in 2:
			slices[rng.randi() % SLICES] = rng.randf_range(0.12, 0.5) * (1.0 if rng.randf() < 0.5 else -1.0) * amount
	return {"visible": true, "slices": slices}


func _shard(parent: Node3D, mat: Material, size: Vector3, pos: Vector3, rot: Vector3) -> void:
	var box := BoxMesh.new()
	box.size = size
	_add(parent, box, mat, pos, rot)


func _wedge(parent: Node3D, mat: Material, size: Vector3, pos: Vector3, rot: Vector3) -> void:
	var prism := PrismMesh.new()
	prism.size = size
	_add(parent, prism, mat, pos, rot)


func _add(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot: Vector3) -> void:
	var mi := ArtKit.part(LowPoly.flat(mesh), mat, pos)
	mi.rotation = rot
	parent.add_child(mi)
	if parent == _body:
		_parts.append(mi)
		_home.append(pos.x)
