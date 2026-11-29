class_name MiningSites
extends RefCounted
## Mining sites (CB-001 §5.2, CONTRACTS §10): one file per site, levels/sites/<id>.json.
## Owner: C. The globe screen and the mining mission read them through this class.
##
## Format:
##   id           String, matches the file name and a key of GameState.sites
##   name         String, player-facing (working name)
##   danger       int 1..5
##   resources    [String]: what can be mined there, e.g. ["rare ore", "Lumenite"]
##   hazards      [String]: "rockfall" | "quake" | "echo" | "eruption" | "lava_flow" |
##                "dust_devil" | "blizzard" | "cold" (for the briefing card)
##   unlock       {"type": "none" | "ore" | "story" | "survey", "value": resource
##                units to spend or story beat (see SiteRegistry.check_unlocks), "text": the requirement as shown on hover}
##   camera_tier  int 1..4: recommended camera tier for the briefing card
##   levels       [String]: mining level ids it hosts (levels/mining_<id>.json)
##   playable     bool: false = data only for now (shown on the globe, cannot launch)
##   start_state  "locked" | "available": its GameState state in a new game
##   globe        {"lat": degrees north, "lon": degrees east}: where its pin sits

const DIR := "res://levels/sites"


## Site ids, from the files present.
static func ids() -> Array[String]:
	var out: Array[String] = []
	for f in DirAccess.get_files_at(DIR):
		if f.ends_with(".json"):
			out.append(f.trim_suffix(".json"))
	out.sort()
	return out


## The site's data, or {} if there is no such file or it is not valid JSON.
static func load_site(id: String) -> Dictionary:
	var text := FileAccess.get_file_as_string("%s/%s.json" % [DIR, id])
	var data: Variant = JSON.parse_string(text) if text != "" else null
	return data if data is Dictionary else {}


## The id of the site hosting mining level `level_id`, or "".
static func site_for_level(level_id: String) -> String:
	for id in ids():
		if level_id in load_site(id).get("levels", []):
			return id
	return ""


## After a mining run: each site gets the share of its hosted levels completed,
## and is marked explored once all of them are.
static func record_completed(level_ids: Array) -> void:
	for id in ids():
		var hosted: Array = load_site(id).get("levels", [])
		if hosted.is_empty():
			continue
		var done := hosted.filter(func(l: String) -> bool: return l in level_ids).size()
		if done == 0:
			continue
		var share := float(done) / hosted.size()
		GameState.set_site_explored(id, maxf(GameState.site_explored(id), share))
		if share >= 1.0:
			GameState.set_site_state(id, "explored")
