extends "res://tests/TestCase.gd"
## Voice-over clips (audio/voice/), keyed by a stable line id in manifest.json.
## After adding or changing dialogue, run tools/voice.sh.


## A line with no clip plays silent and a changed one plays its old recording, so
## either only fails with VOICE_STRICT=1 (run that before a demo build). Otherwise
## it is listed, so workers adding lines do not turn main red before the next
## voice_synth.py batch.
func _soft(ok: bool, what: String) -> void:
	if ok or OS.get_environment("VOICE_STRICT") != "1":
		check(true, what)
		if not ok:
			print("        voice (VOICE_STRICT=1 to fail): " + what)
	else:
		check(false, what)


func _manifest() -> Array:
	return JSON.parse_string(FileAccess.get_file_as_string(VoiceLines.DIR + "manifest.json"))


func test_every_manifest_entry_has_its_own_id() -> void:
	var seen := {}
	for line: Dictionary in _manifest():
		var id := str(line.get("id", ""))
		check(id != "" and not seen.has(id), "unique id: " + id)
		seen[id] = true
		check(["control", "narrator", "solkin"].has(line["role"]), "known role " + str(line["role"]))


## A clip no line uses is dead weight: tools/voice.sh --prune.
func test_no_clip_is_left_over() -> void:
	var used := {}
	for line: Dictionary in _manifest():
		used[str(line["file"])] = true
	for f in DirAccess.get_files_at(VoiceLines.DIR):
		if f.ends_with(".mp3") and not used.has(f):
			_soft(false, "unused clip: " + f)
	check(true)


## Missing (silent) and stale (old words still play) lines, from the game's
## current text. Listed; fails only with VOICE_STRICT=1.
func test_list_missing_and_stale_lines() -> void:
	var by_id := {}
	for line: Dictionary in _manifest():
		by_id[str(line["id"])] = line
	var sources: Array = load("res://story/VoiceSources.gd").collect()
	check(sources.size() > 50, "the sources are found")
	for src: Dictionary in sources:
		var status: String = VoiceLines.status(by_id.get(src["id"], {}), src["speak"])
		_soft(status == "ok", "%s %s: \"%s\"" % [status, src["id"], src["text"]])


func test_a_line_is_found_by_its_id_even_after_its_text_changes() -> void:
	var line: Dictionary = _manifest().filter(func(l: Dictionary) -> bool: return l["id"] == "radio:launch_e_tower")[0]
	var written := str(line["text"])
	var path := VoiceLines.clip(written, "radio:launch_e_tower")
	check_eq(path.get_file(), str(line["file"]), "by id")
	check_eq(VoiceLines.clip("The tower is behind you.", "radio:launch_e_tower"), path, "stale beats silent")
	var recorded := {"file": line["file"], "hash": VoiceLines.text_hash(written)}
	check_eq(VoiceLines.status(recorded, written), "ok")
	check_eq(VoiceLines.status(recorded, "The tower is behind you."), "stale", "and it is marked")
	check_eq(VoiceLines.status({}, written), "missing")
	check_eq(VoiceLines.clip(written), path, "a caller without an id: by text")
	check_eq(VoiceLines.clip("never written", "radio:no_such"), "", "unknown")


func test_regenerating_the_manifest_keeps_recordings() -> void:
	var sources := load("res://story/VoiceSources.gd")
	var hash := VoiceLines.text_hash("Old words.")
	var old: Array = [{"id": "radio:a", "role": "control", "text": "Old words.", "speak": "Old words.",
			"file": "aaa.mp3", "hash": hash, "voiced_by": "v|r|p"}]
	var now: Array = [{"id": "radio:a", "role": "control", "text": "New words.", "speak": "New words."},
			{"id": "radio:b_moved", "role": "control", "text": "Old words.", "speak": "Old words."},
			{"id": "card:c:spoken", "role": "narrator", "text": "Fresh.", "speak": "Fresh."}]
	var out: Array = sources.merge(now, old)
	check_eq(out[0]["file"], "aaa.mp3", "changed text keeps the old clip")
	check_eq(out[0]["hash"], hash, "with the hash it was recorded from")
	check_eq(out[0]["voiced_by"], "v|r|p")
	check_eq(out[2]["file"], "card_c_spoken.mp3", "a new line gets a readable name")
	check_eq(out[2]["hash"], "", "not recorded")
	var moved: Array = sources.merge([now[1]], old)
	check_eq(moved[0]["file"], "aaa.mp3", "a renamed id finds its recording by the text")
	var legacy: Array = [{"role": "control", "text": "Old words.", "speak": "Old words.", "file": "3f11ba95a803.mp3"}]
	var migrated: Array = sources.merge([now[1]], legacy)
	check_eq(migrated[0]["file"], "3f11ba95a803.mp3", "old manifest: same file")
	check_eq(migrated[0]["hash"], hash, "and counted as recorded")


func test_voice_reports_clip_length_and_skips_unknown_lines() -> void:
	var len := Audio.voice(RadioLines.text("launch_hold"))
	check(len > 1.0 and len < 6.0, "a real clip has a length (%.2f s)" % len)
	check_eq(Audio.voice("no such line"), 0.0, "an unrecorded line is silent")
	var both := Audio.voice_lines([StoryText.text("teach", "delay"), StoryText.text("teach", "packet_line")] as Array[String])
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
		check(VoiceLines.has(text, "radio:" + pair[0]), pair[1] + " is recorded")
