class_name Surfaces
extends RefCounted
## Surface types per lane segment (CB-003 §2.2). STUB: every surface drives like
## dirt. Owner: WS-4.


## {"defer_until_exit": Array of command types, "lane_change_mult": float,
## "allows_lane_change_on_surface": bool}.
@warning_ignore("unused_parameter")
static func get_modifiers(kind: String) -> Dictionary:
	return {"defer_until_exit": [], "lane_change_mult": 1.0, "allows_lane_change_on_surface": true}
