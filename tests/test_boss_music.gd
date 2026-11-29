extends "res://tests/TestCase.gd"
## Boss music: one recorded battle track for both bosses, cross-faded in and out
## by Audio.music(). Also the synthesised boss loops (CB-005 §7, §9) and the cue
## demo scene.

const BATTLE := "res://audio/music/boss_battle.mp3"


func before() -> void:
	Audio.music("", 0.0)
	Audio.duck(10.0, false)


func after() -> void:
	Audio.music("", 0.0)
	Audio.duck(10.0, false)
	Audio.cues.stop()


func test_both_bosses_play_the_battle_track_and_it_loops() -> void:
	for track: String in ["miniboss", "final_boss"]:
		Audio.music(track, 0.0)
		check_eq(Audio.music_stream().resource_path, BATTLE, track)
		check_near(Audio.music_db(), Audio.MUSIC_FILE_DB, 0.01, track + " level")
	# Straight from disk: Audio sets loop on the cached copy itself.
	var fresh: AudioStreamMP3 = ResourceLoader.load(BATTLE, "", ResourceLoader.CACHE_MODE_IGNORE)
	check(fresh.loop, "imported as a loop")


func test_entering_a_boss_fight_cross_fades() -> void:
	Audio.music("run", 0.0)
	Audio.music("miniboss")
	check_eq(Audio.music_track(), "miniboss", "reported at once")
	check(Audio.music_db() < -60.0, "the boss track starts silent")
	check_near(Audio.fading_db(), Audio.MUSIC_FILE_DB, 0.01, "the old one is still full")
	Audio.fade_music(Tuning.MUSIC_FADE_S * 0.5)
	for db: float in [Audio.music_db(), Audio.fading_db()]:
		check(db < Audio.MUSIC_FILE_DB - 1.0 and db > Audio.MUSIC_FILE_DB - 6.0, "half-way %.1f dB" % db)
	check_eq(Audio.fading_stream().resource_path, Audio.SOUNDTRACK, "both sounding")
	Audio.fade_music(Tuning.MUSIC_FADE_S * 0.6)
	check_near(Audio.music_db(), Audio.MUSIC_FILE_DB, 0.01, "in")
	check(Audio.fading_stream() == null, "the old one has gone")


func test_leaving_a_boss_fight_cross_fades_back() -> void:
	Audio.music("run", 0.0)
	Audio.music("final_boss", 0.0)
	Audio.music("run")
	check_eq(Audio.music_track(), "run")
	check_eq(Audio.music_stream().resource_path, Audio.SOUNDTRACK)
	check(Audio.music_db() < -60.0, "fades in, no cut")
	check_eq(Audio.fading_stream().resource_path, BATTLE, "the boss track fades out")
	Audio.fade_music(Tuning.MUSIC_FADE_S)
	check(Audio.fading_stream() == null)
	check_near(Audio.music_db(), Audio.MUSIC_FILE_DB, 0.01)


func test_a_change_back_mid_fade_carries_on_from_where_it_was() -> void:
	Audio.music("run", 0.0)
	Audio.music("miniboss")
	Audio.fade_music(Tuning.MUSIC_FADE_S * 0.25)
	var run_db := Audio.fading_db()
	var boss_db := Audio.music_db()
	Audio.music("run")
	check_near(Audio.music_db(), run_db, 0.01, "the soundtrack does not drop")
	check_near(Audio.fading_db(), boss_db, 0.01, "nor does the boss track jump")


func test_tracks_that_share_a_file_do_not_fade() -> void:
	Audio.music("menu", 0.0)
	Audio.music("run")
	check_near(Audio.music_db(), Audio.MUSIC_FILE_DB, 0.01)
	check(Audio.fading_stream() == null)
	Audio.music("miniboss", 0.0)
	Audio.music("final_boss")
	check_near(Audio.music_db(), Audio.MUSIC_FILE_DB, 0.01, "one boss track")
	check(Audio.fading_stream() == null)


func test_stopping_fades_out_unless_told_to_cut() -> void:
	Audio.music("miniboss", 0.0)
	Audio.music("")
	check_eq(Audio.music_track(), "")
	check_eq(Audio.fading_stream().resource_path, BATTLE, "fading out")
	Audio.music("", 0.0)
	check(Audio.fading_stream() == null and Audio.music_stream() == null, "cut")


func test_voices_duck_both_tracks_during_a_fade() -> void:
	Audio.music("run", 0.0)
	Audio.music("miniboss")
	Audio.fade_music(Tuning.MUSIC_FADE_S * 0.5)
	var new_db := Audio.music_db()
	var old_db := Audio.fading_db()
	Audio.duck(10.0, true)
	check_near(Audio.music_db(), new_db - Tuning.MUSIC_DUCK_DB, 0.01, "incoming")
	check_near(Audio.fading_db(), old_db - Tuning.MUSIC_DUCK_DB, 0.01, "outgoing")
	Audio.fade_music(Tuning.MUSIC_FADE_S)
	check_near(Audio.music_db(), Audio.MUSIC_FILE_DB - Tuning.MUSIC_DUCK_DB, 0.01, "still ducked")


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
