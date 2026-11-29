class_name SiteCatalog
extends RefCounted
## Mining site info for the globe (CB-001 §5.2, CONTRACTS §10). Owner: A.
##
## Reads Worker C's site files through MiningSites (levels/sites/<id>.json;
## format documented in missions/mining/MiningSites.gd) and normalises them for
## the globe: name, danger (1-5), surface and dig resources (data/yields.json),
## resource_tier (1-3, from the rarest), hazards
## (readable text), unlock (String shown on a locked pin; the file's
## {"type", "value", "text"} object is kept as unlock_data), camera_tier,
## upgrades, levels, playable, lat / lon (from the file's "globe").
## upgrades are derived when a file does not give them.
## Site state and explored fraction live in GameState.sites.

const Sieve := preload("res://data/Sieve.gd")
## Hazard ids in the site files -> briefing text.
const HAZARD_TEXT := {
	"rockfall": "rockfalls", "quake": "quakes", "echo": "Echo sightings", "eruption": "eruptions",
	"lava_flow": "lava flows", "dust_devil": "dust devils", "blizzard": "blizzards",
	"cold": "cold drains battery",
}


## Every site that has a file and a GameState entry, in file-id order.
static func all() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in MiningSites.ids():
		if GameState.sites.has(id):
			out.append(site(id))
	return out


static func site(id: String) -> Dictionary:
	var raw := MiningSites.load_site(id)
	raw["id"] = id
	var d := normalize(raw)
	return d


## A site file's dictionary in the shape the globe uses.
static func normalize(raw: Dictionary) -> Dictionary:
	var d := raw.duplicate(true)
	d["name"] = str(d.get("name", d.get("id", "?")))
	d["danger"] = clampi(int(d.get("danger", 1)), 1, 5)
	d["camera_tier"] = clampi(int(d.get("camera_tier", 1)), 1, 4)
	for layer: String in ["surface", "dig"]:
		d[layer] = Sieve.minerals(str(d.get("id", "")), layer)
	if not d.has("resource_tier"):
		var rarest := Economy.RESOURCES.find(Sieve.rarest(str(d.get("id", ""))))
		d["resource_tier"] = 3 if rarest >= Economy.RESOURCES.find("areite") \
				else (2 if rarest >= Economy.RESOURCES.find("vantrium") else 1)
	d["resource_tier"] = clampi(int(d["resource_tier"]), 1, 3)
	var unlock: Variant = d.get("unlock", "")
	if unlock is Dictionary:
		d["unlock_data"] = unlock
		d["unlock"] = str(unlock.get("text", ""))
	if not d.has("upgrades"):
		var ud: Dictionary = d.get("unlock_data", {})
		d["upgrades"] = [str(ud["value"]).replace("_", " ")] if ud.get("type", "") == "upgrade" else []
	var g: Variant = d.get("globe")
	d["lat"] = float((g as Dictionary).get("lat", 0.0)) if g is Dictionary else float(d.get("lat", 0.0))
	d["lon"] = float((g as Dictionary).get("lon", 0.0)) if g is Dictionary else float(d.get("lon", 0.0))
	var hazards: Array[String] = []
	for h: Variant in d.get("hazards", []):
		hazards.append(HAZARD_TEXT.get(str(h), str(h).replace("_", " ")))
	d["hazards"] = hazards
	d["levels"] = d.get("levels", [])
	d["playable"] = bool(d.get("playable", true))
	return d


## Unit vector on the globe for a site (object space, +Z faces lon 0).
static func direction(d: Dictionary) -> Vector3:
	var lat := deg_to_rad(float(d.get("lat", 0.0)))
	var lon := deg_to_rad(float(d.get("lon", 0.0)))
	return Vector3(cos(lat) * sin(lon), sin(lat), cos(lat) * cos(lon))
