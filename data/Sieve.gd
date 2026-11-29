extends RefCounted
## Sieving (CB-002 §2.3), shown on the results screen: banked regolith becomes resources.
## Pure maths, no autoloads beyond Economy's resource list and Tuning. Owner: C.
##
## Surface: amount[res] = round(banked_regolith / 10 * yields[site].surface[res] * REFINERY_MULT[tier])
## A dig pays the minerals the bot banked (result.resources), times REFINERY_MULT[tier].
## Use: Economy.earn(Sieve.earnings(result, refinery_tier))
## (preload "res://data/Sieve.gd"; there is no class_name).

const PATH := "res://data/yields.json"
## The tutorial run (result.tutorial) yields only iron, whatever the site.
const TUTORIAL_ROW := {"iron": 10}


## The site's row: "surface" (per 10 units) or "dig" (deposit weights), or {}.
static func yields(site_id: String, layer := "surface") -> Dictionary:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not data is Dictionary:
		return {}
	var row: Variant = data.get(site_id, {})
	return row.get(layer, {}) if row is Dictionary else {}


## What a site's layer gives, commonest first (Economy.RESOURCES order).
static func minerals(site_id: String, layer := "surface") -> Array[String]:
	var row := yields(site_id, layer)
	return Economy.RESOURCES.filter(func(r: String) -> bool: return float(row.get(r, 0.0)) > 0.0)


## The rarest thing the site's deep dig holds, or "" for an unknown site.
static func rarest(site_id: String) -> String:
	var found := minerals(site_id, "dig")
	return "" if found.is_empty() else found[-1]


## {resource: units} for every resource in Economy.RESOURCES (zeros included).
## tier: refinery upgrade tier, 0 = none; clamped to the table.
static func process(banked_regolith: int, site_id: String, refinery_tier := 0) -> Dictionary:
	return _sieve(banked_regolith, yields(site_id), refinery_tier)


## The surface row a run's result was sieved by.
static func surface_row(result: Dictionary) -> Dictionary:
	return TUTORIAL_ROW if result.get("tutorial", false) else yields(str(result.get("site_id", "")))


static func _sieve(banked_regolith: int, row: Dictionary, refinery_tier: int) -> Dictionary:
	var per_unit := maxi(banked_regolith, 0) / 10.0 * _mult(refinery_tier)
	var out := {}
	for res: String in Economy.RESOURCES:
		out[res] = roundi(per_unit * float(row.get(res, 0.0)))
	return out


## What a finished run or dig (RunState's result) pays.
static func earnings(result: Dictionary, refinery_tier := 0) -> Dictionary:
	if result.get("kind", "") != "dig" or not result.has("resources"):
		var sieved := _sieve(int(result.get("banked", 0)), surface_row(result), refinery_tier)
		var whole: Dictionary = result.get("specimens", {})   # CB-005: paid as found
		for res: String in whole:
			sieved[res] = int(sieved.get(res, 0)) + int(whole[res])
		return sieved
	var mined: Dictionary = result["resources"]
	var out := {}
	for res: String in Economy.RESOURCES:
		out[res] = roundi(int(mined.get(res, 0)) * _mult(refinery_tier))
	return out


static func _mult(refinery_tier: int) -> float:
	return Tuning.REFINERY_MULT[clampi(refinery_tier, 0, Tuning.REFINERY_MULT.size() - 1)]
