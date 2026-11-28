extends Node
## Cross-mission state. See docs/CONTRACTS.md.

signal ore_changed(ore: int)
signal hull_changed(hull: int)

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
}
## Last result dictionary per mission id, as passed to Mission.finish().
var results := {}


func _enter_tree() -> void:
	hull = Tuning.HULL_MAX
	demo_mode = has_arg("--demo")


func flag(flag_name: String) -> bool:
	return flags.get(flag_name, false)


func unlock(mission_id: String) -> void:
	if mission_id not in unlocked_missions:
		unlocked_missions.append(mission_id)


func reset() -> void:
	ore = 0
	hull = Tuning.HULL_MAX
	solkin_trust = 0
	results = {}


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
