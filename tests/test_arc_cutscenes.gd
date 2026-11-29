extends "res://tests/TestCase.gd"
## CB-005: the arc's story beats. A chapter's "beats" in story/chapters.json are
## cutscenes with their own "needs"; the hub plays each once, as it does the
## chapter's own (tests/test_chapter_cutscenes.gd covers the hub and --demo).

var _saved := {}
var _kind := Callable()


func before() -> void:
	_saved = SaveGame.snapshot()
	_kind = StoryDirector.last_run
	SaveGame.new_game()
	StoryDirector.on_event("landed")


func after() -> void:
	StoryDirector.last_run = _kind
	SaveGame.restore(_saved)


func _drive(kind: String) -> void:
	StoryDirector.last_run = func() -> Dictionary: return {"kind": kind, "distance": 900.0}
	StoryDirector.on_event("run_finished")


func _unseen() -> Array[String]:
	return StoryDirector.unseen_cutscenes()


func _see(id: String) -> void:
	GameState.story["seen_cutscene_" + id] = true


## Long enough to say something, skippable at once, and every line written.
func _check_script(id: String, words: Array) -> CutsceneScript:
	var s := CutsceneScript.load_id(id)
	check(s != null, "story/cutscenes/%s.json" % id)
	if s == null:
		return CutsceneScript.new()
	check(s.duration >= 10.0 and s.duration <= 45.0, "%s: 10-45 s (%.1f)" % [id, s.duration])
	check(s.data.get("skippable", false), id + ": skippable on the first viewing")
	var said := ""
	var last := -10.0
	for c: Dictionary in s.data.get("radio", []):
		var line := str(c["line"])
		check(RadioLines.text(line) != line, "radio.json has " + line)
		check(float(c["t"]) - last >= 4.0, "%s: room to say %s" % [id, line])
		last = float(c["t"])
		said += RadioLines.text(line).to_lower() + " "
	check(last <= s.duration - 3.5, id + ": the last line is not cut")
	for p: Dictionary in s.data.get("pulses", []):
		var pulse := PulseLine.new(p["text"], float(p["t"]), float(p["letter_s"]), float(p["decode_lag"]))
		check(pulse.end() <= s.duration, "%s: '%s' is decoded before the end" % [id, p["text"]])
		said += str(p["text"]).to_lower() + " "
	for w: String in words:
		check(w in said, "%s says '%s'" % [id, w])
	return s


func test_the_first_dig_finds_lumenite() -> void:
	_drive("prospect")
	_see("first_solkin")
	check("lumenite_found" not in _unseen(), "not before a dig")
	_drive("dig")
	check_eq(_unseen(), ["lumenite_found"] as Array[String])
	_see("lumenite_found")
	_drive("dig")
	check_eq(_unseen(), [] as Array[String], "once")


func test_the_lumenite_beat_shows_the_glow_and_what_it_could_power() -> void:
	var s := _check_script("lumenite_found", ["glow", "lumenite", "power", "base"])
	check_eq(s.data.get("set"), "cave")
	var cave: Node3D = preload("res://cutscenes/sets/CaveSet.gd").build()
	check(cave.get_node_or_null("Seam") != null, "Lumenite in the rock")
	cave.free()


func test_winning_the_chase_brings_the_solkin_to_ask_for_help() -> void:
	GameState.chapter = 3
	_see("first_solkin")
	_see("first_echo")
	check("solkin_plea" not in _unseen(), "not while the Echo is still out there")
	StoryDirector.set_flag("chase_won")
	check_eq(_unseen(), ["solkin_plea"] as Array[String])


func test_the_plea_says_the_echoes_hold_their_people_and_takes_a_reply() -> void:
	var s := _check_script("solkin_plea", ["help", "they hold our people", "echoes"])
	var replies: Array = s.data.get("choice", {}).get("replies", [])
	check_eq(replies.size(), 2, "the player answers")
	var kinds: Array = s.data.get("actors", []).map(func(a: Dictionary) -> String: return a["kind"])
	check("solkin" in kinds and "wreck" in kinds, "a Solkin, by the cliffhanger's wreck")


func _at_the_silence() -> void:
	GameState.chapter = 7
	for id: String in ["first_solkin", "first_echo"]:
		_see(id)


func test_chapter_7_opens_on_the_silence_at_its_hell_site() -> void:
	_at_the_silence()
	check_eq(_unseen(), ["the_silence"] as Array[String])
	var s := _check_script("the_silence", ["silence", "solkin", "bring them home"])
	check_eq(s.data.get("set"), "hell")
	check_eq(s.data.get("card", {}).get("title"), "THE SILENCE")
	var hell: Node3D = preload("res://cutscenes/sets/HellSet.gd").build()
	check(hell.get_node_or_null("Mountain") != null, "the volcano over it")
	hell.free()


func test_beating_it_leaves_only_the_epilogue() -> void:
	_at_the_silence()
	StoryDirector.on_event("landed")
	StoryDirector.set_flag("silence_defeated")
	check_eq(_unseen(), ["epilogue"] as Array[String], "no intro to a fight already won")
	_see("epilogue")
	check_eq(_unseen(), [] as Array[String], "once")


func test_the_epilogue_thanks_arrive_after_the_solkin_have_gone() -> void:
	var s := _check_script("epilogue", ["free", "link", "thank you"])
	var p: Dictionary = s.data["pulses"][0]
	var thanks := PulseLine.new(p["text"], float(p["t"]), float(p["letter_s"]), float(p["decode_lag"]))
	var gone := float(s.data["actors"].filter(
			func(a: Dictionary) -> bool: return a["id"] == p["actor"])[0]["leave"])
	check(thanks.decoded(gone) == "", "nothing read yet when they leave")
	var credits := " ".join(PackedStringArray(s.data.get("card", {}).get("lines", [])))
	check("CamHack 2026" in credits and "Out of Sync" in credits, "the credits")


func test_a_card_shows_its_lines_under_the_title() -> void:
	var player := CutscenePlayer.new()
	player.setup("t", CutsceneScript.new({"duration": 4.0,
			"card": {"t": 1.0, "title": "END", "lines": ["one", "two"]}}))
	player.auto_step = false
	tree.root.add_child(player)
	player.advance(2.0)
	var shown := player.find_children("*", "Label", true, false).filter(
			func(l: Label) -> bool: return l.text in ["END", "one", "two"] and l.is_visible_in_tree())
	check_eq(shown.size(), 3)
	player.skip()
	GameState.story.erase("seen_cutscene_t")
