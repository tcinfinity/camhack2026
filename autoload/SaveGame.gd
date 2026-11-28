extends Node
## Save slots as JSON in user://saves/slot_N.json (CB-002 §1.1). See docs/CONTRACTS.md §11.
## Owner: A. STUB: collects and restores the contract autoloads; A adds story flags,
## upgrades and autosave points.

const DIR := "user://saves"


func path(slot: int) -> String:
	return "%s/slot_%d.json" % [DIR, slot]


func has_slot(slot: int) -> bool:
	return FileAccess.file_exists(path(slot))


func snapshot() -> Dictionary:
	return {
		"version": 1,
		"economy": Economy.to_dict(),
		"loadout": Loadout.to_dict(),
		"prospects": SiteRegistry.to_dict(),
		"sites": GameState.sites.duplicate(true),
		"camera_tier": GameState.camera_tier,
		"unlocked_missions": GameState.unlocked_missions.duplicate(),
	}


func restore(d: Dictionary) -> void:
	Economy.from_dict(d.get("economy", {}))
	Loadout.from_dict(d.get("loadout", {}))
	SiteRegistry.from_dict(d.get("prospects", {}))
	var sites: Dictionary = d.get("sites", {})
	for id: String in sites:
		if GameState.sites.has(id):
			GameState.sites[id] = (sites[id] as Dictionary).duplicate()


func save(slot: int) -> bool:
	DirAccess.make_dir_recursive_absolute(DIR)
	var f := FileAccess.open(path(slot), FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(snapshot(), "\t"))
	return true


func load_slot(slot: int) -> bool:
	if not has_slot(slot):
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path(slot)))
	if not parsed is Dictionary:
		return false
	restore(parsed)
	return true
