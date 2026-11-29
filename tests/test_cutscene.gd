extends "res://tests/TestCase.gd"
## Cutscenes (CB-003 §7.1): the script format, the Solkin light pulses and the
## player's clock, skip rule and cues.

const Script_ := preload("res://cutscenes/CutsceneScript.gd")
const Pulses := preload("res://cutscenes/PulseLine.gd")


func test_pulses_are_decoded_letter_by_letter_and_late() -> void:
	var line := Pulses.new("WE SEE", 2.0, 0.5, 1.0)  # text, start, s per letter, decode lag
	check_eq(line.decoded(2.9), "", "the first letter is still on its way")
	check_eq(line.decoded(3.0), "W", "one lag after the first pulse")
	check_eq(line.decoded(3.5), "WE", "then one letter at a time")
	check_eq(line.decoded(99.0), "WE SEE", "all of it")


func test_the_light_pulses_on_letters_and_rests_on_spaces() -> void:
	var line := Pulses.new("WE SEE", 2.0, 0.5, 1.0)
	check_eq(line.glow(1.9), 0.0, "dark before it speaks")
	check(line.glow(2.2) > 0.5, "lit for the W, before Earth can read it")
	check_eq(line.glow(3.2), 0.0, "the space is a dark beat")
	check_eq(line.glow(5.5), 0.0, "dark when it has finished")
	check_near(line.end(), 5.5, 0.001, "decoded 1 s after the 6th beat ends at 5.0, less a beat")


func test_camera_moves_between_keys() -> void:
	var s := Script_.new({"duration": 10.0, "camera": [
		{"t": 0.0, "pos": [0, 2, 0], "look": [0, 1, -10], "fov": 60},
		{"t": 4.0, "pos": [4, 2, 0], "look": [0, 1, -10], "fov": 40},
	]})
	check_eq(s.camera_at(0.0)["pos"], Vector3(0, 2, 0), "first key")
	check_eq(s.camera_at(2.0)["pos"], Vector3(2, 2, 0), "half way")
	check_near(s.camera_at(2.0)["fov"], 50.0, 0.001, "fov too")
	check_eq(s.camera_at(9.0)["pos"], Vector3(4, 2, 0), "holds the last key")


func test_actor_keys_interpolate_and_spawn_time_hides() -> void:
	var s := Script_.new({"duration": 10.0, "actors": [
		{"id": "a", "kind": "solkin", "spawn": 2.0, "leave": 8.0, "keys": [
			{"t": 2.0, "pos": [0, 0, 0], "yaw": 0, "gesture": 0.0},
			{"t": 4.0, "pos": [2, 0, 0], "yaw": 90, "gesture": 1.0},
		]},
	]})
	check(not s.actor_at("a", 1.0)["visible"], "not there yet")
	var mid := s.actor_at("a", 3.0)
	check(mid["visible"], "spawned")
	check(not s.actor_at("a", 8.0)["visible"], "gone again")
	check_eq(mid["pos"], Vector3(1, 0, 0), "walking")
	check_near(mid["yaw"], 45.0, 0.001, "turning")
	check_near(mid["gesture"], 0.5, 0.001, "raising its arm")


func test_subtitle_shows_for_its_duration() -> void:
	var s := Script_.new({"duration": 10.0, "subtitles": [{"t": 1.0, "dur": 2.0, "speaker": "", "text": "hi"}]})
	check(s.subtitle_at(0.5).is_empty(), "before")
	check_eq(s.subtitle_at(1.5).get("text"), "hi", "during")
	check(s.subtitle_at(3.5).is_empty(), "after")


func test_cues_fire_once_in_order() -> void:
	var s := Script_.new({"duration": 10.0,
		"radio": [{"t": 3.0, "line": "r"}], "audio": [{"t": 0.0, "sfx": "packet"}]})
	var first := s.cues_between(-1.0, 1.0)
	check_eq(first.size(), 1, "the cue at 0 fires on the first step")
	check_eq(first[0].get("sfx"), "packet")
	check_eq(s.cues_between(1.0, 3.0)[0].get("line"), "r", "the radio line on its time")
	check(s.cues_between(3.0, 9.0).is_empty(), "never again")


# --- the player -------------------------------------------------------------

const Player := preload("res://cutscenes/CutscenePlayer.gd")

var _story := {}
var _trust := 0
var _player: CutscenePlayer
var _done: Array[String] = []


func before() -> void:
	_story = GameState.story.duplicate(true)
	_trust = GameState.solkin_trust
	GameState.story = {}
	GameState.solkin_trust = 0


func after() -> void:
	if is_instance_valid(_player):
		_player.skip()
	GameState.story = _story
	GameState.solkin_trust = _trust


