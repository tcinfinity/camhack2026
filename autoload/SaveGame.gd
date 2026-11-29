extends Node
## Save slots as JSON in user://saves/slot_N.json (CB-002 §1.1). See docs/CONTRACTS.md §11.
## SLOTS of them; the game in play is saved to current_slot. The one save of
## before there were several is slot_1.json, so it is slot 1 as it lies.
## Owner: A. Stores the economy, loadout and owned craft, prospects, sites, story flags and
## GameState's lasting values. Autosave happens at the hub and after each run or
## dig (Main calls autosave()); while Main says the player is between missions
## (watch()), every change to the stores, loadout or base is saved too.
##
## Format: one JSON object with "version". An older one is brought up to date by
## migrate(); a broken or newer file is never loaded. Each save keeps the one
## before as slot_N.json.bak, which is used if the slot itself cannot be read.
## --demo, --mission and --step never touch the player's saves either.
##
## Tests, CI, --autoplay and --capture write to a separate folder per process
## (user://saves_test_<pid>/, removed on exit), so they never overwrite a player's
## save or each other's: every worktree on a machine shares user://.

signal saved(slot: int)

const VERSION := 4
## Command-line flags under which the player's saves are left alone.
const SCRATCH_ARGS: Array[String] = ["--demo", "--autoplay", "--capture", "--mission", "--step", "--present"]
const DIR := "user://saves"
const SCRATCH_PREFIX := "user://saves_test_"
const SLOTS := 5  # numbered 1..SLOTS
const AUTO_SLOT := 1  # where a game goes unless another slot was chosen

## The slot the game in play is saved to: the one it was started or loaded in.
var current_slot := AUTO_SLOT
## Seconds this game has been played, saved with it.
var play_s := 0.0
var dir := DIR
var _new_sites := {}  # GameState.sites as a new game starts
var _watching := false
var _dirty := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # cutscenes and teach beats are played time
	_new_sites = GameState.sites.duplicate(true)
	Economy.changed.connect(_on_changed)
	Loadout.changed.connect(_on_changed)
	Buildings.building_changed.connect(func(_id: String, _tier: int) -> void: _on_changed())
	if uses_scratch(DisplayServer.get_name() == "headless", OS.get_cmdline_user_args()):
		dir = SCRATCH_PREFIX + str(OS.get_process_id())
		_remove_scratch()  # left by a killed process that had this id


func _process(delta: float) -> void:
	play_s += delta  # New game and Load set it, so time on the splash is not kept


static func uses_scratch(headless: bool, args: PackedStringArray) -> bool:
	return headless or Array(args).any(func(a: String) -> bool: return a.get_slice("=", 0) in SCRATCH_ARGS)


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


## True if there is any saved game file, readable or not.
func has_slot(slot: int) -> bool:
	return FileAccess.file_exists(path(slot)) or FileAccess.file_exists(path(slot) + ".bak")


## "empty" | "ok" | "backup" (the slot is unreadable, the save before it is good)
## | "damaged" | "newer" (written by a later version of the game).
func status(slot: int) -> String:
	return _read(slot)["status"]


## {"saved_at": unix time, "economy", "story", "chapter", "play_s" (0 for a save
## from before it was kept), "sites_explored", "distance_m"} for the splash, or {}
## if nothing can be loaded.
func slot_info(slot: int) -> Dictionary:
	var d: Dictionary = _read(slot)["data"]
	if d.is_empty():
		return {}
	var story: Dictionary = d.get("story", {})
	var explored: Array = (d.get("sites", {}) as Dictionary).values().filter(
			func(site: Dictionary) -> bool: return str(site.get("state", "")) in ["explored", "depleted"])
	return {"saved_at": float(d.get("saved_at", 0.0)), "economy": d.get("economy", {}), "story": story,
			"chapter": int(d.get("chapter", 1)), "play_s": float(d.get("play_s", 0.0)),
			"sites_explored": explored.size(), "distance_m": float(story.get("distance_m", 0.0))}


