extends "res://tests/TestCase.gd"
## M6.5 globe (CB-001 §5.1): the catalog reads Worker C's site files through
## MiningSites; pins follow GameState; only open, playable sites brief; launch
## signal; explored glow.

var _globe: Globe
var _saved := {}


func before() -> void:
	_saved = GameState.sites.duplicate(true)
	_globe = load("res://scenes/Globe.tscn").instantiate()
	tree.root.add_child(_globe)


func after() -> void:
	_globe.free()
	GameState.sites = _saved


func _index(id: String) -> int:
	for i in _globe.sites.size():
		if _globe.sites[i]["id"] == id:
			return i
	return -1


func test_catalog_matches_the_site_files() -> void:
	var all := SiteCatalog.all()
	check_eq(all.size(), MiningSites.ids().size(), "one entry per site file")
	check_eq(all.size(), 4, "four sites (CB-001 §5.2)")
	for s in all:
		var raw := MiningSites.load_site(s["id"])
		check(GameState.sites.has(s["id"]), "%s is a GameState site" % s["id"])
		check_eq(s["name"], raw["name"], "%s name from its file" % s["id"])
		check_eq(s["danger"], int(raw["danger"]), "%s danger from its file" % s["id"])
		check_near(s["lat"], float(raw["globe"]["lat"]), 0.0001, "%s globe.lat" % s["id"])
		check_near(s["lon"], float(raw["globe"]["lon"]), 0.0001, "%s globe.lon" % s["id"])
		check_eq(s["unlock"], str(raw["unlock"]["text"]), "%s unlock.text" % s["id"])
		check_eq(s["levels"], raw["levels"], "%s levels" % s["id"])
		for k: String in ["surface", "dig", "resource_tier", "hazards", "camera_tier", "upgrades", "playable"]:
			check(s.has(k), "%s has %s" % [s["id"], k])
	var dc := SiteCatalog.site("deep_canyon")
	check("4c" in dc["levels"], "Deep Canyon hosts 4c")
	check(dc["playable"], "Deep Canyon is playable")


func test_normalize_maps_the_file_format() -> void:
	var s := SiteCatalog.normalize({
		"name": "X", "danger": 9, "id": "ash_ridge", "hazards": ["eruption", "lava_flow", "new_thing"],
		"unlock": {"type": "upgrade", "value": "heat_shield", "text": "Needs a heat shield"},
		"globe": {"lat": 20.0, "lon": -130.0}, "playable": false, "camera_tier": 2,
	})
	check_eq(s["danger"], 5, "danger clamped")
	check_eq(s["unlock"], "Needs a heat shield", "unlock.text")
	check_eq(s["unlock_data"]["value"], "heat_shield", "unlock object kept")
	check_eq(s["upgrades"], ["heat shield"], "upgrade unlock becomes the recommended upgrade")
	check_eq(s["resource_tier"], 3, "solite = tier III")
	check_eq(s["hazards"], ["eruptions", "lava flows", "new thing"], "hazard ids become text")
	check_near(s["lat"], 20.0, 0.0001, "lat")
	check_eq(s["playable"], false, "playable")
	check_eq(s["dig"], ["vantrium", "areite", "solite"] as Array[String], "from data/yields.json")
	check_eq(SiteCatalog.normalize({"id": "plains_of_dust"})["resource_tier"], 2, "vantrium = tier II")
	check_eq(SiteCatalog.normalize({"id": "deep_canyon", "resource_tier": 3})["resource_tier"], 3, "an explicit tier wins")


func test_one_pin_per_site_and_only_open_playable_sites_brief() -> void:
	check_eq(_globe._pins.size(), _globe.sites.size(), "a pin per site")
	check(not _globe.select("ash_ridge"), "locked: no briefing")
	check(not _globe._brief.visible, "briefing hidden")
	check(_globe.select("deep_canyon"), "available and playable: briefing")
	check(_globe._brief.visible, "briefing shown")
	_globe.close_briefing()
	check(not _globe._brief.visible, "back closes it")
	GameState.set_site_state("polar_rim", "available")
	check_eq(_globe.select("polar_rim"), bool(SiteCatalog.site("polar_rim")["playable"]),
			"an available site briefs only if its file says playable")
	check(_globe.select("polar_rim"), "every shipped site is playable once open")


