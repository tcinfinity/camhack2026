class_name IceRules
extends RefCounted
## CB-003 §2.2: ice is a predictable extra delay, never a random slide.
## Pure rules; the values per surface are in data/surfaces.json.

const DATA := "res://data/surfaces.json"
static var _surfaces := {}


## {defer_until_exit: [command types], lane_change_mult, allows_lane_change_on_surface}
static func modifiers(kind: String, ice_tyres: bool) -> Dictionary:
	if _surfaces.is_empty():
		_surfaces = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	var out := {"defer_until_exit": [], "lane_change_mult": 1.0, "allows_lane_change_on_surface": true}
	var def: Variant = _surfaces.get(kind)
	if def is Dictionary:
		var tyres: Dictionary = def.get("ice_tyres", {}) if ice_tyres else {}
		for key: String in out:
			out[key] = tyres.get(key, def.get(key, out[key]))
	return out


## Seconds before a patch that Earth is warned: d is the command delay, f the feed delay.
static func notice_lead(d: float, f: float) -> float:
	return maxf(Tuning.ICE_NOTICE_S, d + f + Tuning.ICE_NOTICE_MARGIN_S)


## The fastest the rover can drive on a prospecting road.
static func top_speed() -> float:
	return Tuning.RUN_SPEEDS.max() * Tuning.RUN_SLOPE_DOWN_MULT * RunDifficulty.speed_mult(INF, Tuning.RUN_DIFF_MAX_LEVEL)


## The fairness rule: hazards (in any lane) on a patch or within
## Tuning.ICE_EXIT_CLEAR_SECONDS of its exit at top speed. A fair road returns [].
static func unfair(patches: Array, hazards: Array) -> Array:
	var clear_m := Tuning.ICE_EXIT_CLEAR_SECONDS * top_speed()
	var out := []
	for h: Dictionary in hazards:
		var at := float(h["at"])
		for p: Dictionary in patches:
			if at >= float(p["at"]) and at <= float(p["at"]) + float(p["length"]) + clear_m:
				out.append(h)
				break
	return out
