extends Node
## Save slots as JSON in user://saves/slot_N.json (CB-002 §1.1). See docs/CONTRACTS.md §11.
## Owner: A. Stores the economy, loadout and owned craft, prospects, sites, story flags and
## GameState's lasting values. Autosave happens at the hub and after each run or
## dig (Main calls autosave()).
##
## Tests, CI, --autoplay and --capture write to a separate folder per process
## (user://saves_test_<pid>/, removed on exit), so they never overwrite a player's
## save or each other's: every worktree on a machine shares user://.

signal saved(slot: int)

const VERSION := 3
const DIR := "user://saves"
const SCRATCH_PREFIX := "user://saves_test_"
const AUTO_SLOT := 1  # one autosave slot for now

var dir := DIR
var _new_sites := {}  # GameState.sites as a new game starts


func _ready() -> void:
	_new_sites = GameState.sites.duplicate(true)
	if DisplayServer.get_name() == "headless" or GameState.has_arg("--autoplay") or GameState.has_arg("--capture"):
		dir = SCRATCH_PREFIX + str(OS.get_process_id())
		_remove_scratch()  # left by a killed process that had this id


func _exit_tree() -> void:
	_remove_scratch()


## Deletes this process's scratch folder. Never touches the player's saves.
func _remove_scratch() -> void:
	if not dir.begins_with(SCRATCH_PREFIX) or not DirAccess.dir_exists_absolute(dir):
		return
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)


func path(slot: int) -> String:
	return "%s/slot_%d.json" % [dir, slot]


func has_slot(slot: int) -> bool:
	return FileAccess.file_exists(path(slot))


## {"saved_at": unix time, "data": snapshot} summary for the splash, or {}.
func slot_info(slot: int) -> Dictionary:
	var d := _read(slot)
	if d.is_empty():
		return {}
	return {"saved_at": float(d.get("saved_at", 0.0)), "economy": d.get("economy", {}), "story": d.get("story", {})}


func snapshot() -> Dictionary:
	return {
		"version": VERSION,
		"saved_at": Time.get_unix_time_from_system(),
		"economy": Economy.to_dict(),
		"loadout": Loadout.to_dict(),
		"garage": Loadout.garage_dict(),
		"prospects": SiteRegistry.to_dict(),
		"sites": GameState.sites.duplicate(true),
		"camera_tier": GameState.camera_tier,
		"unlocked_missions": GameState.unlocked_missions.duplicate(),
		"solkin_trust": GameState.solkin_trust,
		"story": GameState.story.duplicate(true),
		"buildings": GameState.buildings.duplicate(),
		"echo_shards": GameState.echo_shards,
		"water": GameState.water,
		"propellant": GameState.propellant,
		"chapter": GameState.chapter,
		"shipments": Shipments.to_dict(),
	}


func restore(d: Dictionary) -> void:
	Economy.from_dict(d.get("economy", {}))
	Loadout.from_dict(d.get("loadout", {}))
	Loadout.restore_garage(d.get("garage", {}))
	SiteRegistry.from_dict(d.get("prospects", {}))
	GameState.sites = _new_sites.duplicate(true)
	var sites: Dictionary = d.get("sites", {})
	for id: String in sites:
		if GameState.sites.has(id):
			GameState.sites[id] = (sites[id] as Dictionary).duplicate()
	GameState.camera_tier = int(d.get("camera_tier", 1))
	GameState.unlocked_missions.assign(d.get("unlocked_missions", ["launch"]))
	GameState.solkin_trust = int(d.get("solkin_trust", 0))
	GameState.story = (d.get("story", {}) as Dictionary).duplicate(true)
	# CB-003 (version 3); older saves take the new-game values.
	GameState.reset_base()
	var buildings: Dictionary = d.get("buildings", {})
	for id: String in buildings:
		GameState.buildings[id] = int(buildings[id])
	GameState.echo_shards = int(d.get("echo_shards", 0))
	GameState.water = int(d.get("water", 0))
	GameState.propellant = int(d.get("propellant", 0))
	GameState.chapter = int(d.get("chapter", 1))
	Shipments.from_dict(d.get("shipments", {}))


## A fresh game: empty inventory, the free loadout, no prospects or story.
func new_game() -> void:
	Economy.reset()
	Loadout.from_dict({})
	Loadout.restore_garage({})
	SiteRegistry.from_dict({})
	GameState.sites = _new_sites.duplicate(true)
	GameState.unlocked_missions.assign(["launch"])
	GameState.story = {}
	GameState.reset_base()
	Shipments.from_dict({})
	GameState.camera_tier = 1
	GameState.reset()


## Saves to a temporary file first, so a crash cannot leave a half-written slot.
func save(slot: int) -> bool:
	DirAccess.make_dir_recursive_absolute(dir)
	var tmp := path(slot) + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("SaveGame: cannot write %s" % tmp)
		return false
	f.store_string(JSON.stringify(snapshot(), "\t"))
	f.close()
	if DirAccess.rename_absolute(tmp, path(slot)) != OK:
		push_warning("SaveGame: cannot replace %s" % path(slot))
		return false
	saved.emit(slot)
	return true


func autosave() -> bool:
	return save(AUTO_SLOT)


func load_slot(slot: int) -> bool:
	var d := _read(slot)
	if d.is_empty():
		return false
	restore(d)
	return true


func _read(slot: int) -> Dictionary:
	if not has_slot(slot):
		return {}
	# JSON.new().parse reports a broken file by return code; parse_string would
	# print an engine ERROR.
	var json := JSON.new()
	var parsed: Variant = json.data if json.parse(FileAccess.get_file_as_string(path(slot))) == OK else null
	if not parsed is Dictionary:
		push_warning("SaveGame: %s is not a save file" % path(slot))
		return {}
	return parsed