## The slot saved last among those that load, or 0.
func latest_slot() -> int:
	var latest := 0
	var at := -1.0
	for slot in range(1, SLOTS + 1):
		var info := slot_info(slot)
		if not info.is_empty() and info["saved_at"] > at:
			latest = slot
			at = info["saved_at"]
	return latest


## The lowest slot with no file in it, or 0 if all are used.
func first_empty_slot() -> int:
	for slot in range(1, SLOTS + 1):
		if not has_slot(slot):
			return slot
	return 0


## The slot's save, its backup and any file set aside from it.
func delete_slot(slot: int) -> void:
	for suffix: String in ["", ".bak", ".tmp", ".unreadable"]:
		if FileAccess.file_exists(path(slot) + suffix):
			DirAccess.remove_absolute(path(slot) + suffix)


func snapshot() -> Dictionary:
	return {
		"version": VERSION,
		"saved_at": Time.get_unix_time_from_system(),
		"play_s": play_s,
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


## A save of any earlier version as this version's dictionary.
static func migrate(old: Dictionary) -> Dictionary:
	var d := old.duplicate(true)
	for from: int in range(int(d.get("version", 1)), VERSION):
		match from:
			1:  # CB-002: the story, trust and what is owned
				d.merge({"story": {}, "solkin_trust": 0, "garage": {}})
			2:  # CB-003: the base and the chapter
				d.merge({"buildings": {}, "echo_shards": 0, "water": 0, "propellant": 0, "chapter": 1})
			3:  # shipments and the garage joined without a version of their own
				d.merge({"shipments": {}, "garage": {}})
	d["version"] = VERSION
	return d


func restore(save_data: Dictionary) -> void:
	var d := migrate(save_data)
	play_s = float(d.get("play_s", 0.0))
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
	GameState.reset_base()
	var buildings: Dictionary = d.get("buildings", {})
	for id: String in buildings:
		GameState.buildings[id] = int(buildings[id])
	GameState.echo_shards = int(d.get("echo_shards", 0))
	GameState.water = int(d.get("water", 0))
	GameState.propellant = int(d.get("propellant", 0))
	GameState.chapter = int(d.get("chapter", 1))
	Shipments.from_dict(d.get("shipments", {}))
	Buildings.finish_pending()  # saved while builds took a run


## A fresh game: empty inventory, the free loadout, no prospects or story.
func new_game() -> void:
	play_s = 0.0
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
## The save it replaces becomes the backup; an unreadable one is set aside
## instead, so it never overwrites a good backup.
func save(slot: int) -> bool:
	DirAccess.make_dir_recursive_absolute(dir)
	var tmp := path(slot) + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("SaveGame: cannot write %s" % tmp)
		return false
	f.store_string(JSON.stringify(snapshot(), "\t", false))  # keys in order: builds finish in it
	f.close()
	match _inspect(path(slot))["status"]:
		"ok":
			DirAccess.copy_absolute(path(slot), path(slot) + ".bak")
		"damaged", "newer":
			DirAccess.rename_absolute(path(slot), path(slot) + ".unreadable")
	if DirAccess.rename_absolute(tmp, path(slot)) != OK:
		push_warning("SaveGame: cannot replace %s" % path(slot))
		return false
	saved.emit(slot)
	return true


func autosave() -> bool:
	return save(current_slot)


## True at the hub and the loadout, false in a mission (Main). Going false saves,
## which catches what no signal reports.
func watch(on: bool) -> void:
	var leaving := _watching and not on
	_watching = on
	if leaving:
		_dirty = false
		autosave()


## Stops saving changes, without the save that watch(false) makes: for leaving the
## game part-way, when the caller has saved what is to be kept.
func stop_watching() -> void:
	_watching = false
	_dirty = false


## Several changes in one frame (build: pay, then queue) are one save, made once
## they are all done.
func _on_changed() -> void:
	if _watching and not _dirty:
		_dirty = true
		_save_changes.call_deferred()


func _save_changes() -> void:
	if _dirty:
		_dirty = false
		autosave()


func load_slot(slot: int) -> bool:
	var found := _read(slot)
	if found["data"].is_empty():
		if found["status"] != "empty":
			push_warning("SaveGame: %s is %s" % [path(slot), found["status"]])
		return false
	restore(found["data"])
	current_slot = slot
	return true


## {"status": see status(), "data": the save to load, {} if none}
func _read(slot: int) -> Dictionary:
	var main := _inspect(path(slot))
	if main["status"] in ["ok", "newer"]:
		return main
	var backup := _inspect(path(slot) + ".bak")
	if backup["status"] == "ok":
		return {"status": "backup", "data": backup["data"]}
	return main


func _inspect(file: String) -> Dictionary:
	if not FileAccess.file_exists(file):
		return {"status": "empty", "data": {}}
	# JSON.new().parse reports a broken file by return code; parse_string would
	# print an engine ERROR.
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(file)) != OK or not json.data is Dictionary:
		return {"status": "damaged", "data": {}}
	var d: Dictionary = json.data
	if _num(d.get("version", 1)) and int(d.get("version", 1)) > VERSION:
		return {"status": "newer", "data": {}}
	if not _sound(d):
		return {"status": "damaged", "data": {}}
	return {"status": "ok", "data": d}


