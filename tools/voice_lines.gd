extends SceneTree
## Lists every voiced line of the game into audio/voice/manifest.json, for
## tools/voice_synth.py to record. Run after changing any dialogue text:
##   tools/godot.sh --headless --path . -s tools/voice_lines.gd
##   python tools/voice_synth.py      (needs internet and `pip install edge-tts`)
##   tools/godot.sh --headless --path . --import
## Clips are found by text (VoiceLines.path), so a line whose text changes is
## silent until it is recorded again; tests/test_voice.gd catches that.
##
## Roles: "control" (Houston, over the radio), "narrator" (cards, titles),
## "solkin" (the Martians).

const OUT := "res://audio/voice/manifest.json"
const STRINGS := preload("res://autoload/Strings.gd")
const VOICE := preload("res://story/VoiceLines.gd")

## How to say a line when the written text trips the voice up (plain text).
const SPEAK := {
	"Rock ahead. Steer early with W A S D: your command takes a moment to arrive.":
		"Rock ahead. Steer early with W, A, S, D: your command takes a moment to arrive.",
	"Five…": "Five.",
	"Four…": "Four.",
}


func _initialize() -> void:
	# autoloads (which LaunchTeach uses) exist from the first frame
	await process_frame
	var teach: GDScript = load("res://missions/launch/LaunchTeach.gd")
	var lines: Array[Dictionary] = []
	var seen := {}
	var add := func(text: String, role: String, shown := "") -> void:
		text = text.strip_edges()
		if text == "" or seen.has(text):
			return
		seen[text] = true
		var line := {"file": VOICE.path(text).get_file(), "role": role, "text": text,
				"speak": str(SPEAK.get(text, text))}
		if shown != "":
			line["shown"] = shown   # what is on screen while this is said
		lines.append(line)

	# Houston: radio lines and the tutorial's teach beats.
	var radio: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://story/radio.json"))
	for id: String in radio:
		add.call(str(radio[id]["text"]), "control")
	for beat: Dictionary in teach.BEATS + teach.DEMO_BEATS:
		add.call(str(beat["text"]), "control")
	# Narrator: titles and story cards.
	add.call(STRINGS.TAGLINE, "narrator")
	add.call(VOICE.INTRO_LINE, "narrator")
	var cards: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://story/cards.json"))
	for id: String in cards:
		var shown: Array = cards[id].get("lines", [])
		if cards[id].has("spoken"):
			add.call(str(cards[id]["spoken"]), "narrator", " ".join(PackedStringArray(shown)))
			continue
		for l: Variant in shown:
			add.call(str(l), "narrator")
	# Solkin: encounter messages in the authored levels.
	for f in DirAccess.get_files_at("res://levels"):
		if not f.ends_with(".json"):
			continue
		var level: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://levels/" + f))
		if level is Dictionary:
			for e: Variant in level.get("events", []):
				if e is Dictionary and e.get("type", "") == "solkin":
					add.call(str(e.get("message", "")), "solkin")

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT.get_base_dir()))
	var fa := FileAccess.open(OUT, FileAccess.WRITE)
	fa.store_string(JSON.stringify(lines, "\t") + "\n")
	fa.close()
	print("voice_lines: %d lines -> %s" % [lines.size(), OUT])
	quit()

