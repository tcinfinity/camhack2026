extends "res://tests/TestCase.gd"
## The detailed rover (art/rover.tscn) and its flat side-on twin (RoverSide).


func _rover() -> Node3D:
	return load("res://art/rover.tscn").instantiate()


func _count(rover: Node3D, prefix: String) -> int:
	var n := 0
	for child in rover.get_children():
		if child is MeshInstance3D and str(child.name).begins_with(prefix):
			n += 1
	return n


func test_every_part_is_a_direct_mesh_child_for_the_ghosts() -> void:
	var rover := _rover()
	check(rover.find_children("*", "Node", true, false).size() == rover.get_child_count(),
		"no nested nodes: Run's ghost restyles direct children only")
	check_eq(_count(rover, "Wheel"), 6, "six wheels")
	check_eq(_count(rover, "Hub"), 6, "six hubs")
	for part: String in ["Rocker", "Bogie", "Mast", "Head", "Lens", "Dish", "Arm", "Drill",
			"SolarPanel", "TailLight", "Headlight", "Cable"]:
		check(_count(rover, part) > 0, "has a %s" % part)
	rover.free()


func test_faces_minus_z_and_keeps_its_footprint() -> void:
	var rover := _rover()
	var box := AABB()
	for child in rover.get_children():
		var mi := child as MeshInstance3D
		var part := mi.transform * mi.get_aabb()
		box = part if box.size == Vector3.ZERO else box.merge(part)
	check(box.size.x <= 2.5 and box.size.z <= 2.8, "fits a tile at MiningView's scale (%s)" % box.size)
	check(box.size.y <= 2.4, "about as tall as before (%s)" % box.size)
	check(box.position.y >= -0.05, "sits on the ground")
	check((rover.get_node("Head") as Node3D).position.z < 0.0, "camera head at the front (-Z)")
	check((rover.get_node("TailLight") as Node3D).position.z > 1.0, "tail light at the back")
	var tail := (rover.get_node("TailLight") as MeshInstance3D).material_override as StandardMaterial3D
	check(tail.emission_enabled, "the tail light glows")
	rover.free()


func test_side_view_rounded_body_is_a_closed_outline() -> void:
	var pts := RoverSide._rounded(Rect2(0, 0, 20, 10), 3.0)
	check_eq(pts.size(), 16, "four corners of four points")
	var inside := true
	for p in pts:
		inside = inside and p.x >= -0.001 and p.x <= 20.001 and p.y >= -0.001 and p.y <= 10.001
	check(inside, "inside its rectangle")