## True if every part restore() and the game read has the type they expect, so
## a damaged file is refused whole rather than half restored.
static func _sound(d: Dictionary) -> bool:
	if not d.get("economy") is Dictionary:
		return false
	for key: String in ["version", "saved_at", "play_s", "camera_tier", "solkin_trust", "echo_shards", "water",
			"propellant", "chapter"]:
		if not _num(d.get(key, 0)):
			return false
	for key: String in ["loadout", "garage", "prospects", "sites", "story", "buildings", "shipments"]:
		if not d.get(key, {}) is Dictionary:
			return false
	var loadout: Dictionary = d.get("loadout", {})
	var garage: Dictionary = d.get("garage", {})
	var story: Dictionary = d.get("story", {})
	return _counts(d["economy"]) and _counts(d.get("buildings", {})) and _strings(d.get("unlocked_missions", [])) \
			and loadout.get("chassis", "") is String and _strings(loadout.get("modules", [])) \
			and _counts(loadout.get("consumables", {})) and _strings(garage.get("chassis", [])) \
			and _strings(garage.get("modules", [])) and _counts(garage.get("consumables", {})) \
			and _records(d.get("sites", {}), [], ["explored"]) \
			and _records(d.get("prospects", {}), ["found"], ["progress_m", "target_m"]) \
			and _counts({"distance_m": story.get("distance_m", 0), "spent": story.get("spent", 0),
					"earth_missiles": story.get("earth_missiles", 0)}) \
			and _strings(story.get("deposits", [])) and _strings(story.get("buildings_finished", [])) \
			and story.get("digs", {}) is Dictionary and story.get("building_pending", {}) is Dictionary \
			and _records(story.get("building_pending", {}), [], ["tier", "runs_left"]) \
			and _shipments(d.get("shipments", {}).get("in_transit", []))


static func _num(v: Variant) -> bool:
	return v is float or v is int


static func _counts(v: Variant) -> bool:
	return v is Dictionary and v.values().all(_num)


static func _strings(v: Variant) -> bool:
	return v is Array and v.all(func(s: Variant) -> bool: return s is String)


## {id: {…}}: every entry has the `needed` keys and the given numbers.
static func _records(table: Dictionary, needed: Array, numbers: Array) -> bool:
	return table.values().all(func(r: Variant) -> bool:
		return r is Dictionary and needed.all(func(k: String) -> bool: return r.has(k)) \
				and numbers.all(func(k: String) -> bool: return _num(r.get(k))))


static func _shipments(list: Variant) -> bool:
	return list is Array and list.all(func(s: Variant) -> bool:
		return s is Dictionary and s.get("recipe") is String and s.get("doomed") is bool \
				and ["id", "batches", "done"].all(func(k: String) -> bool: return _num(s.get(k))) \
				and s.get("runs") is Array and s["runs"].size() == 3 and s["runs"].all(_num))
