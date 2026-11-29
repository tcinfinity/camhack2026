extends "res://tests/TestCase.gd"
## The boss loops (CB-005 §7, §9) and the cue demo scene.


func after() -> void:
	Audio.music("")
	Audio.cues.stop()


func test_each_boss_has_its_own_tense_loop() -> void:
	for track: String in ["miniboss", "final_boss"]:
		var wav := BossMusic.stream(track)
		check(wav != null, track)
		if wav == null:
			continue
		check(wav.get_length() >= 5.0 and wav.get_length() <= 16.0, "%s %.1f s" % [track, wav.get_length()])
		check_eq(wav.loop_mode, AudioStreamWAV.LOOP_FORWARD, track + " loops")
		check_eq(wav.loop_end, wav.data.size() / 2, track + " loops whole")
		var peak := 0
		var sum := 0.0
		for i in wav.data.size() / 2:
			var s := wav.data.decode_s16(i * 2)
			peak = maxi(peak, absi(s))
			sum += s / 32768.0 * (s / 32768.0)
		check(peak / 32768.0 > 0.4 and peak / 32768.0 <= 0.9, "%s peak %.2f" % [track, peak / 32768.0])
		var rms := sqrt(sum / (wav.data.size() / 2))
		check(rms > 0.06 and rms < 0.4, "%s rms %.3f" % [track, rms])
		check(absi(wav.data.decode_s16(0) - wav.data.decode_s16(wav.data.size() - 2)) < 6000, track + " seam")
		check(BossMusic.stream(track) == wav, "cached")
	check(BossMusic.stream("miniboss").data != BossMusic.stream("final_boss").data, "two tracks")
	check(BossMusic.stream("menu") == null, "only the bosses")


func test_audio_music_plays_the_boss_loops() -> void:
	Audio.music("miniboss")
	check_eq(Audio.music_track(), "miniboss")
	check_eq(Audio.generated_track(Audio.music_track()), BossMusic.stream("miniboss"))
	Audio.music("final_boss")
	check_eq(Audio.generated_track(Audio.music_track()), BossMusic.stream("final_boss"))


func test_the_demo_scene_has_a_key_for_every_cue_and_track() -> void:
	var demo: Node = load("res://audio/cues/CueDemo.tscn").instantiate()
	tree.root.add_child(demo)
	var played: Array = []
	var note := func(id: String, _from: float) -> void: played.append(id)
	Audio.cues.played.connect(note)
	var ids: Array = demo.keys.values()
	for id: String in CueSynth.CUES:
		check(id in ids, id + " has a key")
	for track: String in BossMusic.TRACKS:
		check(track in ids, track + " has a key")
	for key: Key in demo.keys:
		var id: String = demo.keys[key]
		played.clear()
		demo.press(key)
		if BossMusic.TRACKS.has(id):
			check_eq(Audio.music_track(), id, id)
		else:
			check(id in played, id + " sounds")
		if CueSynth.is_loop(id):
			demo.press(key)
			check_near(Audio.cues.level_of(id), 0.0, 0.001, id + " toggles off")
	demo.press(KEY_SPACE)
	check_eq(Audio.music_track(), "", "space stops")
	Audio.cues.played.disconnect(note)
	demo.free()
