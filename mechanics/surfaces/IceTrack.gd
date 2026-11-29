class_name IceTrack
extends RefCounted
## The ice on a road: surface entries {lane | lanes, at, length, surface} in
## metres, as in a chunk's "surfaces".

var patches: Array = []
var ice_tyres := false


func _init(entries: Array = [], tyres := false) -> void:
	ice_tyres = tyres
	add(entries)


## Endless roads add entries as they grow.
func add(entries: Array) -> void:
	for e: Dictionary in entries:
		for lane: Variant in e.get("lanes", [e.get("lane", 1)]):
			patches.append({"lane": int(lane), "start": float(e["at"]),
				"end": float(e["at"]) + float(e["length"]), "surface": str(e.get("surface", "ice"))})
	patches.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["start"] < b["start"])


func surface_at(lane: int, distance: float) -> String:
	for p in patches:
		if p["lane"] == lane and distance >= p["start"] and distance < p["end"]:
			return p["surface"]
	return ""


## Where the ice under (lane, distance) ends, through touching patches; -1 if dry.
func exit_at(lane: int, distance: float) -> float:
	var exit := -1.0
	for p in patches:   # sorted by start
		if p["lane"] != lane:
			continue
		var at := distance if exit < 0.0 else exit
		if at >= p["start"] - 0.001 and distance < p["end"] and at < p["end"]:
			exit = p["end"]
	return exit


## Where a command of `type` reaching a rover at (lane, distance) has to wait
## until; -1 if it takes effect now.
func defer_to(type: String, lane: int, distance: float) -> float:
	var surface := surface_at(lane, distance)
	if surface == "" or type not in IceRules.modifiers(surface, ice_tyres)["defer_until_exit"]:
		return -1.0
	return exit_at(lane, distance)


func lane_change_mult(lane: int, distance: float) -> float:
	return float(IceRules.modifiers(surface_at(lane, distance), ice_tyres)["lane_change_mult"])


## Metres from `distance` to the start of the next patch ahead; INF if none.
func next_ahead(distance: float) -> float:
	for p in patches:
		if p["start"] >= distance:
			return p["start"] - distance
	return INF
