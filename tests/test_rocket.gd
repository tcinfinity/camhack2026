extends "res://tests/TestCase.gd"
## The two models of the field rocket: high-detail (default) and the old
## flat-shaded one for low graphics. Looks only: the hit box lives in LaunchField.

const DETAILED := preload("res://art/rocket_detailed.gd")
const FLAT := preload("res://art/rocket.gd")


func test_detailed_is_the_default_and_flat_is_one_switch_away() -> void:
	check_eq(Tuning.LAUNCH_ROCKET_STYLE, "detailed", "default")
	for case: Array in [["detailed", DETAILED], ["flat", FLAT], ["nonsense", DETAILED]]:
		var rocket: Node3D = DETAILED.make(case[0])
		check_eq(rocket.get_script(), case[1], "style '%s'" % case[0])
		rocket.free()


func test_detailed_rocket_is_no_bigger_than_the_flat_one() -> void:
	var flat := _bounds(DETAILED.make("flat"))
	var detailed := _bounds(DETAILED.make("detailed"))
	var reach := maxf(maxf(-flat.position.x, flat.end.x), maxf(-flat.position.z, flat.end.z))
	for side: float in [-detailed.position.x, detailed.end.x, -detailed.position.z, detailed.end.z]:
		check(side <= reach + 0.01, "silhouette from behind within %.2f m (%.2f)" % [reach, side])
		check(side >= Tuning.LAUNCH_ROCKET_RADIUS, "covers the hit radius (%.2f)" % side)
	check_near(detailed.end.y, flat.end.y, 0.2, "same length to the nose")


func test_detailed_rocket_has_the_livery_five_engines_and_a_flame() -> void:
	var rocket: Node3D = DETAILED.make("detailed")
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
	if "flame" in rocket:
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
