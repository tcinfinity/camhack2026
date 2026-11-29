class_name LavaRules
extends RefCounted
## CB-005 lava hazards, pure rules. Road events (metres along the road):
##   {"type": "lava_bomb", "lane": n | "lanes": [n, ...], "at": m}
##       thrown from an eruption; leaves a hot patch for Tuning.LAVA_PATCH_S
##   {"type": "lava_flow", "side": "left"|"right", "reach": 1|2, "at": m}
##       lava pours across from that side for Tuning.LAVA_FLOW_S
##   {"type": "ash_cloud", "at": m}
##       blinds the feed for Tuning.LAVA_ASH_S
## No event ever closes every lane, and every one is warned
## d + FEED_DELAY + at least 1.5 s ahead (HazardDirector).

const TYPES: Array[String] = ["lava_bomb", "lava_flow", "ash_cloud"]
## Half the length along the road of a hot patch and of a flow.
const PATCH_HALF_M := 2.0
const FLOW_HALF_M := 2.0


## Seconds from warning to strike at command delay `d`.
static func notice_lead(d: float) -> float:
	return maxf(Tuning.LAVA_NOTICE_S, HazardDirector.min_warning_lead(d))


## A flow starts this long before the rover would reach it.
static func early_s(type: String) -> float:
	return Tuning.LAVA_FLOW_EARLY_S if type == "lava_flow" else 0.0


static func duration(type: String) -> float:
	match type:
		"lava_bomb":
			return Tuning.LAVA_PATCH_S
		"lava_flow":
			return Tuning.LAVA_FLOW_S
	return Tuning.LAVA_ASH_S


static func half_m(type: String) -> float:
	return FLOW_HALF_M if type == "lava_flow" else PATCH_HALF_M


## The lanes an event endangers; always leaves one open. Ash endangers none.
static func lanes(event: Dictionary) -> Array[int]:
	var out: Array[int] = []
	match str(event.get("type", "")):
		"lava_flow":
			var reach := clampi(int(event.get("reach", 1)), 1, Tuning.RUN_LANES - 1)
			for i in reach:
				out.append(Tuning.RUN_LANES - 1 - i if event.get("side") == "right" else i)
			out.sort()
		"ash_cloud":
			pass
		_:
			for lane: Variant in event.get("lanes", [event.get("lane", 1)]):
				if out.size() < Tuning.RUN_LANES - 1 and int(lane) not in out:
					out.append(int(lane))
	return out


static func label(type: String, lane_list: Array[int]) -> String:
	if type == "ash_cloud":
		return "ASH CLOUD"
	var names := PackedStringArray()
	for lane in lane_list:
		names.append(str(lane + 1))
	var where := ("LANES " if lane_list.size() > 1 else "LANE ") + "+".join(names)
	return ("LAVA FLOW · " if type == "lava_flow" else "LAVA BOMB · ") + where


## The fairness rule for authored roads: returns the lava events that, with a
## road hazard or another lava event within Tuning.LAVA_FAIR_GAP_S at top speed,
## close every lane, and the ash clouds with any danger inside them.
static func unfair(events: Array, hazards: Array) -> Array:
	var top := IceRules.top_speed()
	var gap := Tuning.LAVA_FAIR_GAP_S * top
	var dangers := events.filter(func(e: Dictionary) -> bool: return e["type"] != "ash_cloud")
	var all := dangers.duplicate()
	all.append_array(hazards)
	var out := []
	for e: Dictionary in events:
		var at := float(e["at"])
		if e["type"] == "ash_cloud":
			var blind := Tuning.LAVA_ASH_S * top
			if all.any(func(h: Dictionary) -> bool:
					return float(h["at"]) >= at and float(h["at"]) <= at + blind):
				out.append(e)
		elif e["type"] in TYPES:
			var closed := {}
			for other: Dictionary in all:
				if absf(float(other["at"]) - at) <= gap:
					var theirs: Array = lanes(other) if other["type"] in TYPES \
						else other.get("lanes", [other.get("lane", 1)])
					for lane: Variant in theirs:
						closed[int(lane)] = true
			if closed.size() >= Tuning.RUN_LANES:
				out.append(e)
	return out
