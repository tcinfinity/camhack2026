extends "res://tests/TestCase.gd"
## The mineral ladder: which site's surface and deep dig give what, how a dig
## pays out, and the old "rare" in a save.

const Sieve := preload("res://data/Sieve.gd")
const DigSites := preload("res://missions/dig/DigSites.gd")

## Sites in the order a player reaches them.
const PATH_OF_SITES: Array[String] = ["deep_canyon", "plains_of_dust", "polar_rim", "ash_ridge"]
## Ice is water, not a mineral: it is outside the ladder.
const WINDOWS := {"deep_canyon": ["iron", "lumenite"], "plains_of_dust": ["iron", "lumenite", "vantrium"],
		"polar_rim": ["lumenite", "vantrium", "areite"], "ash_ridge": ["vantrium", "areite", "solite"]}


func test_the_ladder_rises_in_rarity() -> void:
	check_eq(Economy.RESOURCES, ["iron", "ice", "lumenite", "vantrium", "areite", "solite"] as Array[String])
	for r: String in Economy.RESOURCES:
		check(Economy.NAMES.has(r), "%s has a name" % r)
		check(not ResourceIcon.facets(r).is_empty(), "%s has an icon" % r)
		check(ResourceIcon.COLORS.has(r), "%s has a colour" % r)


func test_each_new_site_moves_one_window_up_the_ladder() -> void:
	for site: String in PATH_OF_SITES:
		var here := {}
		for layer: String in ["surface", "dig"]:
			for r: String in Sieve.minerals(site, layer):
				check(r in Economy.RESOURCES, "%s %s: %s" % [site, layer, r])
				if r != "ice":
					here[r] = true
		check_eq(Economy.RESOURCES.filter(func(r: String) -> bool: return here.has(r)), WINDOWS[site], site)


func test_a_dig_is_where_the_rarest_mineral_is_plentiful() -> void:
	for site: String in PATH_OF_SITES:
		var rarest: String = WINDOWS[site][-1]
		check_eq(Sieve.rarest(site), rarest, "%s dig" % site)
		var surface := Sieve.yields(site)
		var dig := Sieve.yields(site, "dig")
		var surface_share := float(surface.get(rarest, 0.0)) / _total(surface)
		check(float(dig[rarest]) / _total(dig) > surface_share, "%s: dig richer in %s" % [site, rarest])


func test_every_new_site_scoops_something_new_on_the_surface() -> void:
	var seen := {}
	for site: String in PATH_OF_SITES:
		var found := Sieve.minerals(site, "surface")
		check(found.any(func(r: String) -> bool: return not seen.has(r)), "%s: %s" % [site, found])
		for r: String in found:
			seen[r] = true


func test_a_dug_load_pays_what_was_mined() -> void:
	var result := {"kind": "dig", "site_id": "ash_ridge", "banked": 6, "resources": {"areite": 4, "solite": 2}}
	var got := Sieve.earnings(result)
	check_eq([got["areite"], got["solite"], got["ice"]], [4, 2, 0], "as mined")
	check_eq(got.keys(), Economy.RESOURCES as Array, "every resource listed")
	check_eq(Sieve.earnings(result, 2)["areite"], roundi(4 * Tuning.REFINERY_MULT[2]), "refined")


func test_a_run_is_sieved_by_the_surface() -> void:
	var result := {"kind": "prospect", "site_id": "deep_canyon", "banked": 20}
	check_eq(Sieve.earnings(result), Sieve.process(20, "deep_canyon"))


func test_a_dense_echo_holds_the_sites_rarest() -> void:
	for site: String in PATH_OF_SITES:
		check_eq(DigSites.level(site)["world"].get("echo_res", ""), Sieve.rarest(site), site)


func test_a_generated_dig_puts_the_rarest_ahead_of_the_bot() -> void:
	for site: String in ["deep_canyon", "plains_of_dust", "polar_rim"]:
		var world: Dictionary = DigSites.level(site)["world"]
		check_eq(world["deposits"][0]["res"], Sieve.rarest(site), site)
		for d: Dictionary in world["deposits"]:
			check(d["res"] in Sieve.minerals(site, "dig"), "%s: %s" % [site, d["res"]])


func test_an_old_saves_rare_ore_becomes_areite() -> void:
	Economy.from_dict({"iron": 5, "rare": 3, "areite": 1})
	check_eq(Economy.amount("areite"), 4, "carried over")
	check(not Economy.inventory().has("rare"), "gone")
	Economy.reset()


func _total(row: Dictionary) -> float:
	var n := 0.0
	for r: String in row:
		n += float(row[r])
	return n


func test_the_first_sites_surface_is_iron_and_its_mine_has_the_lumenite() -> void:
	check_eq(Sieve.minerals("deep_canyon"), ["iron"] as Array[String], "surface")
	check("lumenite" in Sieve.minerals("deep_canyon", "dig"), "underground")


func test_the_second_site_has_iron_lumenite_and_one_new_ore() -> void:
	for r: String in ["iron", "lumenite", "vantrium"]:
		check(r in Sieve.minerals("plains_of_dust"), r)
	check(not "areite" in Sieve.minerals("plains_of_dust"), "nothing rarer")


func test_the_tutorial_run_is_iron_only_wherever_it_is() -> void:
	var got := Sieve.earnings({"kind": "prospect", "site_id": "ash_ridge", "banked": 12, "tutorial": true})
	check_eq(got["iron"], 12, "iron")
	check_eq(got.values().reduce(func(a: int, b: int) -> int: return a + b, 0), 12, "nothing else")
