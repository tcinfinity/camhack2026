class_name Surfaces
extends RefCounted
## Surface types per lane segment (CB-003 §2.2). The rules are in IceRules, the
## values in data/surfaces.json. Owner: WS-4.


## {"defer_until_exit": Array of command types, "lane_change_mult": float,
## "allows_lane_change_on_surface": bool}, with the fitted modules (ice tyres).
static func get_modifiers(kind: String) -> Dictionary:
	return IceRules.modifiers(kind, int(Loadout.stats().get("ice_tyres", 0)) > 0)
