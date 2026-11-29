class_name PolarSite
extends RefCounted
## The Polar Rim's data (levels/sites/polar_rim/): look, cold and chunk pool.

const DIR := "res://levels/sites/polar_rim/"


static func data() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(DIR + "site.json"))


## {chunks: {id: def}, tiers: [[ids], ...]}: the format of levels/run_chunks.json
## plus "surfaces" per chunk.
static func chunks() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(DIR + "chunks.json"))


## Chunks laid end to end: {length, hazards (road and sky), surfaces}, absolute metres.
static func join(ids: Array) -> Dictionary:
	var pool: Dictionary = chunks()["chunks"]
	var out := {"length": 0.0, "hazards": [], "surfaces": []}
	for id: String in ids:
		var def: Dictionary = pool[id]
		var sky: Array = def.get("events", []).filter(
			func(e: Dictionary) -> bool: return e["type"] in ["falling_rock", "eruption"])
		for key: Array in [["hazards", def.get("hazards", []) + sky], ["surfaces", def.get("surfaces", [])]]:
			for e: Dictionary in key[1]:
				var copy := e.duplicate(true)
				copy["at"] = out["length"] + float(e["at"])
				out[key[0]].append(copy)
		out["length"] += float(def["length"])
	return out
