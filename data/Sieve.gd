extends RefCounted
## Sieving (CB-002 §2.3), shown on the results screen: banked regolith becomes resources.
## Pure maths, no autoloads beyond Economy's resource list and Tuning. Owner: C.
##
## amount[res] = round(banked_regolith / 10 * data/yields.json[site][res] * REFINERY_MULT[tier])
## yields.json gives resources per 10 units of banked regolith at refinery tier 0.
## Use: Economy.earn(Sieve.process(result.banked, result.site_id, refinery_tier))
## (preload "res://data/Sieve.gd"; there is no class_name).

const PATH := "res://data/yields.json"


## The site's yields per 10 units, or {} if the site is unknown.
static func yields(site_id: String) -> Dictionary:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not data is Dictionary:
		return {}
	var row: Variant = data.get(site_id, {})
	return row if row is Dictionary else {}


## {resource: units} for every resource in Economy.RESOURCES (zeros included).
## tier: refinery upgrade tier, 0 = none; clamped to the table.
static func process(banked_regolith: int, site_id: String, refinery_tier := 0) -> Dictionary:
	var row := yields(site_id)
	var mult: float = Tuning.REFINERY_MULT[clampi(refinery_tier, 0, Tuning.REFINERY_MULT.size() - 1)]
	var out := {}
	for res: String in Economy.RESOURCES:
		out[res] = roundi(maxi(banked_regolith, 0) / 10.0 * float(row.get(res, 0.0)) * mult)
	return out
