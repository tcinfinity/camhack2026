extends "res://tests/TestCase.gd"
## Sieving maths (CB-002 §2.3): banked regolith x data/yields.json x refinery tier.

const Sieve := preload("res://data/Sieve.gd")


func test_yields_scale_per_ten_units_at_tier_zero() -> void:
	check_eq(Sieve.process(10, "deep_canyon", 0), {"iron": 6, "ice": 2, "lumenite": 2, "rare": 0}, "10 units")
	check_eq(Sieve.process(40, "deep_canyon", 0), {"iron": 24, "ice": 8, "lumenite": 6, "rare": 1}, "40 units")


func test_every_resource_is_listed_even_when_zero() -> void:
	var r := Sieve.process(20, "plains_of_dust", 0)
	check_eq(r.keys(), Economy.RESOURCES, "all four, in Economy order")
	check_eq(r["lumenite"], 0, "none in the plains")


func test_a_better_refinery_yields_more() -> void:
	var base := Sieve.process(100, "ash_ridge", 0)
	var up := Sieve.process(100, "ash_ridge", 2)
	for res: String in base:
		check(up[res] >= base[res], "%s never less" % res)
	check_eq(up["lumenite"], roundi(base["lumenite"] * Tuning.REFINERY_MULT[2]), "scaled by the tier")
	check_eq(Sieve.process(100, "ash_ridge", 99), Sieve.process(100, "ash_ridge",
		Tuning.REFINERY_MULT.size() - 1), "tier clamped to the best")
	check_eq(Sieve.process(100, "ash_ridge", -1), base, "and to tier 0")


func test_nothing_banked_or_an_unknown_site_gives_zeros() -> void:
	var zeros := {"iron": 0, "ice": 0, "lumenite": 0, "rare": 0}
	check_eq(Sieve.process(0, "deep_canyon", 1), zeros, "nothing banked")
	check_eq(Sieve.process(30, "olympus", 1), zeros, "unknown site")


func test_every_site_has_a_yield_row() -> void:
	for id: String in GameState.sites:
		check(Sieve.yields(id).size() > 0, "%s has yields" % id)


func test_economy_takes_the_result() -> void:
	Economy.reset()
	var before := Economy.amount("iron")
	Economy.earn(Sieve.process(50, "deep_canyon", 0))
	check_eq(Economy.amount("iron"), before + 30, "earned")
	Economy.reset()
