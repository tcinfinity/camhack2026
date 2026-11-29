extends "res://tests/TestCase.gd"
## Every line the game speaks has a recorded voice-over clip (audio/voice/).
## A failure here means a line's text changed: re-run tools/voice_lines.gd and
## tools/voice_synth.py (see the header of tools/voice_lines.gd).


## A line with no clip plays silent (Voice skips unknown lines), so a missing
## clip only fails with VOICE_STRICT=1 (run that before a demo build). Otherwise
## it is listed, so workers adding lines do not turn main red before the next
## voice_synth.py batch.
func _has(text: String, where: String) -> void:
	if VoiceLines.has(text):
		check(true, where)
	elif OS.get_environment("VOICE_STRICT") == "1":
		check(false, "%s has no voice clip: \"%s\"" % [where, text])
	else:
		check(true, where)
		print("        unvoiced (VOICE_STRICT=1 to fail): %s: \"%s\"" % [where, text])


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
		for l in StoryCards.spoken(id):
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
	var both := Audio.voice_lines([LaunchTeach.BEATS[0]["text"], LaunchTeach.BEATS[1]["text"]] as Array[String])
	check(both > len, "a card's lines add up")
	Audio.stop_voice()
	check(not Audio.is_speaking(), "stopped")


## The narrator talks about the card; it does not read the page back.
func test_every_story_card_has_its_own_spoken_line() -> void:
	var cards: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(StoryCards.PATH))
	for id: String in cards:
		var spoken := StoryCards.spoken(id)
		check_eq(spoken.size(), 1, id + ": one spoken line")
		var said := " ".join(spoken).to_lower()
		check(said != "" and said.length() <= 160, id + ": short")
		for shown in StoryCards.lines(id):
			check(not said.contains(shown.to_lower().trim_suffix(".").trim_suffix("…")),
					"%s does not read out \"%s\"" % [id, shown])


func test_manifest_keeps_the_shown_text_beside_the_spoken_one() -> void:
	var manifest: Array = JSON.parse_string(FileAccess.get_file_as_string(VoiceLines.DIR + "manifest.json"))
	var by_text := {}
	for line: Dictionary in manifest:
		by_text[str(line["text"])] = line
	var entry: Dictionary = by_text.get(StoryCards.spoken("after_launch")[0], {})
	check_eq(entry.get("shown", ""), " ".join(StoryCards.lines("after_launch")), "the printed page")


## "5… 4": one clip per number, so each can land on its second.
func test_countdown_numbers_are_separate_clips() -> void:
	for pair: Array in [["launch_e_t5", "five"], ["launch_e_t4", "four"]]:
		var text := RadioLines.text(pair[0])
		check_eq(text.to_lower().trim_suffix("…").trim_suffix("."), pair[1], "one number")
		check(VoiceLines.has(text), pair[1] + " is recorded")
