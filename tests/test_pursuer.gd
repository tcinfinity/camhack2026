extends "res://tests/TestCase.gd"
## CB-004: the chase pursuer model and its procedural lurch.

const PURSUER := "res://art/enemies/pursuer.tscn"


func _spawn() -> Node3D:
	var p: Node3D = load(PURSUER).instantiate()
	tree.root.add_child(p)
	p.set_process(false)  # the test drives animate()
	return p


## The boss's bounds in the pursuer's own space.
func _bounds(p: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for mesh: MeshInstance3D in p.find_children("*", "MeshInstance3D", true, false):
		var b := p.global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


func test_stands_2_4_m_tall_on_the_ground_facing_down_the_road() -> void:
	var p := _spawn()
	var box := _bounds(p)
	check_near(box.size.y, 2.4, 0.05, "height")
	check_near(box.position.y, 0.0, 0.05, "feet")
	var eyes: MeshInstance3D = p.find_child("Eyes", true, false)
	var eye: Vector3 = p.to_local(eyes.global_transform * eyes.get_aabb().get_center())
	check(eye.z < 0.0, "faces -Z")
	p.free()


func test_pace_0_stands_still_and_pace_1_lurches_above_the_ground() -> void:
	var p := _spawn()
	var still := _bounds(p)
	p.pace = 0.0
	p.animate(0.3)
	check(_bounds(p).is_equal_approx(still), "moved while standing")
	p.pace = 1.0
	var highest := 0.0
	var lowest := 0.0
	for i in 60:
		p.animate(1.0 / 60.0)
		var y := _bounds(p).position.y
		highest = maxf(highest, y)
		lowest = minf(lowest, y)
	check(highest > 0.05, "no bob: %f" % highest)  # leaning box corners hide part of it
	check(lowest > -0.12, "sank into the road: %f" % lowest)
	p.free()


func test_skin_and_bone_take_the_sculpted_vertex_colours() -> void:
	var p := _spawn()
	var body: MeshInstance3D = p.find_child("Body", true, false)
	for i in body.mesh.get_surface_count():
		var m := body.mesh.surface_get_material(i) as BaseMaterial3D
		check(m.vertex_color_use_as_albedo and m.vertex_color_is_srgb, "surface %d" % i)
	p.free()
