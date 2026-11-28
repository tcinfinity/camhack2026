class_name RadioLines
extends RefCounted
## Reads story/radio.json once: {line_id: {"text": String, "audio": String}}. Owner: A.

const PATH := "res://story/radio.json"
static var _lines := {}
static var _loaded := false


## The subtitle for a line id; the id itself if it is not in the file.
static func text(line_id: String) -> String:
	return str(_entry(line_id).get("text", line_id))


## res:// path of the recorded line, or "" when there is none yet.
static func audio(line_id: String) -> String:
	return str(_entry(line_id).get("audio", ""))


static func _entry(line_id: String) -> Dictionary:
	if not _loaded:
		_loaded = true
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if parsed is Dictionary:
			_lines = parsed
		else:
			push_error("RadioLines: %s is not a JSON object" % PATH)
	var e: Variant = _lines.get(line_id, {})
	return e if e is Dictionary else {}