func _open(d := {"duration": 4.0}) -> CutscenePlayer:
	_player = Player.new()
	_player.setup("t", Script_.new(d))
	_player.auto_step = false
	_player.finished.connect(func(id: String) -> void: _done.append(id))
	tree.root.add_child(_player)
	return _player


func test_playing_to_the_end_pauses_then_restores_the_game() -> void:
	HUD.set_mode("run")
	var p := _open()
	check(tree.paused, "the mission underneath stops")
	check(not HUD.visible, "and its HUD is out of the way")
	p.advance(3.0)
	check(_done.is_empty(), "still going")
	p.advance(1.5)
	check_eq(_done, ["t"] as Array[String], "finished once, with its id")
	check(not tree.paused, "unpaused")
	check(HUD.visible, "HUD back")
	check(GameState.story.get("seen_cutscene_t", false), "remembered in the save")
	HUD.set_mode("")


func test_skippable_only_after_the_first_view() -> void:
	var first := _open()
	check(not first.request_skip(), "the first viewing plays")
	first.advance(9.0)
	await tree.process_frame
	var again := _open()
	again.advance(Player.SKIP_GRACE_S)
	check(again.request_skip(), "seen: may skip")
	check_eq(_done.size(), 2, "skipping still finishes it")


func test_a_reply_choice_holds_the_clock_and_counts_once() -> void:
	var d := {"duration": 6.0, "choice": {"t": 2.0, "flag": "replied", "reply_delay": 1.0,
		"replies": [{"text": "a", "trust": 1, "answer": "YES"}, {"text": "b", "trust": 0, "answer": "NO"}]}}
	var p := _open(d)
	p.advance(5.0)
	check_near(p.t, 2.0, 0.001, "waiting for the reply")
	check(p.choose(0), "reply taken")
	check(not p.choose(1), "only one")
	check_eq(GameState.solkin_trust, 1, "trust")
	p.advance(9.0)
	check_eq(_done.size(), 1, "then it plays out")
	await tree.process_frame
	var again := _open(d)
	again.advance(9.0)
	check_eq(_done.size(), 2, "a replay does not ask again")
	check_eq(GameState.solkin_trust, 1, "or pay again")


func test_an_unknown_id_plays_nothing() -> void:
	check(Player.play("no_such_cutscene") == null)
	check(not tree.paused)
	await tree.process_frame  # let the finished players go before the run ends


func test_the_autoload_plays_one_at_a_time_and_reports_each() -> void:
	var cut: Node = tree.root.get_node("Cutscene")
	var got: Array[String] = []
	var on_done := func(id: String) -> void: got.append(id)
	cut.cutscene_finished.connect(on_done)
	cut.play("first_solkin")
	cut.play("first_solkin")  # asked again while the first is up
	var up := tree.root.find_children("Cutscene_*", "CutscenePlayer", true, false)
	check_eq(up.size(), 1, "the second waits its turn")
	check(got.is_empty(), "nothing has finished yet")
	up[0].skip()
	check_eq(got, ["first_solkin"] as Array[String], "reported")
	for i in 3:
		await tree.process_frame
	up = tree.root.find_children("Cutscene_*", "CutscenePlayer", true, false)
	check_eq(up.size(), 1, "then the second starts")
	if up.size() == 1:
		up[0].skip()
	check_eq(got.size(), 2)
	cut.cutscene_finished.disconnect(on_done)
	await tree.process_frame
	check(not tree.paused)


func test_every_cutscene_file_is_complete() -> void:
	var ids: Array[String] = []
	for f in DirAccess.get_files_at(Script_.DIR):
		if f.ends_with(".json"):
			ids.append(f.get_basename())
	check("first_solkin" in ids and "first_echo" in ids, "both meetings: %s" % [ids])
	for id in ids:
		var s := Script_.load_id(id)
		for p: Dictionary in s.data.get("pulses", []):
			var line := Pulses.new(p["text"], p["t"], p["letter_s"], p["decode_lag"])
			check(line.end() + 0.5 < s.duration, "%s: '%s' decodes before the end" % [id, p["text"]])
		for c: Dictionary in s.data.get("radio", []):
			check(RadioLines.text(c["line"]) != c["line"], "%s: radio.json has %s" % [id, c["line"]])
		for group: String in ["camera", "subtitles", "radio", "audio", "glitches"]:
			for c: Dictionary in s.data.get(group, []):
				check(float(c["t"]) <= s.duration, "%s: %s at %s is inside" % [id, group, c["t"]])
	check(Script_.load_id("first_solkin").actor_at("solkin", 13.0)["visible"], "the Solkin is in it")
	check(not Script_.load_id("first_solkin").data["pulses"].is_empty(), "and speaks in light")


