extends RefCounted
## Every voiced line of the game, read from where it is written, and the merge
## that turns it into audio/voice/manifest.json without losing recordings. Used
## by tools/voice_lines.gd and tests/test_voice.gd. The words themselves are
## written in story/ and levels/ (story/README.md). Owner: A.
##
## Roles: "control" (Houston, over the radio), "narrator" (cards, titles),
## "solkin" (the Martians).

const VOICE := preload("res://story/VoiceLines.gd")
## The ids of story/titles.json that are played; the rest is on screen only.
const SPOKEN_TITLES := ["tagline", "intro"]

## [{id, role, text, speak, shown?}], in the order they are listed. "speak" is
## the written "speak" beside a line, else its text.
static func collect() -> Array:
	var lines: Array = []
	var add := func(id: String, text: String, role: String, speak := "", shown := "") -> void:
		text = text.strip_edges()
		if text == "":
			return
		var line := {"id": id, "role": role, "text": text, "speak": text if speak == "" else speak}
		if shown != "":
			line["shown"] = shown   # what is on screen while this is said
		lines.append(line)

	# Houston: radio lines (cutscene cues are radio ids) and the teach beats.
	var radio: Dictionary = StoryText.all("radio")
	for id: String in radio:
		add.call("radio:" + id, str(radio[id]["text"]), "control", str(radio[id].get("speak", "")))
	var teach: Dictionary = StoryText.all("teach")
	for id: String in teach:
		add.call("teach:" + id, str(teach[id]["text"]), "control", str(teach[id].get("speak", "")))
	# Narrator: titles and story cards.
	var titles: Dictionary = _json("res://story/titles.json")
	for id: String in SPOKEN_TITLES:
		add.call("title:" + id, str(titles[id]["text"]), "narrator", str(titles[id].get("speak", "")))
	var cards: Dictionary = _json("res://story/cards.json")
	for id: String in cards:
		var shown: Array = cards[id].get("lines", [])
		if cards[id].has("spoken"):
			add.call("card:%s:spoken" % id, str(cards[id]["spoken"]), "narrator",
					"", " ".join(PackedStringArray(shown)))
			continue
		for i in shown.size():
			add.call("card:%s:%d" % [id, i], str(shown[i]), "narrator")
	# Solkin: encounter messages in the authored levels.
	for f in DirAccess.get_files_at("res://levels"):
		if not f.ends_with(".json"):
			continue
		var level: Variant = _json("res://levels/" + f)
		if level is Dictionary:
			for e: Variant in level.get("events", []):
				if e is Dictionary and e.get("type", "") == "solkin":
					add.call(VOICE.solkin_id(str(level.get("name", "")), float(e.get("at", 0.0))),
							str(e.get("message", "")), "solkin")
	return lines


## "file line N: why" for each JSON file holding lines that does not parse, and
## each id written twice. With no `paths`, all of them. tools/voice_lines.gd stops on any.
static func problems(paths: Array = []) -> Array:
	var everything := paths.is_empty()
	if everything:
		paths = StoryText.paths("radio") + StoryText.paths("teach") \
				+ ["res://story/titles.json", "res://story/cards.json"]
		for f in DirAccess.get_files_at("res://levels"):
			if f.ends_with(".json"):
				paths.append("res://levels/" + f)
	var out: Array = []
	for path: String in paths:
		var json := JSON.new()
		if json.parse(FileAccess.get_file_as_string(path)) != OK:
			out.append("%s line %d: %s" % [path, json.get_error_line() + 1, json.get_error_message()])
	if everything and out.is_empty():
		for file: String in ["radio", "teach"]:
			out.append_array(StoryText.read(StoryText.paths(file))["duplicates"])
	return out


## The new manifest: `lines` (from collect()) with the recording each one already
## has in `old`: its own (by id), else one of the same words (a renamed line, or
## the old manifest that had no ids). {file, hash (of the words recorded, "" =
## none), voiced_by (set by voice_synth.py)}
static func merge(lines: Array, old: Array) -> Array:
	var by_id := {}
	var by_hash := {}
	for entry: Dictionary in old:
		var e := entry.duplicate()
		if not e.has("hash"):  # the old manifest: every entry was its own recording
			e["hash"] = VOICE.text_hash(str(e.get("speak", "")))
		if e.has("id"):
			by_id[e["id"]] = e
		if str(e["hash"]) != "":
			by_hash[e["hash"]] = e
	var out: Array = []
	for line: Dictionary in lines:
		var entry := line.duplicate()
		var had: Dictionary = by_id.get(line["id"], by_hash.get(VOICE.text_hash(line["speak"]), {}))
		entry["file"] = str(had.get("file", str(line["id"]).replace(":", "_") + ".mp3"))
		entry["hash"] = str(had.get("hash", ""))
		if had.has("voiced_by"):
			entry["voiced_by"] = had["voiced_by"]
		out.append(entry)
	return out


static func _json(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path))
