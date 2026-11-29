class_name StoryText
extends RefCounted
## Words kept in story/<file>.json as {id: {"text": shown, "speak": said}}
## ("speak" only where the voice should say it differently). Owner: A.

static var _files := {}


## What is shown on screen; the id itself if the file does not have it.
static func text(file: String, id: String) -> String:
	return str(_entry(file, id).get("text", id))


static func _entry(file: String, id: String) -> Dictionary:
	if not _files.has(file):
		var path := "res://story/%s.json" % file
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not parsed is Dictionary:
			push_error("StoryText: %s is not a JSON object" % path)
			parsed = {}
		_files[file] = parsed
	var e: Variant = _files[file].get(id, {})
	return e if e is Dictionary else {}
