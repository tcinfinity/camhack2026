class_name Pursuer
extends Node3D
## CB-004 §2: the chase pursuer, the sculpted Martian boss. The origin is on the
## ground between its feet and it faces -Z, the way the road runs. The model has
## no rig, so the run is a lurch of the whole body: bob, roll, twist and lean.
## Set `position` to move it and `pace` to set how hard it runs.

const MODEL := preload("res://art/enemies/martian_boss_game.glb")
const HEIGHT := 2.4
const STEPS_PER_S := 2.6
const BOB_M := 0.18
const ROLL := 0.07    # radians, onto the planted foot
const TWIST := 0.10
const LEAN := 0.16    # forward, at full pace

## 0 stands still, 1 is a full run.
@export var pace := 1.0

var _body := Node3D.new()
var _stride := 0.0   # radians; one step is PI


func _init() -> void:
	add_child(_body)
	var model: Node3D = MODEL.instantiate()
	var box := AABB()
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		box = mesh.get_aabb() if box.size == Vector3.ZERO else box.merge(mesh.get_aabb())
	var s := HEIGHT / box.size.y
	model.scale = Vector3.ONE * s
	model.rotation.y = PI  # the sculpt faces +Z
	model.position.y = -box.position.y * s
	_body.add_child(model)


func _process(delta: float) -> void:
	animate(delta)


## Advances the lurch by `delta` seconds.
func animate(delta: float) -> void:
	_stride = fmod(_stride + delta * STEPS_PER_S * PI, TAU)
	var side := sin(_stride)
	_body.position.y = absf(side) * BOB_M * pace
	_body.rotation = Vector3(-LEAN * pace, side * TWIST * pace, side * ROLL * pace)