func test_cutscene_radio_is_as_late_as_the_feed() -> void:
	Link.reset(5.0)  # commands are five seconds out; that is not the radio's delay
	for f: float in [0.0, 2.0]:
		Tuning.FEED_DELAY = f
		var p := _open({"duration": 4.0, "radio": [{"t": 1.0, "line": "run_start"}]})
		p.advance(1.5)
		var tags := p.find_children("*", "Label", true, false).filter(
				func(l: Label) -> bool: return l.text.begins_with(Strings.MISSION_CONTROL))
		var want := Strings.MISSION_CONTROL if f == 0.0 else "%s · RECEIVED 2.0s LATE" % Strings.MISSION_CONTROL
		check_eq(tags.map(func(l: Label) -> String: return l.text), [want], "feed delay %.1f" % f)
		p.skip()
		await tree.process_frame
	Tuning.FEED_DELAY = 0.0
	Link.reset(0.0)


func test_the_settings_menu_holds_the_cutscene() -> void:
	var menu: SettingsMenu = tree.root.find_child("SettingsMenu", true, false)
	check(menu != null, "the Esc menu exists")
	if menu == null:
		return
	GameState.story["seen_cutscene_t"] = true
	var p := _open({"duration": 4.0})
	menu.open()
	p.advance(9.0)
	check_eq(p.t, 0.0, "held while the menu is open")
	check(not p.request_skip(), "Enter belongs to the menu")
	menu.close()
	p.advance(1.0)
	check_near(p.t, 1.0, 0.001, "then carries on")


# --- CB-004: the chase and its cliffhanger -----------------------------------

func test_the_chase_lines_worker_e_triggers_exist() -> void:
	for id: String in ["start", "unarmed", "interceptor_ready", "missile_away", "clear_lane", "miss", "hit",
			"copies", "fake_hit", "last_missile", "close", "destroyed", "escaped", "caught"]:
		check(RadioLines.text("chase_" + id) != "chase_" + id, "chase_" + id)


func test_a_skippable_cutscene_skips_on_the_first_view_and_ends_on_its_card() -> void:
	var p := _open({"duration": 6.0, "skippable": true, "card": {"t": 4.0, "title": "TO BE CONTINUED"}})
	var titles := func() -> Array:
		return p.find_children("*", "Label", true, false).filter(
				func(l: Label) -> bool: return l.text == "TO BE CONTINUED" and l.is_visible_in_tree())
	p.advance(3.0)
	check(titles.call().is_empty(), "not yet")
	p.advance(1.5)
	check_eq(titles.call().size(), 1, "the card")
	check(p.request_skip(), "first view, but skippable")
	check_eq(_done, ["t"] as Array[String])


## An early press is not a skip (#215 4).
func test_a_press_in_the_first_moments_does_not_skip_the_cutscene() -> void:
	var p := _open({"duration": 6.0, "skippable": true})
	_press_enter(p)
	p.advance(1.0)
	_press_enter(p)
	check(_done.is_empty(), "skipped %.1f s in" % p.t)
	p.advance(1.0)
	_press_enter(p)
	check_eq(_done, ["t"] as Array[String], "a later press skips")


func _press_enter(p: Node) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_ENTER
	event.physical_keycode = KEY_ENTER
	event.pressed = true
	p._input(event)


func test_the_cliffhanger_after_a_lost_chase_has_no_wreck() -> void:
	var s := Script_.load_id("cliffhanger_away")
	check(s != null, "story/cutscenes/cliffhanger_away.json")
	if s == null:
		return
	check(s.duration >= 8.0 and s.duration <= 15.0, "8-15 s (%.1f)" % s.duration)
	check(s.data.get("skippable", false), "skippable")
	var kinds: Array = s.data["actors"].map(func(a: Dictionary) -> String: return a["kind"])
	check(not "wreck" in kinds, "no wreck")
	check("solkin" in kinds and kinds.count("martian") >= 3, "the ridge reveal")
	var lines: Array = s.data["radio"].map(func(c: Dictionary) -> String: return c["line"])
	check_eq(lines, ["cs_cliff_ridge", "cs_cliff_rescue"], "nobody says it is dead")
	for sub: Dictionary in s.data["subtitles"]:
		check(not "burns" in str(sub["text"]), str(sub["text"]))


func test_only_the_demo_ends_the_cliffhanger_on_to_be_continued() -> void:
	var was := GameState.demo_mode
	for id: String in ["cliffhanger", "cliffhanger_away"]:
		GameState.demo_mode = true
		var demo := Script_.load_id(id)
		check_eq(demo.data.get("card", {}).get("title"), "TO BE CONTINUED", id + " in the demo")
		GameState.demo_mode = false
		var play := Script_.load_id(id)
		check(not play.data.has("card"), id + ": the story goes on, no card")
		var card_at: float = demo.data["card"]["t"]
		check(play.duration < demo.duration, id + ": nothing held where the card was")
		check(play.cues_between(card_at - 0.001, 99.0).is_empty(), id + ": nor its sound")
		# The last line is still heard out (the recorded one is 2 s).
		var last: float = play.data["radio"].back()["t"]
		check(play.duration >= last + 2.0, "%s ends at %.1f, line at %.1f" % [id, play.duration, last])
	GameState.demo_mode = was


