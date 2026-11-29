extends "res://tests/TestCase.gd"
## Music: Dunes of Tharsis in the tutorial (the launch), Beyond the Red everywhere else.


func test_tracks_are_in_the_project() -> void:
	check(ResourceLoader.exists(Audio.TUTORIAL_THEME), "tutorial theme imported")
	check(ResourceLoader.exists(Audio.SOUNDTRACK), "soundtrack imported")
	check(load(Audio.SOUNDTRACK) is AudioStreamMP3, "an MP3 stream")


func test_the_tutorial_has_its_own_theme_and_the_rest_share_the_soundtrack() -> void:
	check_eq(Audio.MUSIC_FILES["launch"], Audio.TUTORIAL_THEME, "launch = tutorial")
	for track: String in ["menu", "run", "mining", "landing", "dig"]:
		check_eq(Audio.MUSIC_FILES[track], Audio.SOUNDTRACK, track + " = soundtrack")


func test_music_remembers_the_track_and_stops_on_empty() -> void:
	Audio.music("menu")
	check_eq(Audio.music_track(), "menu", "menu")
	Audio.music("run")
	check_eq(Audio.music_track(), "run", "run")
	Audio.music("")
	check_eq(Audio.music_track(), "", "stopped")
