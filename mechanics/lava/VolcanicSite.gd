class_name VolcanicSite
extends RefCounted
## Which surface runs are volcanic, and their road pool
## (levels/sites/cinder_fields/).

const DIR := "res://levels/sites/cinder_fields/"


static func uses(site_id: String) -> bool:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "site.json"))
	return site_id in data["run_sites"]


## {chunks: {id: def}, tiers: [[ids], ...]}: the format of levels/run_chunks.json.
static func chunks() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(DIR + "chunks.json"))
