extends Node
## Cross-mission state. See docs/CONTRACTS.md.

signal ore_changed(ore: int)
signal hull_changed(hull: int)
signal camera_tier_changed(tier: int)
signal site_changed(site_id: String)

const SITE_STATES: Array[String] = ["locked", "available", "explored", "depleted"]

var demo_mode := false
var ore := 0: set = _set_ore
var hull := 3: set = _set_hull
var solkin_trust := 0
var unlocked_missions: Array[String] = ["launch"]
## Feature flags. Cut scope by turning a flag off, not by deleting code.
var flags := {
	"solkin_encounter": false,
	"glitches": true,
	"dust_storm": true,
	"powerups": true,
	"echo_hurler": true,   # the miniboss on surface runs (never in --demo)
}
## Last result dictionary per mission id, as passed to Mission.finish().
var results := {}
## Story flags kept in the save (CB-002): e.g. "landed", "story_run_done".
var story := {}
## CB-003, all kept in the save: building id -> tier, rare resources and the chapter.
var buildings := {}
var echo_shards := 0
var water := 0
var propellant := 0
var chapter := 1
## Camera tier 1-4 (Mk I-IV), CB-001 §1. Mission sets it from Tuning on entering the tree.
var camera_tier := 1: set = _set_camera_tier
## Mining sites, CB-001 §5: id -> {"state": one of SITE_STATES, "explored": 0..1}.
var sites := {
	"plains_of_dust": {"state": "locked", "explored": 0.0},
	"ash_ridge": {"state": "locked", "explored": 0.0},
	"deep_canyon": {"state": "available", "explored": 0.0},
	"polar_rim": {"state": "locked", "explored": 0.0},
}


func _enter_tree() -> void:
	hull = Tuning.HULL_MAX
	demo_mode = has_arg("--demo") or has_arg("--present")  # the pitch is a demo


func flag(flag_name: String) -> bool:
	return flags.get(flag_name, false)


func unlock(mission_id: String) -> void:
	if mission_id not in unlocked_missions:
		unlocked_missions.append(mission_id)


## CB-003 state back to a new game (SaveGame.new_game).
func reset_base() -> void:
	buildings = {}
	echo_shards = 0
	water = 0
	propellant = 0
	chapter = 1


func reset() -> void:
	ore = 0
	hull = Tuning.HULL_MAX
	solkin_trust = 0
	results = {}


func site_state(site_id: String) -> String:
	return sites.get(site_id, {}).get("state", "locked")


func set_site_state(site_id: String, state: String) -> void:
	if state not in SITE_STATES or not sites.has(site_id):
		return
	sites[site_id]["state"] = state
	site_changed.emit(site_id)


func site_explored(site_id: String) -> float:
	return sites.get(site_id, {}).get("explored", 0.0)


func set_site_explored(site_id: String, fraction: float) -> void:
	if not sites.has(site_id):
		return
	sites[site_id]["explored"] = clampf(fraction, 0.0, 1.0)
	site_changed.emit(site_id)


func _set_camera_tier(v: int) -> void:
	v = clampi(v, 1, Tuning.CAMERA_TIERS.size())
	if v == camera_tier:
		return
	camera_tier = v
	camera_tier_changed.emit(v)


## True if `--name` or `--name=value` was passed after `--` on the command line.
func has_arg(arg_name: String) -> bool:
	for a in OS.get_cmdline_user_args():
		if a == arg_name or a.begins_with(arg_name + "="):
			return true
	return false


## Value of `--name=value` passed after `--`, or `default`.
func arg_value(arg_name: String, default := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(arg_name + "="):
			return a.substr(arg_name.length() + 1)
	return default


func _set_ore(v: int) -> void:
	ore = max(v, 0)
	ore_changed.emit(ore)


func _set_hull(v: int) -> void:
	hull = clampi(v, 0, Tuning.HULL_MAX)
	hull_changed.emit(hull)
