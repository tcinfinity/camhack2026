class_name VoiceLines
extends RefCounted
## Where the recorded voice-over of a line lives. Each line has a stable id, and
## audio/voice/manifest.json maps it to a clip, with the hash of the words that
## were recorded. A line whose text changes keeps playing its old clip (stale
## beats silent) until tools/voice.sh records it again.
##
## Ids: "radio:<radio.json id>" (cutscene cues too), "teach:<beat id>",
## "card:<card id>:spoken" or "card:<card id>:<line index>", "title:tagline",
## "title:intro", "solkin:<level name>:<metres>".

const DIR := "res://audio/voice/"
const MANIFEST := DIR + "manifest.json"
## The intro title card's line (scenes/Intro.gd).
const INTRO_LINE := "Earth sends. Mars answers. Late."

static var _by_id := {}
static var _by_text := {}
static var _loaded := false


## res:// path of the clip for a line, by id first, else by its words; "" if none.
static func clip(text: String, id := "") -> String:
	_load()
	for entry: Dictionary in [_by_id.get(id, {}), _by_text.get(text.strip_edges(), {})]:
		var path := DIR + str(entry.get("file", ""))
		if entry.has("file") and ResourceLoader.exists(path):
			return path
	return ""


static func has(text: String, id := "") -> bool:
	return clip(text, id) != ""


## "ok", "stale" (recorded from other words) or "missing" for a manifest entry,
## given what the line should say now.
static func status(entry: Dictionary, speak: String) -> String:
	if entry.is_empty() or not ResourceLoader.exists(DIR + str(entry.get("file", ""))):
		return "missing"
	return "ok" if str(entry.get("hash", "")) == text_hash(speak) else "stale"


## tools/voice_synth.py computes the same.
static func text_hash(speak: String) -> String:
	return speak.strip_edges().sha256_text().left(12)


static func solkin_id(level_name: String, at: float) -> String:
	return "solkin:%s:%d" % [level_name.to_lower().replace(" ", "_"), int(at)]


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	if not parsed is Array:
		push_error("VoiceLines: %s is not a JSON array" % MANIFEST)
		return
	for entry: Dictionary in parsed:
		_by_id[str(entry.get("id", ""))] = entry
		_by_text[str(entry.get("text", ""))] = entry
