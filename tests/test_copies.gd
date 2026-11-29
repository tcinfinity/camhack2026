extends "res://tests/TestCase.gd"
## The Mirror's fake copies, reused by the chase (CB-004 §2): where they stand
## and how they look.

const Copies := preload("res://bosses/Copies.gd")
const Ghost := preload("res://bosses/Ghost.gd")


func test_copies_never_share_a_lane_with_the_real_one() -> void:
	var seen := {}
	for seed_value in 40:
		for real in Tuning.RUN_LANES:
			var one: Array[int] = Copies.lanes(real, 1, seed_value)
			var two: Array[int] = Copies.lanes(real, 2, seed_value)
			check_eq(one.size(), 1)
			check_eq(two.size(), 2)
			check(real not in two and two[0] != two[1], "apart: %d %s" % [real, two])
			check(two.all(func(l: int) -> bool: return l >= 0 and l < Tuning.RUN_LANES), "on the road")
			check_eq(Copies.lanes(real, 1, seed_value), one, "same seed, same lanes")
			seen["%d>%d" % [real, one[0]]] = true
	check_eq(seen.size(), Tuning.RUN_LANES * (Tuning.RUN_LANES - 1), "every other lane gets used")
	check_eq(Copies.lanes(1, 9, 0).size(), Tuning.RUN_LANES - 1, "no more than there is room for")


## A model with materials on the surfaces (as a glTF import) and a part with an
## override (as ArtKit builds them).
func _model() -> Node3D:
	var root := Node3D.new()
	var imported := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.material = ArtKit.material(Color.RED)
	imported.mesh = mesh
	root.add_child(imported)
	var built := ArtKit.part(BoxMesh.new(), ArtKit.material(Color.BLUE))
	imported.add_child(built)
	return root


func test_ghost_look_by_camera_tier_and_back() -> void:
	var model := _model()
	var imported := model.get_child(0) as MeshInstance3D
	var built := imported.get_child(0) as MeshInstance3D
	var blue := built.material_override
	Ghost.apply(model, 1)
	check(not Ghost.is_applied(model), "on Mk I a copy looks exactly like the real one")
	check(built.material_override == blue and imported.get_surface_override_material(0) == null)
	Ghost.apply(model, 3)
	check(Ghost.is_applied(model))
	var surface := imported.get_surface_override_material(0) as ShaderMaterial
	check(surface != null, "imported surface ghosted")
	check_eq(surface.get_shader_parameter("albedo"), Color.RED, "keeps its colour")
	check_eq((built.material_override as ShaderMaterial).get_shader_parameter("albedo"), Color.BLUE)
	check_near(surface.get_shader_parameter("strength"), Ghost.strength(3))
	Ghost.apply(model, 2)
	check(Ghost.strength(2) > 0.0 and Ghost.strength(2) < Ghost.strength(3), "Mk II: fainter")
	check_near((imported.get_surface_override_material(0) as ShaderMaterial).get_shader_parameter("strength"),
			Ghost.strength(2))
	Ghost.apply(model, 1)
	check(built.material_override == blue and imported.get_surface_override_material(0) == null, "restored")
	model.free()
