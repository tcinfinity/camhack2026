extends "res://tests/TestCase.gd"
## Mining sites (CB-001 §5.2, CONTRACTS §10): levels/sites/<id>.json via MiningSites.

const KEYS: Array[String] = ["id", "name", "danger", "resources", "hazards", "unlock",
	"camera_tier", "levels", "playable", "start_state", "globe"]


func test_the_four_sites_load_with_every_key() -> void:
	var ids := MiningSites.ids()
	ids.sort()
	check_eq(ids, ["ash_ridge", "deep_canyon", "plains_of_dust", "polar_rim"] as Array[String], "ids")
	for id in ids:
		var site := MiningSites.load_site(id)
		for key in KEYS:
			check(site.has(key), "%s has %s" % [id, key])
		check_eq(site.get("id"), id, "%s id matches its file" % id)
		check(int(site.get("danger", 0)) >= 1 and int(site.get("danger", 0)) <= 5, "%s danger 1-5" % id)
		check(site.get("start_state") in GameState.SITE_STATES, "%s start state" % id)
		check(GameState.sites.has(id), "%s is a GameState site" % id)
		check(str(site.get("unlock", {}).get("text", "")) != "", "%s explains its unlock" % id)


func test_deep_canyon_hosts_4c_and_is_the_only_playable_site() -> void:
	check_eq(MiningSites.site_for_level("4c"), "deep_canyon", "4c lives in Deep Canyon")
	for id in MiningSites.ids():
		var site := MiningSites.load_site(id)
		if id == "deep_canyon":
			check(site["playable"], "playable")
			check_eq(site["start_state"], "available", "available")
		else:
			check(not site["playable"], "%s is data only" % id)
			check_eq(site["start_state"], "locked", "%s is locked" % id)
			check(site["levels"].is_empty(), "%s hosts no level yet" % id)
		for level: String in site["levels"]:
			check(not MiningWorld.load_level(level).is_empty(), "%s level %s exists" % [id, level])


func test_site_hazards_match_the_brief() -> void:
	check_eq(MiningSites.load_site("deep_canyon")["hazards"], ["rockfall", "quake", "echo"], "deep canyon")
	check_eq(MiningSites.load_site("ash_ridge")["hazards"], ["eruption", "lava_flow"], "ash ridge")
