extends "res://tests/TestCase.gd"
## The road and ridge cutscene sets share the surface run's Mars: its ground,
## horizon, light and dust, with a real (uneven) ridge where the Echoes stand.

const Set_ := preload("res://cutscenes/sets/RoadsideSet.gd")

## Where the cliffhanger and the first Echo stand actors on the ridge.
const PERCH: Array[Vector2] = [Vector2(-11.0, -9.4), Vector2(-10.2, -10.6), Vector2(-9.0, -12.0),
	Vector2(-8.8, -13.5), Vector2(-8.9, -14.9)]


func test_actors_stand_on_the_ridge_top() -> void:
	for at in PERCH:
		check_near(Set_.ridge_height(at.x, at.y), 3.5, 0.001, "perch at %s" % at)
	check_eq(Set_.ridge_height(0.0, -9.0), 0.0, "the road is clear of it")


func test_the_ridge_crest_is_not_level() -> void:
	var heights: Array[float] = []
	for i in 12:
		heights.append(Set_.ridge_height(-10.0, -22.0 - i * 4.0))
	check(heights.max() - heights.min() > 1.5, "crest rises and falls: %s" % [heights])


func test_the_sets_are_the_surface_runs_mars() -> void:
	for root: Node3D in [Set_.build(), Set_.ridge()]:
		var road: MeshInstance3D = root.find_child("Road", true, false)
		check(road != null and (road.material_override as ShaderMaterial).shader == RunRoad.SHADER,
				"the run's ground shader")
		check(not root.find_children("Horizon", "MeshInstance3D", true, false).is_empty(), "ridges far off")
		var env: Array = root.find_children("*", "Node3D", true, false).filter(
				func(n: Node) -> bool: return n is MarsEnvironment)
		check_eq(env.size(), 1, "one Mars sky")
		check(not root.find_children("*", "CPUParticles3D", true, false).is_empty(), "drifting dust")
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			check(not (mi.mesh is BoxMesh or mi.mesh is CylinderMesh), "no box rubble or slabs")
		root.free()


func test_the_wreck_smokes_without_discs() -> void:
	var wreck := WreckActor.new("res://art/enemies/no_such_model.glb")
	check(not wreck.find_children("*", "CPUParticles3D", true, false).is_empty(), "soft particle smoke")
	for mi: MeshInstance3D in wreck.find_children("*", "MeshInstance3D", true, false):
		check(not mi.mesh is CylinderMesh, "no flat scorch disc")
		var mat := mi.material_override as StandardMaterial3D
		check(mat == null or not (mi.mesh is SphereMesh
				and mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED), "no see-through spheres")
	wreck.free()


func test_the_cliffhanger_echoes_each_stand_their_own_way() -> void:
	var s := CutsceneScript.load_id("cliffhanger")
	var poses := {}
	var yaws := {}
	var scales := {}
	for a: Dictionary in s.data["actors"]:
		if a["kind"] == "martian":
			poses[a.get("pose", "")] = true
			yaws[a["keys"][0]["yaw"]] = true
			scales[a["scale"]] = true
	check_eq([poses.size(), yaws.size(), scales.size()], [4, 4, 4], "poses, yaws, sizes")
	check(not poses.has(""), "none left in the rest pose")


func test_a_pose_moves_the_hands_once_on_stage() -> void:
	for pose: String in ["watch", "lean", "crouch", "point"]:
		var node := MartianModel.make("res://art/enemies/martian/martian.tscn", 2.2, 0.0, pose)
		tree.root.add_child(node)
		var skeleton: Skeleton3D = node.find_children("*", "Skeleton3D", true, false)[0]
		var hand := skeleton.find_bone("mixamorig_RightHand")
		var moved := skeleton.get_bone_global_pose(hand).origin.distance_to(
				skeleton.get_bone_global_rest(hand).origin)
		check(moved > 0.2, "%s moves the right hand (%.2f m)" % [pose, moved])
		node.free()


func test_no_rock_floats_over_the_lowered_wall() -> void:
	var root := Set_.ridge()
	var level := RunLevel.endless("test")
	for mmi: MultiMeshInstance3D in root.find_children("*", "MultiMeshInstance3D", true, false):
		for i in mmi.multimesh.instance_count:
			var at := mmi.multimesh.get_instance_transform(i).origin
			var ground := RunTerrain.height(level, at.x, -at.z) \
					- (RunTerrain.wall(at.x, -at.z) * 0.85 if at.x < 0.0 else 0.0)
			if at.y > maxf(ground, Set_.ridge_height(at.x, at.z)) + 1.5:
				check(false, "rock floating at %s" % at)
				root.free()
				return
	root.free()


func test_the_road_cutscenes_play_at_full_feed_quality() -> void:
	var p := CutscenePlayer.new()
	p.setup("cliffhanger", CutsceneScript.load_id("cliffhanger"))
	p.auto_step = false
	tree.root.add_child(p)
	var feed: FeedView = p.find_children("*", "Control", true, false).filter(
			func(n: Node) -> bool: return n is FeedView)[0]
	check_eq(feed.quality, 1.0, "native picture, whatever the camera tier")
	p.skip()
	await tree.process_frame
