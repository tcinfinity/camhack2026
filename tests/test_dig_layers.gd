extends "res://tests/TestCase.gd"
## DigSite and LayerGate (CB-005, CONTRACTS §15): a dig's layers as data, authored or
## generated, and what the base has to have built to reach them.

const DigSite := preload("res://missions/dig/DigSite.gd")
const Sieve := preload("res://data/Sieve.gd")

var _buildings := {}


func before() -> void:
	_buildings = GameState.buildings.duplicate()
	GameState.buildings = {}


func after() -> void:
	GameState.buildings = _buildings


func _char(layer: Dictionary, cell: Vector2i) -> String:
	return str(layer["rows"][cell.y])[cell.x]


## Every cell of a layer whose character is in `chars`.
func _cells(layer: Dictionary, chars: String) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y: int in layer["rows"].size():
		for x in str(layer["rows"][y]).length():
			if _char(layer, Vector2i(x, y)) in chars:
				out.append(Vector2i(x, y))
	return out


## Open ground that can be driven to from the shaft without drilling.
func _cave_from_shaft(level: Dictionary, layer: Dictionary) -> Array[Vector2i]:
	var seen: Array[Vector2i] = [Vector2i(int(level["shaft"][0]), int(level["shaft"][1]))]
	var open := _cells(layer, ".")
	var i := 0
	while i < seen.size():
		for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n: Vector2i = seen[i] + d
			if n in open and n not in seen:
				seen.append(n)
		i += 1
	return seen


func test_every_site_has_all_five_layers_with_the_shaft_in_one_place() -> void:
	for site: String in GameState.sites:
		var level := DigSite.level(site)
		check_eq(level["layers"].size(), 5, site)
		var shaft := Vector2i(int(level["shaft"][0]), int(level["shaft"][1]))
		for layer: Dictionary in level["layers"]:
			var where := "%s L%d" % [site, layer["id"]]
			check_eq(layer["rows"].size(), Tuning.DIG_LAYER_SIZE.y, where)
			for row: String in layer["rows"]:
				check_eq(row.length(), Tuning.DIG_LAYER_SIZE.x, where)
			check_eq(_cells(layer, "O"), [shaft] as Array[Vector2i], where)
		check_eq(float(level["layers"][1]["depth_m"][0]), 18.0, "from data/dig_layers.json")


func test_a_site_only_holds_ore_its_yields_and_its_layer_both_list() -> void:
	for site: String in GameState.sites:
		for layer: Dictionary in DigSite.level(site)["layers"]:
			for deposit: Dictionary in layer["ore"]:
				var res: String = deposit["res"]
				check(res in Sieve.minerals(site, "dig"), "%s yields no %s" % [site, res])
				check(res in layer["holds"], "%s L%d holds no %s" % [site, layer["id"], res])
				check(_char(layer, Vector2i(int(deposit["at"][0]), int(deposit["at"][1]))) not in "O.#G")
				check(int(deposit["units"]) > 0)


func test_a_generated_site_is_the_same_on_every_visit() -> void:
	check_eq(DigSite.level("polar_rim"), DigSite.level("polar_rim"))
	check(DigSite.level("polar_rim")["layers"][1]["rows"] != DigSite.level("ash_ridge")["layers"][1]["rows"])


func test_a_generated_site_starts_with_a_safe_lane_east_of_the_shaft() -> void:
	for site: String in ["plains_of_dust", "polar_rim", "ash_ridge"]:
		var level := DigSite.level(site)
		var shaft := Vector2i(int(level["shaft"][0]), int(level["shaft"][1]))
		for layer: Dictionary in level["layers"]:
			for step in range(1, 4):
				check(_char(layer, shaft + Vector2i(step, 0)) == DigSite.ROCK_CHARS[layer["rock"]], "%s L%d" % [site, layer["id"]])
		var first: Dictionary = level["layers"][0]
		if not first["ore"].is_empty():
			check_eq(first["ore"][0]["at"], [shaft.x + 3, shaft.y], "%s: the autoplay's ore" % site)
		check(not level["program"].is_empty())


