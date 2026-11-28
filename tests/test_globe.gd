extends "res://tests/TestCase.gd"
## M6.5 globe (CB-001 §5.1): site catalog fallback and JSON override, pins per
## site following GameState, briefing only for open sites, launch signal,
## explored glow.

var _globe: Globe
var _saved := {}


func before() -> void:
	_saved = GameState.sites.duplicate(true)
	_globe = load("res://scenes/Globe.tscn").instantiate()
	tree.root.add_child(_globe)


func after() -> void:
	_globe.free()
	GameState.sites = _saved


func test_catalog_has_four_sites_with_every_field() -> void:
	var all := SiteCatalog.all()
	check_eq(all.size(), 4, "four sites")
	for s in all:
		for k: String in ["id", "name", "danger", "resources", "resource_tier", "hazards", "unlock", "camera_tier", "lat", "lon"]:
			check(s.has(k), "%s has %s" % [s.get("id"), k])
		check(int(s["danger"]) >= 1 and int(s["danger"]) <= 5, "danger 1-5")
		check(GameState.sites.has(s["id"]), "%s is a GameState site" % s["id"])
	check_eq(SiteCatalog.site("deep_canyon")["levels"], ["4a", "4b", "4c"], "Deep Canyon hosts the mining levels")


func test_catalog_reads_site_json_over_the_fallback() -> void:
	var dir := "user://test_sites"
	DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open(dir + "/ash_ridge.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"name": "Ash Ridge (file)", "danger": 9}))
	f.close()
	var s := SiteCatalog.site("ash_ridge", dir)
	check_eq(s["name"], "Ash Ridge (file)", "file wins")
	check_eq(s["danger"], 5, "danger clamped to 5")
	check_eq(s["hazards"], ["eruptions", "lava flows"], "missing keys fall back")
	DirAccess.remove_absolute(dir + "/ash_ridge.json")


func test_one_pin_per_site_and_only_open_sites_brief() -> void:
	check_eq(_globe._pins.size(), 4, "four pins")
	check(not _globe.select("ash_ridge"), "locked: no briefing")
	check(not _globe._brief.visible, "briefing hidden")
	check(_globe.select("deep_canyon"), "available: briefing")
	check(_globe._brief.visible, "briefing shown")
	_globe.close_briefing()
	check(not _globe._brief.visible, "back closes it")


func test_confirm_launches_the_selected_site() -> void:
	var got := []
	_globe.launch.connect(func(id: String) -> void: got.append(id))
	_globe.confirm()
	check_eq(got, [], "nothing selected: no launch")
	_globe.select("deep_canyon")
	_globe.confirm()
	check_eq(got, ["deep_canyon"], "launches Deep Canyon")


func test_explored_site_glows_and_can_be_revisited() -> void:
	GameState.set_site_state("deep_canyon", "explored")
	GameState.set_site_explored("deep_canyon", 0.4)
	var i := SiteCatalog.ORDER.find("deep_canyon")
	var glow: Array = _globe._mat.get_shader_parameter("site_glow")
	check(glow[i] >= 0.6, "explored glows (%.2f)" % glow[i])
	var dim: Array = _globe._mat.get_shader_parameter("site_dim")
	check_eq(dim[SiteCatalog.ORDER.find("polar_rim")], 1.0, "locked sites dimmed")
	check(_globe.select("deep_canyon"), "explored sites can be briefed again")


func test_selected_site_turns_to_face_the_camera() -> void:
	_globe.select("deep_canyon")
	_globe._turn.custom_step(1.0)
	_globe._process(0.0)
	var ps := _globe.pin_screen("deep_canyon")
	check(ps["front"], "faces us")
	var centre := _globe.size * 0.5
	check((ps["pos"] as Vector2).distance_to(centre) < _globe.size.y * 0.12, "near the centre (%s)" % ps["pos"])
