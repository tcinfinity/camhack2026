extends "res://tests/TestCase.gd"
## Every line the game speaks has a recorded voice-over clip (audio/voice/).
## A failure here means a line's text changed: re-run tools/voice_lines.gd and
## tools/voice_synth.py (see the header of tools/voice_lines.gd).


## Clip files still to be recorded (one name per line). Recording sends the text
## to an online voice service, so it is a deliberate step: tools/voice_synth.py.
const PENDING := "res://audio/voice/pending.txt"


func _has(text: String, where: String) -> void:
	var waiting := FileAccess.get_file_as_string(PENDING).split("\n", false)
	check(VoiceLines.has(text) or VoiceLines.path(text).get_file() in waiting,
		"%s has no voice clip: \"%s\"" % [where, text])


func test_pending_lines_really_have_no_clip() -> void:
	for f in FileAccess.get_file_as_string(PENDING).split("\n", false):
		check(not ResourceLoader.exists(VoiceLines.DIR + f), "recorded, take it off pending.txt: " + f)


func test_radio_lines_are_voiced() -> void:
	var radio: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RadioLines.PATH))
	for id: String in radio:
		_has(RadioLines.text(id), "radio line " + id)


func test_teach_beats_are_voiced() -> void:
	for beat: Dictionary in LaunchTeach.BEATS + LaunchTeach.DEMO_BEATS:
		_has(str(beat["text"]), "teach beat " + str(beat["element"]))


func test_story_cards_and_titles_are_voiced() -> void:
	var cards: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(StoryCards.PATH))
	for id: String in cards:
		for l in StoryCards.lines(id):
			_has(l, "card " + id)
	_has(Strings.TAGLINE, "tagline")
	_has(VoiceLines.INTRO_LINE, "intro")


func test_solkin_messages_are_voiced() -> void:
	var level: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://levels/run_01.json"))
	var n := 0
	for e: Dictionary in level["events"]:
		if e["type"] == "solkin":
			_has(str(e["message"]), "solkin message")
			n += 1
	check(n >= 1, "run_01 has a Solkin encounter")


func test_manifest_matches_the_clips_on_disk() -> void:
	var manifest: Array = JSON.parse_string(FileAccess.get_file_as_string(VoiceLines.DIR + "manifest.json"))
	var listed := {}
	for line: Dictionary in manifest:
		listed[str(line["file"])] = true
		check_eq(VoiceLines.path(str(line["text"])).get_file(), str(line["file"]), "file named by its text")
		check(["control", "narrator", "solkin"].has(line["role"]), "known role " + str(line["role"]))
	for f in DirAccess.get_files_at(VoiceLines.DIR):
		if f.ends_with(".mp3") or f.ends_with(".wav"):
			check(listed.has(f), "stale clip not in the manifest: " + f)


func test_voice_reports_clip_length_and_skips_unknown_lines() -> void:
	var len := Audio.voice("Hold to throttle up. Let go in the green.")
	check(len > 1.0 and len < 6.0, "a real clip has a length (%.2f s)" % len)
	check_eq(Audio.voice("no such line"), 0.0, "an unrecorded line is silent")
	var both := Audio.voice_lines(StoryCards.lines("end"))
	check(both > len, "a card's lines add up")
	Audio.stop_voice()
	check(not Audio.is_speaking(), "stopped")
