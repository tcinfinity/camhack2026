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
	var teach := StoryText.all("teach")
	for beat: Dictionary in LaunchTeach.BEATS + LaunchTeach.DEMO_BEATS + LaunchTeach.ARRIVAL_BEATS:
		var id := str(beat["id"])
		check(not beat.has("text"), id + ": no words in the script")
		check(str(teach.get(id, {}).get("text", "")) != "", id + ": in teach.json or teach/")
		check_eq(_source("teach:" + id).get("text", ""), StoryText.text("teach", id), id + " is voiced")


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


func _write(path: String, json: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(json)
	file.close()


## Workers add lines in story/<file>/<area>.json, so they don't collide.
func test_an_area_file_adds_its_lines_to_the_main_one() -> void:
	var root := "user://story_split"
	_write(root + "/radio.json", "{\"a\": {\"text\": \"main\"}}")
	_write(root + "/radio/run.json", "{\"b\": {\"text\": \"run\"}}")
	_write(root + "/radio/zz.json", "{\"a\": {\"text\": \"again\"}}")
	var paths := StoryText.paths("radio", root)
	check_eq(paths, [root + "/radio.json", root + "/radio/run.json", root + "/radio/zz.json"])
	var read := StoryText.read(paths)
	check_eq(read["entries"].keys(), ["a", "b"], "merged by id")
	check_eq(read["entries"]["a"]["text"], "main", "the first file keeps an id")
	check_eq(read["duplicates"].size(), 1, "and the second use is reported")
	var said := str(read["duplicates"][0])
	check(said.contains("zz.json") and said.contains("\"a\""),
			said)
	check_eq(StoryText.paths("teach", root), [root + "/teach.json"], "no folder: just the file")


func test_no_id_is_written_twice() -> void:
	for file: String in ["radio", "teach"]:
		check_eq(StoryText.read(StoryText.paths(file))["duplicates"], [], file)


## titles.json also holds the save-screen notices, which nobody says.
func test_only_the_titles_that_are_played_are_voiced() -> void:
	var voiced: Array = []
	for line: Dictionary in load("res://story/VoiceSources.gd").collect():
		if str(line["id"]).begins_with("title:"):
			voiced.append(line["id"])
	check_eq(voiced, ["title:tagline", "title:intro"])


## Kokoro reads a key name "A" before "and" as the word "a"; a comma fixes it.
func test_the_a_key_is_not_read_as_the_word() -> void:
	for line: Dictionary in load("res://story/VoiceSources.gd").collect():
		check(not str(line["speak"]).contains("A and D"), "%s: \"%s\"" % [line["id"], line["speak"]])
