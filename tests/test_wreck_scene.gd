extends "res://tests/TestCase.gd"
## The wreck behind the "Rover lost" page: mangled when destroyed, whole and dark
## when the battery ran out.

var _wreck: WreckScene


func after() -> void:
	_wreck.free()


func _build(mangled: bool) -> void:
	_wreck = WreckScene.new()
	tree.root.add_child(_wreck)
	_wreck.setup(mangled)


func _wheels() -> int:
	return _wreck.rover.find_children("Wheel*", "MeshInstance3D", false, false).size()


func _emitters() -> int:
	return _wreck.find_children("*", "CPUParticles3D", true, false).size()


func test_a_destroyed_rover_is_mangled_and_smoking() -> void:
	_build(true)
	check_eq(_wheels(), 5, "a wheel is off")
	check_eq(_wreck.get_node("Debris").find_children("Wheel*", "MeshInstance3D", false, false).size(),
			1, "and lies about")
	check(absf(_wreck.mast.rotation.z) > 0.3, "bent mast")
	check(_wreck.rover.find_children("Scorch*", "MeshInstance3D", false, false).size() > 0, "scorched")
	check_eq(_emitters(), 2, "smoke and sparks")


func test_a_flat_rover_is_whole_and_dark() -> void:
	_build(false)
	check_eq(_wheels(), 6, "all its wheels")
	check_near(_wreck.mast.rotation.z, 0.0, 0.001, "mast upright")
	check_eq(_emitters(), 0, "no smoke")
	for part: MeshInstance3D in _wreck.rover.find_children("*", "MeshInstance3D", true, false):
		var mat := part.material_override as StandardMaterial3D
		check(mat == null or not mat.emission_enabled, "lights out: %s" % part.name)


func test_the_camera_drifts_slowly() -> void:
	_build(true)
	var from := _wreck.camera.position
	_wreck.update(4.0)
	var moved := _wreck.camera.position.distance_to(from)
	check(moved > 0.1 and moved < 2.0, "moved %.2f m" % moved)