func test_the_cliffhanger_is_complete() -> void:
	var s := Script_.load_id("cliffhanger")
	check(s != null, "story/cutscenes/cliffhanger.json")
	if s == null:
		return
	check(s.duration >= 10.0 and s.duration <= 15.0, "10-15 s (%.1f)" % s.duration)
	check(s.data.get("skippable", false), "skippable")
	var kinds := {}
	for a: Dictionary in s.data["actors"]:
		kinds[a["kind"]] = int(kinds.get(a["kind"], 0)) + 1
	check_eq(kinds.get("wreck"), 1, "the pursuer's wreck")
	check(int(kinds.get("martian", 0)) >= 3, "more of them")
	check_eq(kinds.get("solkin"), 1, "and the Solkin they hold")
	check("cs_cliff_rescue" in s.data["radio"].map(func(c: Dictionary) -> String: return c["line"]))


func test_martians_are_placeholders_until_their_models_land() -> void:
	var missing := MartianModel.make("res://art/enemies/no_such_model.glb")
	check(missing is EchoActor, "placeholder")
	missing.free()
	var wreck := WreckActor.new("res://art/enemies/no_such_model.glb")
	check(not wreck.find_children("*", "MeshInstance3D", true, false).is_empty(), "a wreck of something")
	wreck.free()


func test_a_real_model_is_turned_and_sized_like_the_placeholder() -> void:
	# any scene stands in: 1.35 m tall and facing -Z
	var node := MartianModel.make("res://art/rock.tscn", 1.35, 180.0)
	var pivot: Node3D = node.get_child(0)
	check(not node is EchoActor, "the model, not the placeholder")
	check_near(pivot.scale.y, 2.0, 0.001, "1.35 m drawn at the placeholder's 2.7 m")
	check_near(absf(pivot.rotation_degrees.y), 180.0, 0.01, "turned to face +Z")
	check_eq(node.scale, Vector3.ONE, "the script's own scale still applies on top")
	node.free()


# --- the first Echo ---------------------------------------------------------

const Echo := preload("res://cutscenes/actors/EchoActor.gd")


func test_glitches_and_flicker_come_from_the_script() -> void:
	var s := Script_.new({"duration": 10.0, "glitches": [{"t": 2.0, "dur": 0.5, "kind": "shift"}],
		"actors": [{"id": "e", "kind": "echo", "keys": [
			{"t": 0.0, "pos": [0, 0, 0], "flicker": 1.0}, {"t": 4.0, "pos": [0, 0, 0], "flicker": 0.0}]}]})
	check(s.glitch_at(1.9).is_empty(), "before")
	check_eq(s.glitch_at(2.2).get("kind"), "shift", "during")
	check(s.glitch_at(2.6).is_empty(), "after")
	check_near(s.actor_at("e", 2.0)["flicker"], 0.5, 0.001, "flicker fades")


func test_an_echo_flickers_like_a_corrupted_frame_the_same_way_every_time() -> void:
	var gone := 0
	var torn := 0
	for i in 200:
		var t := i * 0.1
		var f := Echo.corruption(t, 1.0)
		check_eq(f, Echo.corruption(t, 1.0), "repeatable")
		gone += 0 if f["visible"] else 1
		torn += 1 if f["slices"].any(func(x: float) -> bool: return x != 0.0) else 0
		var calm := Echo.corruption(t, 0.0)
		check(calm["visible"] and calm["slices"].all(func(x: float) -> bool: return x == 0.0), "no flicker at 0")
	check(gone > 10 and gone < 80, "drops whole frames sometimes (%d of 200)" % gone)
	check(torn > 40, "and tears into slices (%d of 200)" % torn)


func test_the_player_glitches_the_feed_on_cue() -> void:
	var p := _open({"duration": 9.0, "glitches": [{"t": 1.0, "dur": 1.0, "kind": "shift"}]})
	var feed: FeedView = p.find_children("*", "Control", true, false).filter(
			func(n: Node) -> bool: return n is FeedView)[0]
	p.advance(0.5)
	check_eq(feed.glitch.active, "", "clean picture")
	p.advance(1.0)
	check_eq(feed.glitch.active, "shift", "on cue, though Link is paused")
	p.advance(1.0)
	check_eq(feed.glitch.active, "", "and off again")
