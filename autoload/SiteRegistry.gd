extends Node
## Sites, prospects found by running, and unlock progress (CB-002 §2.4, §4).
## See docs/CONTRACTS.md §11. Owner: C (data) and A (hub). Site states live in
## GameState.sites (CB-001); this adds prospects and the distance rules on top.

signal prospect_detected(site_id: String)
signal site_unlocked(site_id: String)
signal progress_changed(site_id: String)

## The unlock types a site file may state (levels/sites/<id>.json); the globe
## shows the file's text, so each type here is exactly what that text promises.
const RULES: Array[String] = ["none", "ore", "story", "survey"]

## site id -> {"found": bool, "progress_m": float, "target_m": float}
var prospects := {}
var rng := RandomNumberGenerator.new()


## Opens every locked "ore" or "story" site whose requirement is now met.
## ("survey" sites open through add_survey_distance.) The hub calls it.
func check_unlocks() -> void:
	for id: String in GameState.sites:
		if GameState.site_state(id) != "locked":
			continue
		var rule := _rule(id)
		var met := false
		match rule.get("type", ""):
			"none":
				met = true
			"ore":
				met = Economy.spent() >= int(rule.get("value", 0))
			"story":
				met = _story_done(str(rule.get("value", "")))
		if met:
			GameState.set_site_state(id, "available")
			site_unlocked.emit(id)


## "12 / 20" toward an "ore" requirement, or "".
func requirement_progress(site_id: String) -> String:
	var rule := _rule(site_id)
	if rule.get("type", "") != "ore":
		return ""
	return "%d / %d" % [mini(Economy.spent(), int(rule.get("value", 0))), int(rule.get("value", 0))]


## The prospect a run at `from_site` can find next, or "" if none is left.
func next_prospect(from_site: String) -> String:
	for id: String in GameState.sites:
		if id != from_site and GameState.site_state(id) == "locked" and not is_found(id) \
				and _rule(id).get("type", "") == "survey":
			return id
	return ""


func is_found(site_id: String) -> bool:
	return prospects.get(site_id, {}).get("found", false)


## Call as a single run's distance grows. Past Tuning.PROSPECT_THRESHOLD_M each
## further PROSPECT_ROLL_EVERY_M rolls a growing chance; found for certain by
## threshold x PROSPECT_PITY. Returns the site id found by this call, or "".
func roll_discovery(from_site: String, run_distance_before: float, run_distance_now: float) -> String:
	var target := next_prospect(from_site)
	if target == "" or run_distance_now < Tuning.PROSPECT_THRESHOLD_M:
		return ""
	var step := Tuning.PROSPECT_ROLL_EVERY_M
	var first := int(floor(maxf(run_distance_before - Tuning.PROSPECT_THRESHOLD_M, 0.0) / step))
	var last := int(floor((run_distance_now - Tuning.PROSPECT_THRESHOLD_M) / step))
	var pity_at := Tuning.PROSPECT_THRESHOLD_M * Tuning.PROSPECT_PITY
	for i in range(first + 1, last + 1):
		var chance := minf(Tuning.PROSPECT_CHANCE_STEP * i, 1.0)
		if run_distance_now >= pity_at or rng.randf() < chance:
			return _found(target)
	if run_distance_now >= pity_at:
		return _found(target)
	return ""


## Adds run distance toward unlocking every found prospect (summed across runs).
func add_survey_distance(metres: float) -> void:
	for id: String in prospects:
		var p: Dictionary = prospects[id]
		if not p["found"] or GameState.site_state(id) != "locked":
			continue
		p["progress_m"] = minf(float(p["progress_m"]) + maxf(metres, 0.0), float(p["target_m"]))
		progress_changed.emit(id)
		if p["progress_m"] >= p["target_m"]:
			GameState.set_site_state(id, "available")
			site_unlocked.emit(id)


## 0..1 toward unlocking a found prospect.
func unlock_progress(site_id: String) -> float:
	var p: Dictionary = prospects.get(site_id, {})
	if p.is_empty() or float(p["target_m"]) <= 0.0:
		return 0.0
	return clampf(float(p["progress_m"]) / float(p["target_m"]), 0.0, 1.0)


## CB-003 §6.1: a dead zone. Kept with the site in GameState.sites, so it is saved.
func telemetry_lost(site_id: String) -> bool:
	return GameState.sites.get(site_id, {}).get("telemetry_lost", false)


func boss_id(site_id: String) -> String:
	return GameState.sites.get(site_id, {}).get("boss_id", "")


func set_telemetry_lost(site_id: String, lost: bool, boss := "") -> void:
	if not GameState.sites.has(site_id):
		return
	GameState.sites[site_id]["telemetry_lost"] = lost
	GameState.sites[site_id]["boss_id"] = boss
	GameState.site_changed.emit(site_id)


func to_dict() -> Dictionary:
	return prospects.duplicate(true)


func from_dict(d: Dictionary) -> void:
	prospects = d.duplicate(true)


func _rule(site_id: String) -> Dictionary:
	return MiningSites.load_site(site_id).get("unlock", {})


## "mining_complete": a deep dig played to its end. A site already explored
## means one was, in saves from before the flag.
func _story_done(beat: String) -> bool:
	if GameState.story.get(beat, false):
		return true
	return beat == "mining_complete" and GameState.sites.keys().any(
			func(id: String) -> bool: return GameState.site_state(id) == "explored")


func _found(site_id: String) -> String:
	prospects[site_id] = {"found": true, "progress_m": 0.0, "target_m": Tuning.SITE_UNLOCK_DISTANCE_M}
	prospect_detected.emit(site_id)
	return site_id
