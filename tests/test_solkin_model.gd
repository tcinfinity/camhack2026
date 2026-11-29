extends "res://tests/TestCase.gd"
## The Solkin are the martian's species, told apart by colour and collar.

const MARTIAN := preload("res://art/enemies/martian/martian.tscn")
const ECHO_MATERIAL := preload("res://art/enemies/martian/martian_mat.tres")


func test_road_and_cutscene_solkin_wear_their_own_green_skin_on_the_martian() -> void:
	var road: Node3D = (load("res://art/solkin.tscn") as PackedScene).instantiate()
	for solkin: Node3D in [road, SolkinActor.new()]:
		tree.root.add_child(solkin)
		var meshes := _skinned(solkin)
		check(not meshes.is_empty(), "built on the rigged martian")
		for mesh: MeshInstance3D in meshes:
			var mat := mesh.material_override as StandardMaterial3D
			check(mat != ECHO_MATERIAL, "not the Echo's material")
			check(mat.albedo_color.g > mat.albedo_color.r, "green")
		check(solkin.find_child("Collar", true, false) != null, "wears the collar")
		solkin.free()


func test_echo_martian_is_unchanged() -> void:
	var echo: Node3D = MARTIAN.instantiate()
	check_eq(ECHO_MATERIAL.albedo_color, Color.WHITE, "Echo skin untinted")
	for mesh: MeshInstance3D in _skinned(echo):
		check(mesh.material_override == ECHO_MATERIAL, "Echo keeps its skin")
	check(echo.find_child("Collar", true, false) == null, "no collar on an Echo")
	echo.free()


func test_gesture_raises_the_right_hand_and_glow_lights_the_collar() -> void:
	var solkin := SolkinActor.new()
	tree.root.add_child(solkin)
	var skeleton: Skeleton3D = solkin.find_children("*", "Skeleton3D", true, false)[0]
	var hand := skeleton.find_bone("mixamorig_RightHand")
	solkin.set_gesture(0.0)   # set again in the tree, so the bone cache is current
	var down := skeleton.get_bone_global_pose(hand).origin.y
	solkin.set_gesture(1.0)
	check(skeleton.get_bone_global_pose(hand).origin.y > down + 0.2, "hand comes up")
	solkin.set_gesture(0.0)
	check_near(skeleton.get_bone_global_pose(hand).origin.y, down, 0.001, "and goes back")
	var collar: MeshInstance3D = solkin.find_child("Collar", true, false)
	var mat := collar.material_override as StandardMaterial3D
	solkin.set_glow(0.0)
	var resting := mat.emission_energy_multiplier
	solkin.set_glow(1.0)
	check(mat.emission_energy_multiplier > resting + 1.0, "a pulse lights it")
	solkin.free()


func _skinned(node: Node) -> Array[Node]:
	return node.find_children("*", "MeshInstance3D", true, false).filter(
			func(m: MeshInstance3D) -> bool: return m.skin != null)
