extends "res://tests/TestCase.gd"
## Every spoken line is written in an editable file under story/ (story/README.md),
## not in a script.


func _json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


func _source(id: String) -> Dictionary:
	for line: Dictionary in load("res://story/VoiceSources.gd").collect():
		if line["id"] == id:
			return line
	return {}


func test_every_teach_beat_is_written_in_teach_json() -> void:
	var teach := _json("res://story/teach.json")
	var ids: Array = []
	for beat: Dictionary in LaunchTeach.BEATS + LaunchTeach.DEMO_BEATS:
		var id := str(beat["id"])
		ids.append(id)
		check(not beat.has("text"), id + ": no words in the script")
		check(str(teach.get(id, {}).get("text", "")) != "", id + ": in teach.json")
		check_eq(_source("teach:" + id).get("text", ""), StoryText.text("teach", id), id + " is voiced")
	check_eq(teach.size(), ids.size(), "no line in teach.json without a beat")


func test_title_lines_are_written_in_titles_json() -> void:
	var titles := _json("res://story/titles.json")
	for id: String in ["tagline", "intro"]:
		var written := str(titles.get(id, {}).get("text", ""))
		check(written != "", id + ": in titles.json")
		check_eq(_source("title:" + id).get("text", ""), written, id + " is voiced")


## "speak" beside "text" says how the voice reads a line; without it, as shown.
func test_speak_is_what_is_recorded_and_text_what_is_shown() -> void:
	var line := _source("radio:launch_e_t5")
	check_eq(line.get("text", ""), "Five…", "shown")
	check_eq(line.get("speak", ""), "Five.", "said")
	var plain := _source("radio:launch_e_tower")
	check_eq(plain.get("speak", ""), plain.get("text", "x"), "no speak: said as shown")
	check(str(_source("teach:rock_ahead").get("speak", "")).contains("W, A, S"), "teach.json too")


## People don't talk in "label: item" form, so nothing the voice reads does.
func test_nothing_is_read_out_as_a_colon_list() -> void:
	for line: Dictionary in load("res://story/VoiceSources.gd").collect():
		check(not str(line["speak"]).contains(":"), "%s: \"%s\"" % [line["id"], line["speak"]])


## A typo must stop tools/voice.sh: read as empty, the file would leave its clips
## unused, and --prune deletes those.
func test_a_broken_file_is_reported_with_its_line() -> void:
	var sources: GDScript = load("res://story/VoiceSources.gd")
	check_eq(sources.problems(), [], "the real files parse")
	var path := "user://broken_story.json"
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{\n\t\"a\": {\"text\": \"x\"}\n\t\"b\": {}\n}\n")
	file.close()
	var found: Array = sources.problems([path])
	check_eq(found.size(), 1, "one bad file")
	check(str(found).contains("broken_story.json line 3"), str(found))