func test_deeper_generated_layers_have_hazards() -> void:
	var level := DigSite.level("polar_rim")
	check(not _cells(level["layers"][1], "G").is_empty(), "gas")
	check(not _cells(level["layers"][1], "U").is_empty(), "unstable")
	check(not _cells(level["layers"][0], ".").is_empty(), "caves on L1")
	check(not level["layers"][0]["caves"].is_empty())


func test_the_tutorial_cave_opens_off_the_shaft_with_one_lumenite_seam() -> void:
	var level := DigSite.level("deep_canyon")
	var first: Dictionary = level["layers"][0]
	var cave := _cave_from_shaft(level, first)
	check(cave.size() > 15, "a cave to drive about in: %d" % cave.size())
	var seams: Array = first["ore"].filter(func(d: Dictionary) -> bool: return d["res"] == "lumenite")
	check_eq(seams.size(), 1)
	var seam := Vector2i(int(seams[0]["at"][0]), int(seams[0]["at"][1]))
	check_eq(_char(first, seam), "r", "in the wall: one tile to drill")
	check(cave.any(func(c: Vector2i) -> bool: return c.distance_squared_to(seam) == 1), "beside the cave")
	check(not _cells(first, "B").is_empty(), "rock too hard for Drill Mk I")
	check(not _cells(first, "G").is_empty(), "a gas vent")


func test_the_reference_layer_is_authored_like_the_design() -> void:
	var second: Dictionary = DigSite.level("deep_canyon")["layers"][1]
	check_eq(second["rock"], "sandstone")
	for chars: String in ["s", "B", "G", "U", "."]:
		check(not _cells(second, chars).is_empty(), chars)
	check(second["ore"].any(func(d: Dictionary) -> bool: return d["res"] == "lumenite"))


func test_the_first_two_layers_are_open_to_everyone() -> void:
	for layer in [0, 1, 2]:
		check(LayerGate.can_enter(layer)["ok"], str(layer))
	check(not LayerGate.can_enter(9)["ok"], "no such layer")


func test_deeper_layers_name_what_is_missing_until_it_is_built() -> void:
	check_eq(LayerGate.can_enter(3), {"ok": false, "reason": "Needs Drill Mk II"})
	check_eq(LayerGate.can_enter(4), {"ok": false, "reason": "Programs only · Cable relay"})
	check_eq(LayerGate.can_enter(5), {"ok": false, "reason": "Needs Active cooling"})
	GameState.buildings = {"workshop": 2}
	check_eq(LayerGate.can_enter(3), {"ok": true, "reason": ""})
	GameState.buildings = {"comms_array": 2, "water_plant": 3}
	check(LayerGate.can_enter(4)["ok"])
	check(LayerGate.can_enter(5)["ok"])


func test_no_hand_driving_below_the_radio_shadow() -> void:
	for layer in [1, 2, 3]:
		check(LayerGate.manual_allowed(layer), str(layer))
	check(not LayerGate.manual_allowed(4))
	check(not LayerGate.manual_allowed(5))


func test_the_base_can_unlock_programming() -> void:
	check(not Buildings.unlocked("autonomy"))
	GameState.buildings = {"sensor_mast": 1}
	check(Buildings.unlocked("autonomy"))


## Where the level's moves take the rover from the shaft, heading east.
func test_the_tutorial_program_reaches_the_seam_without_touching_a_hazard() -> void:
	var level := DigSite.level("deep_canyon")
	var first: Dictionary = level["layers"][0]
	var at := Vector2i(int(level["shaft"][0]), int(level["shaft"][1]))
	var heading := Vector2i.RIGHT
	var drilled := 0
	for block: Dictionary in level["program"]:
		match block["op"]:
			"turn_right":
				heading = Vector2i(-heading.y, heading.x)
			"turn_left":
				heading = Vector2i(heading.y, -heading.x)
			"forward":
				for i in int(block.get("n", 1)):
					at += heading
					check(_char(first, at) in ".r", "%s is %s" % [at, _char(first, at)])
					drilled += int(_char(first, at) == "r")
	check_eq([at.x, at.y], [int(first["ore"][0]["at"][0]), int(first["ore"][0]["at"][1])])
	check_eq(drilled, 1, "one tile of drilling")