func test_confirm_launches_the_selected_site() -> void:
	var got := []
	_globe.launch.connect(func(id: String, kind: String) -> void: got.append("%s/%s" % [id, kind]))
	_globe.confirm()
	check_eq(got, [], "nothing selected: no launch")
	_globe.select("deep_canyon")
	_globe.confirm()
	check_eq(got, ["deep_canyon/run"], "launches a surface run at Deep Canyon")


func test_explored_site_glows_and_can_be_revisited() -> void:
	GameState.set_site_state("deep_canyon", "explored")
	GameState.set_site_explored("deep_canyon", 0.4)
	var glow: Array = _globe._mat.get_shader_parameter("site_glow")
	check(glow[_index("deep_canyon")] >= 0.6, "explored glows")
	var dim: Array = _globe._mat.get_shader_parameter("site_dim")
	check_eq(dim[_index("polar_rim")], 1.0, "locked sites dimmed")
	check(_globe.select("deep_canyon"), "explored sites can be briefed again")


func test_selected_site_turns_to_face_the_camera() -> void:
	_globe.select("deep_canyon")
	_globe._turn.custom_step(1.0)
	_globe._process(0.0)
	var ps := _globe.pin_screen("deep_canyon")
	check(ps["front"], "faces us")
	check((ps["pos"] as Vector2).distance_to(_globe.size * 0.5) < _globe.size.y * 0.12, "near the centre (%s)" % ps["pos"])


func test_labels_do_not_overlap_from_any_angle() -> void:
	for yaw_step in 12:
		_globe._yaw = yaw_step * TAU / 12.0
		_globe._process(0.0)
		var rects: Array[Rect2] = []
		var layout: Dictionary = _globe._label_layout()
		for id: String in layout:
			rects.append(layout[id]["rect"])
		for i in rects.size():
			for j in range(i + 1, rects.size()):
				check(not rects[i].intersects(rects[j]), "labels overlap at yaw step %d" % yaw_step)


func test_ash_ridge_and_plains_of_dust_labels_separate_on_the_default_view() -> void:
	var layout: Dictionary = _globe._label_layout()
	if layout.has("ash_ridge") and layout.has("plains_of_dust"):
		check(not (layout["ash_ridge"]["rect"] as Rect2).grow(Globe.LABEL_GAP - 1.0).intersects(layout["plains_of_dust"]["rect"]),
				"the two western sites have room between their labels")


# --- the hub (CB-002 §4) ------------------------------------------------------------

func test_deep_dig_needs_a_known_deposit() -> void:
	var got := []
	_globe.launch.connect(func(id: String, kind: String) -> void: got.append(kind))
	GameState.story = {}
	_globe.select("deep_canyon")
	check(not Globe.has_deposit("deep_canyon"), "no deposit yet")
	_globe.confirm("dig")
	check_eq(got, [], "dig refused without a deposit")
	GameState.story = {"deposits": ["deep_canyon"]}
	_globe.close_briefing()
	_globe.select("deep_canyon")
	_globe.confirm("dig")
	check_eq(got, ["dig"], "deep dig once a deposit is known")
	GameState.story = {}


func test_resource_panel_follows_the_economy() -> void:
	Economy.reset()
	Economy.earn({"iron": 31, "areite": 2})
	check(_globe._resources.text.contains("Iron 31"), "iron shown (%s)" % _globe._resources.text)
	check(_globe._resources.text.contains("Areite 2"), "areite shown")
	Economy.reset()
	check(_globe._resources.text.contains("Iron 0"), "updates on change")


func test_found_prospects_show_as_question_marks_with_progress() -> void:
	var saved := SiteRegistry.to_dict()
	SiteRegistry.from_dict({"ash_ridge": {"found": true, "progress_m": 200.0, "target_m": 500.0}})
	_globe._refresh_states()
	check(_globe._is_prospect("ash_ridge"), "found and locked = prospect")
	check_eq(_globe._pin_name(_globe._site("ash_ridge")), "? Prospect", "name hidden")
	check_near(SiteRegistry.unlock_progress("ash_ridge"), 0.4, 0.001, "survey 40%")
	var dim: Array = _globe._mat.get_shader_parameter("site_dim")
	check_eq(dim[_index("ash_ridge")], 0.0, "not shaded like an unknown locked site")
	check(not _globe.select("ash_ridge"), "can't launch to a prospect")
	GameState.set_site_state("ash_ridge", "available")
	check(not _globe._is_prospect("ash_ridge"), "unlocked: a normal site again")
	check_eq(_globe._pin_name(_globe._site("ash_ridge")), "Ash Ridge", "name back")
	SiteRegistry.from_dict(saved)
