extends RefCounted
## Ways for the rigged martian to stand, so a crowd of them is not one figure
## copied. Turns are radians from the rest pose in the skeleton's own axes
## (+X its left, +Z the way it faces).

## pose -> [lower the arms, swing left arm forward, right arm forward,
##          bend the back forward, turn the head, bend the knees]
const POSES := {
	"watch": [0.75, 0.1, 0.1, 0.05, 0.45, 0.0],
	"point": [0.7, 0.15, 1.6, -0.05, -0.35, 0.0],
	"lean": [0.45, 0.7, 0.55, 0.45, 0.15, 0.15],
	"crouch": [0.4, 0.9, 0.35, 0.5, -0.2, 1.0],
}
const HIPS_DROP := 0.38   # model metres the body sinks at full knee bend


static func apply(model: Node3D, pose: String) -> void:
	var skeletons := model.find_children("*", "Skeleton3D", true, false)
	if not POSES.has(pose) or skeletons.is_empty():
		return
	var s: Skeleton3D = skeletons[0]
	var p: Array = POSES[pose]
	var down: float = p[0]
	var back: float = p[3]
	var knees: float = p[5]
	_swing(s, "mixamorig_LeftArm", Basis(Vector3.RIGHT, -p[1]) * Basis(Vector3.BACK, -down))
	# A raised arm is not lowered first, or it would point across the body.
	_swing(s, "mixamorig_RightArm",
			Basis(Vector3.RIGHT, -p[2]) * Basis(Vector3.BACK, down * clampf(1.0 - p[2] / 1.6, 0.0, 1.0)))
	_swing(s, "mixamorig_LeftForeArm", Basis(Vector3.RIGHT, -0.35))
	_swing(s, "mixamorig_Spine", Basis(Vector3.RIGHT, back * 0.6))
	_swing(s, "mixamorig_Spine2", Basis(Vector3.RIGHT, back * 0.4))
	_swing(s, "mixamorig_Head", Basis(Vector3.UP, p[4]) * Basis(Vector3.RIGHT, -back * 0.7))
	if knees > 0.0:
		for side: String in ["Left", "Right"]:
			_swing(s, "mixamorig_%sUpLeg" % side, Basis(Vector3.RIGHT, -1.0 * knees))
			_swing(s, "mixamorig_%sLeg" % side, Basis(Vector3.RIGHT, 1.7 * knees))
			_swing(s, "mixamorig_%sFoot" % side, Basis(Vector3.RIGHT, -0.7 * knees))
		model.position.y -= HIPS_DROP * knees


static func _swing(s: Skeleton3D, bone_name: String, by: Basis) -> void:
	var bone := s.find_bone(bone_name)
	if bone < 0:
		return
	var parent := s.get_bone_global_rest(s.get_bone_parent(bone)).basis.orthonormalized()
	var rest := s.get_bone_global_rest(bone).basis.orthonormalized()
	s.set_bone_pose_rotation(bone, (parent.inverse() * by * rest).get_rotation_quaternion())
