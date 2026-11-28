class_name SiteCatalog
extends RefCounted
## Mining site info for the globe (CB-001 §5.2, CONTRACTS §10). Owner: A.
##
## Reads levels/sites/<id>.json (owner C) when it exists; until then, and for
## any key a file leaves out, it falls back to FALLBACK below. Keys read:
## name, danger (1-5), resources (Array[String]), resource_tier (1-3), hazards
## (Array[String]), unlock (String: the requirement shown on a locked pin),
## camera_tier (recommended, 1-4), upgrades (Array[String]), levels
## (Array[String]), lat / lon (degrees: where the pin sits on the globe).
## Site state and explored fraction live in GameState.sites.

const DIR := "res://levels/sites"
const ORDER: Array[String] = ["plains_of_dust", "ash_ridge", "deep_canyon", "polar_rim"]
const FALLBACK := {
	"plains_of_dust": {
		"name": "Plains of Dust", "danger": 1, "resources": ["iron", "ice"], "resource_tier": 1,
		"hazards": ["dust devils"], "unlock": "Spend 20 ore at the base", "camera_tier": 1,
		"upgrades": [], "levels": [], "lat": 12.0, "lon": -40.0,
	},
	"ash_ridge": {
		"name": "Ash Ridge", "danger": 3, "resources": ["Lumenite"], "resource_tier": 2,
		"hazards": ["eruptions", "lava flows"], "unlock": "Needs a heat shield", "camera_tier": 2,
		"upgrades": ["heat shield"], "levels": [], "lat": 18.0, "lon": -133.0,
	},
	"deep_canyon": {
		"name": "Deep Canyon", "danger": 4, "resources": ["rare ore", "Lumenite"], "resource_tier": 3,
		"hazards": ["rockfalls", "quakes", "Echo sightings"], "unlock": "", "camera_tier": 2,
		"upgrades": ["lidar"], "levels": ["4a", "4b", "4c"], "lat": -8.0, "lon": -72.0,
	},
	"polar_rim": {
		"name": "Polar Rim", "danger": 2, "resources": ["ice"], "resource_tier": 1,
		"hazards": ["blizzards", "cold drains battery"], "unlock": "Needs an insulated battery",
		"camera_tier": 2, "upgrades": ["insulated battery"], "levels": [], "lat": 74.0, "lon": 20.0,
	},
}


## Every site, in globe order: {id, name, danger, ...} with fallbacks filled in.
static func all(dir := DIR) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in ORDER:
		out.append(site(id, dir))
	return out


static func site(id: String, dir := DIR) -> Dictionary:
	var d: Dictionary = FALLBACK.get(id, {}).duplicate(true)
	var path := "%s/%s.json" % [dir, id]
	if FileAccess.file_exists(path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed is Dictionary:
			d.merge(parsed, true)
		else:
			push_warning("SiteCatalog: %s is not a JSON object; using the fallback" % path)
	d["id"] = id
	d["danger"] = clampi(int(d.get("danger", 1)), 1, 5)
	d["resource_tier"] = clampi(int(d.get("resource_tier", 1)), 1, 3)
	return d


## Unit vector on the globe for a site (object space, +Z faces lon 0).
static func direction(d: Dictionary) -> Vector3:
	var lat := deg_to_rad(float(d.get("lat", 0.0)))
	var lon := deg_to_rad(float(d.get("lon", 0.0)))
	return Vector3(cos(lat) * sin(lon), sin(lat), cos(lat) * cos(lon))
