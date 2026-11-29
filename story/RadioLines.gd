class_name RadioLines
extends RefCounted
## The radio lines of story/radio.json and story/radio/*.json (StoryText):
## {line_id: {"text": String, "audio": String}}. Owner: A.

const PATH := "res://story/radio.json"


## The subtitle for a line id; the id itself if it is not in the file.
static func text(line_id: String) -> String:
	return str(_entry(line_id).get("text", line_id))


## res:// path of the recorded line, or "" when there is none yet.
static func audio(line_id: String) -> String:
	return str(_entry(line_id).get("audio", ""))


static func _entry(line_id: String) -> Dictionary:
	var e: Variant = StoryText.all("radio").get(line_id, {})
	return e if e is Dictionary else {}
