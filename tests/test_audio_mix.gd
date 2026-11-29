extends "res://tests/TestCase.gd"
## The mix: voices sit well above the music (ducked while anyone speaks), and the
## player's volume sliders in the Esc menu are saved, applied and silent at 0.

const TMP := "user://test_audio_settings.cfg"

var _volumes: Dictionary
var _save_path := ""


func before() -> void:
	_volumes = GraphicsSettings.current.volumes.duplicate()
	_save_path = Controls.settings_menu.save_path
	Controls.settings_menu.save_path = TMP


func after() -> void:
	Controls.settings_menu.close()
	Controls.settings_menu.save_path = _save_path
	GraphicsSettings.current.volumes = _volumes
	AudioSettings.apply(AudioSettings.defaults())
	Audio.duck(10.0, false)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))


## Whatever this machine has saved: the run reads none of it and writes none.
func test_the_run_starts_from_default_settings_and_leaves_the_players_file_alone() -> void:
	check_eq(_volumes, AudioSettings.defaults())
	check(_save_path != GraphicsSettings.PATH, "saves go elsewhere")


func test_music_ducks_while_a_voice_speaks_and_comes_back() -> void:
	Audio.music("launch", 0.0)
	var full := Audio.music_db()
	Audio.duck(1.0, true)
	check_near(Audio.music_db(), full - Tuning.MUSIC_DUCK_DB, 0.01, "ducked")
	Audio.duck(0.05, false)
	check(Audio.music_db() < full - 1.0, "no jump back between two lines")
	Audio.duck(10.0, false)
	check_near(Audio.music_db(), full, 0.01, "restored")
	Audio.music("", 0.0)


func test_the_voices_are_lifted_and_limited() -> void:
	for pair: Array in [["Voice", Tuning.NARRATOR_GAIN_DB], ["Comms", Tuning.HOUSTON_GAIN_DB]]:
		var bus := AudioServer.get_bus_index(pair[0])
		var last := AudioServer.get_bus_effect(bus, AudioServer.get_bus_effect_count(bus) - 1)
		check(last is AudioEffectHardLimiter, "%s ends in a limiter" % pair[0])
		if last is AudioEffectHardLimiter:
			check_near(last.pre_gain_db, pair[1], 0.01, "%s gain" % pair[0])
			check(last.ceiling_db <= -0.5, "never clips")
	check(Tuning.NARRATOR_GAIN_DB >= 3.0 and Tuning.MUSIC_DUCK_DB >= 8.0, "clearly audible")


func test_there_is_a_slider_for_every_channel() -> void:
	var menu: SettingsMenu = Controls.settings_menu
	for id: String in ["master", "music", "sfx", "narration", "radio", "solkin"]:
		var s: HSlider = menu._sliders.get(id)
		check(s != null, id)
		if s != null:
			check(s.can_process(), id + " works while paused")
			check_near(s.value, 1.0, 0.001, id + " starts full")


func test_a_slider_sets_its_buses_and_zero_mutes() -> void:
	var menu: SettingsMenu = Controls.settings_menu
	menu._sliders["radio"].value = 0.5
	for bus: String in ["Comms", "Radio"]:
		var i := AudioServer.get_bus_index(bus)
		check_near(AudioServer.get_bus_volume_db(i), linear_to_db(0.5), 0.01, bus)
		check(not AudioServer.is_bus_mute(i), bus + " audible")
	menu._sliders["music"].value = 0.0
	check(AudioServer.is_bus_mute(AudioServer.get_bus_index("Music")), "0 is mute")
	menu._sliders["music"].value = 1.0
	check(not AudioServer.is_bus_mute(AudioServer.get_bus_index("Music")), "and back")


func test_releasing_a_slider_saves_it_and_previews_on_its_bus() -> void:
	var menu: SettingsMenu = Controls.settings_menu
	menu._sliders["narration"].value = 0.6
	menu._sliders["narration"].drag_ended.emit(true)
	var loaded := GraphicsSettings.new()
	loaded.load_file(TMP)
	check_near(float(loaded.volumes["narration"]), 0.6, 0.001, "saved")
	check_near(float(loaded.volumes["music"]), 1.0, 0.001, "others full")
	for pair: Array in [["master", "SFX"], ["music", "Music"], ["sfx", "SFX"], ["narration", "Voice"],
			["radio", "Comms"], ["solkin", "Solkin"]]:
		check_eq(Audio.preview(pair[0]), pair[1], pair[0] + " preview")
	check(Audio.preview_stream("narration") != null, "a spoken sample")
	check(Audio.preview_stream("radio") != Audio.preview_stream("narration"), "Houston's own")


func test_saved_volumes_apply_for_a_player_but_not_in_demo_or_autoplay() -> void:
	var g := GraphicsSettings.new()
	g.volumes["music"] = 0.25
	g.save_file(TMP)
	var loaded := GraphicsSettings.new()
	loaded.load_file(TMP)
	var music := AudioServer.get_bus_index("Music")
	AudioSettings.apply(AudioSettings.at_start(loaded.volumes, false))
	check_near(AudioServer.get_bus_volume_db(music), linear_to_db(0.25), 0.01, "a player's run")
	AudioSettings.apply(AudioSettings.at_start(loaded.volumes, true))
	check_near(AudioServer.get_bus_volume_db(music), 0.0, 0.01, "demo / autoplay")
	check_near(float(loaded.volumes["music"]), 0.25, 0.001, "the saved value is kept")


func test_the_splash_volume_slider_is_the_master_setting() -> void:
	var splash: Splash = load("res://scenes/Splash.tscn").instantiate()
	tree.root.add_child(splash)
	var s: HSlider = splash._settings.find_children("*", "HSlider", true, false)[0]
	s.value = 0.4
	s.drag_ended.emit(true)
	check_near(float(GraphicsSettings.current.volumes["master"]), 0.4, 0.001)
	check_near(Controls.settings_menu._sliders["master"].value, 0.4, 0.001, "the menu agrees")
	splash.free()
	Audio.music("")
