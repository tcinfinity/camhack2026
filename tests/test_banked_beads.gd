extends "res://tests/TestCase.gd"
## The poured pieces on the "Back safe" page: lit with shadows and occlusion, one
## material per resource, varied in size and turn, with a bounce as they land.

var _scene: BankedScene
var _sequence: BankedSequence


func before() -> void:
	_sequence = BankedSequence.new({"iron": 20, "ice": 7, "lumenite": 5, "vantrium": 2, "areite": 2, "solite": 1})
	_scene = BankedScene.new()
	tree.root.add_child(_scene)
	_scene.setup(_sequence, "scrap_bot", [])


func after() -> void:
	_scene.free()


func _material(resource: String) -> StandardMaterial3D:
	return _scene.bead_node(resource).material_override


func test_each_resource_has_its_own_surface() -> void:
	var seen := {}
	for r: String in Economy.RESOURCES:
		var m := _material(r)
		seen[Vector2(m.roughness, m.metallic)] = r
		check(not m.emission_enabled or m.emission_energy_multiplier <= 0.3,
				"%s is shaded, not a flat glow" % r)
	check_eq(seen.size(), Economy.RESOURCES.size(), "a different surface each")
	check(_material("iron").roughness > _material("ice").roughness + 0.3, "dull ore, glossy ice")


func test_the_pieces_are_lit_to_cast_shadows_and_occlude() -> void:
	var key: DirectionalLight3D = _scene.get_node("Fill")
	check(key.shadow_enabled, "the light on the camera's side casts")
	check(key.directional_shadow_max_distance <= 25.0, "sharp enough for small pieces")
	var env: Environment = _scene.find_children("WorldEnvironment", "WorldEnvironment",
			true, false)[0].environment
	# Ambient occlusion is off on Low graphics (the test runner's level): look at High.
	var g := GraphicsSettings.current
	var was := g.quality
	g.quality = GraphicsSettings.HIGH
	g.apply(tree)
	check(env.ssao_enabled and env.ssao_radius <= 0.5, "occlusion at the pieces' scale")
	g.quality = was
	g.apply(tree)
	for r: String in Economy.RESOURCES:
		check(_scene.bead_node(r).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, r)
	check(_scene.find_children("Contact*", "MeshInstance3D", true, false).size() >= 2,
			"contact shadows under the hopper and the rover")


func test_pieces_vary_in_size_and_turn() -> void:
	var sizes := {}
	var turns := {}
	for i in 40:
		var basis := _scene.bead_transform(i, 60.0).basis
		var size := basis.get_scale().x
		check(size > 0.6 and size < 1.5, "size %.2f" % size)
		sizes[snappedf(size, 0.05)] = true
		turns[basis.orthonormalized().get_euler().snapped(Vector3.ONE * 0.1)] = true
	check(sizes.size() >= 5, "sizes: %d" % sizes.size())
	check(turns.size() >= 30, "turns: %d" % turns.size())


func test_a_landed_piece_bounces_then_lies_still() -> void:
	var landed: float = float(_sequence.beads[0]["at"]) + BankedSequence.FALL_S
	var rest := _scene.bead_transform(0, 60.0).origin
	check_near(_scene.bead_transform(0, landed).origin.y, rest.y, 0.005, "touches down")
	var hop := _scene.bead_transform(0, landed + Tuning.BANKED_BOUNCE_S * 0.3).origin.y - rest.y
	check(hop > 0.02 and hop < 0.15, "hops %.3f" % hop)
	check_near(_scene.bead_transform(0, landed + Tuning.BANKED_BOUNCE_S).origin.y, rest.y,
			0.001, "and stops")


func test_the_heap_stays_inside_the_hopper() -> void:
	var half := BankedScene.HOPPER_SIZE * 0.5
	for i in _sequence.beads.size():
		var at := _scene.bead_transform(i, 60.0).origin - BankedScene.HOPPER
		check(absf(at.x) < half.x and absf(at.z) < half.z and at.y > 0.08,
				"piece %d at %s" % [i, at])
