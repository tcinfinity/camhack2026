extends "res://tests/TestCase.gd"
## The field rocket's model. Looks only: the hit box lives in LaunchField.

const ROCKET := preload("res://art/rocket_detailed.gd")
const MAX_REACH_M := 1.05   # sideways from the axis, so it reads no wider than it hits
const LENGTH_M := 5.0


func test_rocket_silhouette_fits_its_hit_radius() -> void:
	var box := _bounds(ROCKET.new())
	for side: float in [-box.position.x, box.end.x, -box.position.z, box.end.z]:
		check(side <= MAX_REACH_M, "within %.2f m seen from behind (%.2f)" % [MAX_REACH_M, side])
		check(side >= Tuning.LAUNCH_ROCKET_RADIUS, "covers the hit radius (%.2f)" % side)
	check_near(box.end.y, LENGTH_M, 0.2, "length to the nose")


func test_rocket_has_the_livery_five_engines_and_a_flame() -> void:
	var rocket: Node3D = ROCKET.new()
	tree.root.add_child(rocket)
	var labels := rocket.find_children("*", "Label3D", true, false)
	check(labels.size() >= 1 and (labels[0] as Label3D).text == "LAST SIGNAL", "livery")
	check_eq(rocket.plumes.size(), 5, "five engines")
	rocket.flame = 0.0
	check(not rocket.plumes[0].visible, "no plume with the engines off")
	rocket.flame = 0.45
	check(rocket.plumes[0].visible, "plume when burning")
	rocket.free()


## Bounds of the solid parts (not the flame), in the rocket's own space; frees it.
func _bounds(rocket: Node3D) -> AABB:
	tree.root.add_child(rocket)
	rocket.flame = 0.0
	var box := AABB()
	for node in rocket.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if not mi.is_visible_in_tree():
			continue
		var part := rocket.global_transform.affine_inverse() * mi.global_transform * mi.get_aabb()
		box = part if box.size == Vector3.ZERO else box.merge(part)
	rocket.free()
	return box
