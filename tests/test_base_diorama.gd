extends "res://tests/TestCase.gd"
## CB-003 §1.1: plot states and the diorama scene (WS-1).

const World := preload("res://base/BaseWorld.gd")


func _meshes(node: Node) -> int:
	return node.find_children("*", "MeshInstance3D", true, false).size()


func test_a_plot_goes_empty_scaffold_tier() -> void:
	var w: World = World.new()
	check_eq(w.state_of("armoury"), "empty")
	w.set_building("armoury", 0, true)
	check_eq(w.state_of("armoury"), "scaffold")
	check(w.plot("armoury").find_child("Hologram", true, false) != null, "cyan outline")
	w.set_building("armoury", 1, false)
	check_eq(w.state_of("armoury"), "tier1")
	check(w.plot("armoury").find_child("Hologram", true, false) == null)
	w.free()


func test_an_upgrade_scaffolds_the_standing_building() -> void:
	var w: World = World.new()
	w.set_building("workshop", 1, false)
	var standing := _meshes(w.plot("workshop"))
	w.set_building("workshop", 1, true)
	check_eq(w.state_of("workshop"), "scaffold")
	check(_meshes(w.plot("workshop")) > standing, "building and scaffold")
	w.free()


func test_every_tier_of_every_building_looks_different() -> void:
	for id: String in BaseArt.PLOTS:
		if id == "greenhouse":
			continue  # one tier (CB-003 §1.3: show only)
		var sizes := []
		for tier in [1, 2, 3]:
			var n := BaseArt.building(id, tier)
			var shape := ""
			for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
				shape += str(m.position, m.scale, m.get_aabb().size)
			sizes.append(shape)
			n.free()
		check(sizes[0] != sizes[1] and sizes[1] != sizes[2], id)


func test_the_base_scene_renders_through_the_feed_at_the_camera_tier() -> void:
	var before_tier := GameState.camera_tier
	GameState.camera_tier = 2
	var base: Control = (load("res://base/Base.tscn") as PackedScene).instantiate()
	tree.root.add_child(base)
	await tree.process_frame
	check_eq(base.feed.tier, 2)
	check(base.world.get_parent() == base.feed.world, "inside the feed viewport")
	check(base.feed.camera() != null, "camera")
	GameState.camera_tier = 4
	check_eq(base.feed.tier, 4, "upgrading the camera sharpens the base view")
	check(base.world.environment.volumetric_fog_enabled)
	base.free()
	GameState.camera_tier = before_tier
