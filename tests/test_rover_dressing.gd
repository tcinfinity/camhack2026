extends "res://tests/TestCase.gd"
## RoverDressing: what each pick on the loadout looks like on the rover, driven
## by the "preview" key in data/chassis.json, modules.json and consumables.json.

const NONE: Array[String] = []

var _rover: Node3D
var _dressing: RoverDressing


func before() -> void:
	_rover = load("res://art/rover.tscn").instantiate()
	_dressing = RoverDressing.new()
	_rover.add_child(_dressing)


func after() -> void:
	_rover.free()


func _deck_material(rover: Node3D) -> StandardMaterial3D:
	return (rover.get_node("Chassis") as MeshInstance3D).material_override


func test_every_module_and_consumable_changes_something() -> void:
	for table: String in ["modules", "consumables"]:
		for id: String in Loadout.table(table):
			var p: Dictionary = Loadout.table(table)[id].get("preview", {})
			check(not p.get("parts", []).is_empty() or p.has("plating") or p.has("bubble"),
					"%s/%s has nothing to show" % [table, id])


func test_every_part_named_in_the_data_can_be_built() -> void:
	for table: String in ["chassis", "modules", "consumables"]:
		for id: String in Loadout.table(table):
			for part: String in Loadout.table(table)[id].get("preview", {}).get("parts", []):
				check(part in RoverParts.NAMES, "%s/%s: unknown part %s" % [table, id, part])


func test_every_known_part_has_meshes() -> void:
	for part: String in RoverParts.NAMES:
		var node := RoverParts.build(part, _rover)
		check(not node.find_children("*", "MeshInstance3D", true, false).is_empty(), part)
		node.free()


func test_fitting_and_removing_a_module_shows_and_hides_its_part() -> void:
	_dressing.dress("scrap_bot", ["battery"] as Array[String], {}, false)
	check(_dressing.shown("battery_pack") != null, "fitted")
	_dressing.dress("scrap_bot", NONE, {}, false)
	check(_dressing.shown("battery_pack") == null, "removed")


func test_carried_consumables_show() -> void:
	_dressing.dress("scrap_bot", NONE, {"echo_probe": 2}, false)
	check(_dressing.shown("probe_rack") != null)


func test_the_shield_shines_the_plating_and_raises_a_bubble() -> void:
	var bare := _deck_material(_rover)
	var bare_colour := bare.albedo_color
	_dressing.dress("prospector", ["shield"] as Array[String], {}, false)
	var plated := _deck_material(_rover)
	check(plated.albedo_color != bare_colour, "plating changes colour")
	check(plated.metallic > bare.metallic and plated.roughness < bare.roughness, "and shine")
	check(_dressing.bubble() != null, "forcefield")
	check_eq(bare.albedo_color, bare_colour, "the shared material is not touched")
	_dressing.dress("prospector", NONE, {}, false)
	check_eq(_deck_material(_rover), bare, "the original is back")
	check(_dressing.bubble() == null, "no forcefield")


func test_each_chassis_looks_different() -> void:
	var looks := {}
	for id: String in Loadout.table("chassis"):
		_dressing.dress(id, NONE, {}, false)
		var m := _deck_material(_rover)
		looks["%s %.2f %s" % [m.albedo_color.to_html(), m.metallic, _dressing.part_names()]] = id
	check_eq(looks.size(), Loadout.table("chassis").size(), str(looks))


## Run's predictor ghost restyles the rover's direct mesh children only.
func test_the_dressing_adds_no_direct_mesh_children_to_the_rover() -> void:
	var before_count := _rover.find_children("*", "MeshInstance3D", false, false).size()
	_dressing.dress("hauler", ["shield", "cargo_bay"] as Array[String], {"brace_kit": 1}, false)
	check_eq(_rover.find_children("*", "MeshInstance3D", false, false).size(), before_count)


func test_a_new_part_fades_in() -> void:
	_dressing.dress("scrap_bot", NONE, {}, false)
	_dressing.dress("scrap_bot", ["battery", "shield"] as Array[String], {}, true)
	var mesh: MeshInstance3D = _dressing.shown("battery_pack").find_children(
			"*", "MeshInstance3D", true, false)[0]
	check_near(mesh.transparency, 1.0, 0.001, "starts clear")
	_dressing.advance(RoverDressing.FADE_S * 0.5)
	check(mesh.transparency > 0.0 and mesh.transparency < 1.0, "half way")
	_dressing.advance(RoverDressing.FADE_S)
	check_near(mesh.transparency, 0.0, 0.001, "solid")
	var bubble_mat: ShaderMaterial = _dressing.bubble().material_override
	check_near(bubble_mat.get_shader_parameter("strength"), 1.0, 0.001, "bubble full")


func test_redressing_keeps_what_is_already_there() -> void:
	_dressing.dress("scrap_bot", ["battery"] as Array[String], {}, false)
	var first := _dressing.shown("battery_pack")
	_dressing.dress("scrap_bot", ["battery", "sensors"] as Array[String], {}, true)
	check_eq(_dressing.shown("battery_pack"), first, "not rebuilt, so it does not fade again")
