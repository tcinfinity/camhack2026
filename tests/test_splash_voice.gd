extends "res://tests/TestCase.gd"
## The game opens on music alone: the tagline is shown, not said.


func after() -> void:
	Audio.stop_voice()
	Audio.music("")


func test_the_splash_plays_music_and_says_nothing() -> void:
	Audio.stop_voice()
	var splash: Splash = load("res://scenes/Splash.tscn").instantiate()
	tree.root.add_child(splash)
	check_eq(Audio.voice_line(), "", "no voice line")
	check(not Audio.is_speaking(), "nobody speaking")
	check_eq(Audio.music_track(), "menu", "the music still plays")
	var shown := splash.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
	check(StoryText.text("titles", "tagline") in shown, "the tagline is still on screen")
	splash.free()
