class_name LayerGate
## Which layers of a deep dig the base can reach (CB-005 §2, CONTRACTS §15).
## data/dig_layers.json names each layer's unlock id. Owner: C.

const DigSite := preload("res://missions/dig/DigSite.gd")


## {ok, reason}: reason is the layer's requirement when it is locked.
static func can_enter(layer: int, site_id := "") -> Dictionary:
	if layer == 0:
		return {"ok": true, "reason": ""}
	var entry := _entry(layer, site_id)
	if entry.is_empty():
		return {"ok": false, "reason": "No such layer"}
	if entry["needs"] == "" or Buildings.unlocked(entry["needs"]):
		return {"ok": true, "reason": ""}
	return {"ok": false, "reason": entry["needs_text"]}


## False below the radio shadow: only an uploaded program runs there.
static func manual_allowed(layer: int) -> bool:
	return float(_entry(layer, "").get("depth_m", [0.0])[0]) < Tuning.RADIO_SHADOW_DEPTH


static func _entry(layer: int, site_id: String) -> Dictionary:
	for entry: Dictionary in DigSite.table(site_id):
		if entry["id"] == layer:
			return entry
	return {}
