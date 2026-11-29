class_name StoryText
extends RefCounted
## Words kept in story/<file>.json and every story/<file>/*.json, as
## {id: {"text": shown, "speak": said}} ("speak" only where the voice should say
## it differently). Ids are unique across a file and its folder. Owner: A.

static var _files := {}


## What is shown on screen; the id itself if the file does not have it.
static func text(file: String, id: String) -> String:
	return str(_entry(file, id).get("text", id))


## Every line of `file`, by id.
static func all(file: String) -> Dictionary:
	if not _files.has(file):
		_files[file] = read(paths(file))["entries"]
	return _files[file]


## <file>.json, then <file>/*.json by name.
static func paths(file: String, root := "res://story") -> Array:
	var out: Array = ["%s/%s.json" % [root, file]]
	var folder := "%s/%s" % [root, file]
	if DirAccess.dir_exists_absolute(folder):
		var names := Array(DirAccess.get_files_at(folder))
		names.sort()
		for f: String in names:
			if f.ends_with(".json"):
				out.append(folder + "/" + f)
	return out


## {"entries": {id: line}, "duplicates": [what was written twice]}; the first
## use of an id wins.
static func read(files: Array) -> Dictionary:
	var entries := {}
	var duplicates: Array = []
	for path: String in files:
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not parsed is Dictionary:
			push_error("StoryText: %s is not a JSON object" % path)
			continue
		for id: String in parsed:
			if entries.has(id):
				duplicates.append("%s: \"%s\" is already used" % [path, id])
			else:
				entries[id] = parsed[id]
	return {"entries": entries, "duplicates": duplicates}


static func _entry(file: String, id: String) -> Dictionary:
	var e: Variant = all(file).get(id, {})
	return e if e is Dictionary else {}
