extends Node
## Bosses and telemetry dead zones (CB-003 §6). Data: data/bosses.json. Owner:
## WS-7. Nothing here acts by itself: the hub (or a demo) opens a dead zone and
## the fight reports the defeat.

const DATA := "res://data/bosses.json"
const THREAT := "EXTREME"
const WARNING := "A destroyed rover loses its modules."

var _data := {}


func def(boss_id: String) -> BossDef:
	var bosses: Dictionary = _load().get("bosses", {})
	return BossDef.from_dict(boss_id, bosses[boss_id]) if bosses.has(boss_id) else null


func chunk(chunk_id: String) -> Dictionary:
	return _load().get("chunks", {}).get(chunk_id, {})


## The site goes dark and Houston reports it (with advice the first time ever).
## False if the boss is unknown, beaten, or already there.
func open_dead_zone(boss_id: String) -> bool:
	var boss := def(boss_id)
	if boss == null or StoryDirector.flag(boss_id + "_defeated") \
			or SiteRegistry.telemetry_lost(boss.site):
		return false
	SiteRegistry.set_telemetry_lost(boss.site, true, boss_id)
	Link.radio("boss_dead_zone")
	if not StoryDirector.flag("dead_zone_warned"):
		StoryDirector.set_flag("dead_zone_warned")
		Link.radio("boss_dead_zone_first")
	return true


## Telemetry comes back and the story moves on.
func defeated(boss_id: String) -> void:
	var boss := def(boss_id)
	if boss == null:
		return
	SiteRegistry.set_telemetry_lost(boss.site, false)
	Link.radio("boss_%s_down" % boss_id)
	StoryDirector.set_flag(boss_id + "_defeated")
	StoryDirector.on_event("boss_defeated")


## The briefing card before a fight. A soft gate: the player can always go.
func briefing(boss_id: String) -> Dictionary:
	var boss := def(boss_id)
	if boss == null:
		return {}
	var recommended: Array = boss.recommended.map(func(r: Dictionary) -> Dictionary:
		return {"item": r["item"], "done": _met(r)})
	return {"name": boss.name, "site": boss.site, "threat": THREAT, "warning": WARNING,
		"recommended": recommended}


## The hub checklist that gates a story beat: [{"item": String, "done": bool}].
## Only the final boss has one, and it is not written yet.
@warning_ignore("unused_parameter")
func readiness(boss_id: String) -> Array[Dictionary]:
	return []


func _met(r: Dictionary) -> bool:
	if r.has("trust"):
		return GameState.solkin_trust >= int(r["trust"])
	return Buildings.tier(r["building"]) >= int(r["tier"])


func _load() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
		if parsed is Dictionary:
			_data = parsed
		else:
			push_error("Bosses: %s is not a JSON object" % DATA)
	return _data
