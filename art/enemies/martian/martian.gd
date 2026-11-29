extends Node3D
## A rigged martian for the cliffhanger crowd: 2.2 m, origin on the ground
## between its feet, facing -Z like the Pursuer, standing in its rest pose.
## LICENCE UNCONFIRMED: see README.md beside this file.

const MODEL := preload("res://art/enemies/martian/martian.fbx")
const MATERIAL := preload("res://art/enemies/martian/martian_mat.tres")
const HEIGHT := 2.2


func _init() -> void:
	var model: Node3D = MODEL.instantiate()
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = MATERIAL
	# The skinned mesh's own bounds are in source units, so size it by the bones.
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var low := INF
	var high := -INF
	for bone in skeleton.get_bone_count():
		var y := skeleton.get_bone_global_rest(bone).origin.y
		low = minf(low, y)
		high = maxf(high, y)
	var s := HEIGHT / (high - low)
	model.scale = Vector3.ONE * s
	model.rotation.y = PI  # the model faces +Z
	model.position.y = -low * s
	add_child(model)
