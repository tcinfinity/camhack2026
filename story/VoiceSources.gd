extends RefCounted
## Every voiced line of the game, read from where it is written, and the merge
## that turns it into audio/voice/manifest.json without losing recordings. Used
## by tools/voice_lines.gd and tests/test_voice.gd; load() it after the
## autoloads exist (LaunchTeach needs them). Owner: A.
##
## Roles: "control" (Houston, over the radio), "narrator" (cards, titles),
## "solkin" (the Martians).

const STRINGS := preload("res://autoload/Strings.gd")
const VOICE := preload("res://story/VoiceLines.gd")

## How to say a line when the written text trips the voice up (plain text).
const SPEAK := {
	"Rock ahead. Steer early with W A S D: your command takes a moment to arrive.":
		"Rock ahead. Steer early with W, A, S, D: your command takes a moment to arrive.",
	"Five…": "Five.",
	"Four…": "Four.",
}


## [{id, role, text, speak, shown?}], in the order they are listed.
static func collect() -> Array:
	var lines: Array = []
	var add := func(id: String, text: String, role: String, shown := "") -> void:
		text = text.strip_edges()
		if text == "":
			return
		var line := {"id": id, "role": role, "text": text, "speak": str(SPEAK.get(text, text))}
		if shown != "":
			line["shown"] = shown   # what is on screen while this is said
		lines.append(line)

	# Houston: radio lines (cutscene cues are radio ids) and the teach beats.
	var radio: Dictionary = _json("res://story/radio.json")
	for id: String in radio:
		add.call("radio:" + id, str(radio[id]["text"]), "control")
	var teach: GDScript = load("res://missions/launch/LaunchTeach.gd")
	for beat: Dictionary in teach.BEATS + teach.DEMO_BEATS:
		add.call("teach:" + str(beat["id"]), str(beat["text"]), "control")
	# Narrator: titles and story cards.
	add.call("title:tagline", STRINGS.TAGLINE, "narrator")
	add.call("title:intro", VOICE.INTRO_LINE, "narrator")
	var cards: Dictionary = _json("res://story/cards.json")
	for id: String in cards:
		var shown: Array = cards[id].get("lines", [])
		if cards[id].has("spoken"):
			add.call("card:%s:spoken" % id, str(cards[id]["spoken"]), "narrator",
					" ".join(PackedStringArray(shown)))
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
