extends "res://tests/TestCase.gd"
## M mutes everything and back, without touching the volume sliders; quitting
## asks first with a glitch flash, except when nobody is there to answer.

const TMP := "user://test_mute_settings.cfg"

var _menu: SettingsMenu
var _quits := 0
var _volumes := {}


func before() -> void:
	_menu = Controls.settings_menu
	_volumes = GraphicsSettings.current.volumes.duplicate()
	_menu.save_path = TMP
	_quits = 0
	_menu.quit_now = func() -> void: _quits += 1


func after() -> void:
	if _menu.is_muted():
		_menu.toggle_mute()
	_menu.close_quit_prompt()
	_menu.close()
	_menu.ask_before_quit = false
	_menu.quit_now = Callable()
	_menu.save_path = GraphicsSettings.PATH
	GraphicsSettings.current.volumes = _volumes
	AudioSettings.apply(_volumes)
	tree.paused = false
	if FileAccess.file_exists(TMP):
		DirAccess.remove_absolute(TMP)


func _master() -> int:
	return AudioServer.get_bus_index("Master")


func _key(code: Key, pressed := true) -> void:
	var k := InputEventKey.new()
	k.keycode = code
	k.physical_keycode = code
	k.pressed = pressed
	tree.root.push_input(k)


func _press(code: Key) -> void:
	_key(code)
	_key(code, false)


func test_m_mutes_everything_and_m_again_gives_the_players_volume_back() -> void:
	AudioSettings.set_channel("master", 0.6)
	var db := AudioServer.get_bus_volume_db(_master())
	_press(KEY_M)
	check(_menu.is_muted() and AudioServer.is_bus_mute(_master()), "muted")
	check_eq(_menu.mute_note(), "MUTED", "says so")
	_press(KEY_M)
	check(not _menu.is_muted() and not AudioServer.is_bus_mute(_master()), "sound on")
	check_eq(_menu.mute_note(), "SOUND ON", "says so")
	check_near(AudioServer.get_bus_volume_db(_master()), db, 0.01, "the player's level")
	check(not FileAccess.file_exists(TMP), "no setting saved")


func test_a_master_slider_at_zero_stays_silent_after_unmuting() -> void:
	AudioSettings.set_channel("master", 0.0)
	_menu.toggle_mute()
	_menu.toggle_mute()
	check(AudioServer.is_bus_mute(_master()), "still the player's zero")


func test_moving_the_master_slider_while_muted_keeps_it_muted() -> void:
	_menu.toggle_mute()
	_menu.set_volume("master", 0.8)
	check(AudioServer.is_bus_mute(_master()), "still muted")
	_menu.open()
	check_near((_menu._sliders["master"] as HSlider).value, 0.8, 0.01, "the slider shows the level, not 0")
	_menu.close()
	_menu.toggle_mute()
	check(not AudioServer.is_bus_mute(_master()), "sound on at the new level")


func test_m_types_into_a_text_field_instead() -> void:
	var field := LineEdit.new()
	tree.root.add_child(field)
	field.grab_focus()
	_press(KEY_M)
	check(not _menu.is_muted(), "not muted")
	field.free()


func test_unattended_quits_at_once() -> void:
	_menu.ask_before_quit = false
	_menu.request_quit()
	check_eq(_quits, 1, "no prompt")
	check(not _menu.quit_prompt_open(), "none shown")


func test_quit_asks_with_stay_first_and_esc_stays() -> void:
	_menu.ask_before_quit = true
	_menu.request_quit()
	check(_menu.quit_prompt_open() and tree.paused, "asks, game held")
	check_eq(_menu.quit_question(), "Are you sure you want to quit?")
	await tree.process_frame
	check(_menu.stay_quit_button.has_focus(), "Stay focused")
	_press(KEY_ESCAPE)
	check(not _menu.quit_prompt_open() and not tree.paused and _quits == 0, "Esc stays")
	check(not _menu.is_open(), "and opens no menu")


func test_quit_from_the_prompt_plays_out_then_quits() -> void:
	_menu.ask_before_quit = true
	_menu.request_quit()
	_menu.quit_button.pressed.emit()
	for i in 60:
		if _quits > 0:
			break
		await tree.process_frame
	check_eq(_quits, 1, "quit")


func test_the_window_close_asks_too() -> void:
	_menu.ask_before_quit = true
	check(not tree.auto_accept_quit, "the window waits for us")
	_menu.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	check(_menu.quit_prompt_open(), "asks")
	_menu.stay_quit_button.pressed.emit()
	check(not _menu.quit_prompt_open() and _quits == 0, "stays")


func test_the_esc_menu_and_the_splash_quit_through_the_prompt() -> void:
	_menu.ask_before_quit = true
	_menu.open()
	_menu.menu_quit_button.pressed.emit()
	check(_menu.quit_prompt_open(), "from the Esc menu")
	_menu.stay_quit_button.pressed.emit()
	check(_menu.is_open(), "back in the menu")
	_menu.close()
	var splash: Splash = load("res://scenes/Splash.tscn").instantiate()
	tree.root.add_child(splash)
	(splash._buttons["quit"] as Button).pressed.emit()
	check(_menu.quit_prompt_open(), "from the splash")
	_menu.stay_quit_button.pressed.emit()
	splash.free()
	check_eq(_quits, 0, "nothing quit")


func test_tests_and_unattended_runs_never_ask() -> void:
	check(not SettingsMenu.asks_before_quit(true, PackedStringArray()), "headless")
	for arg: String in ["--autoplay", "--soak", "--capture=out/a.png", "--write-movie"]:
		check(not SettingsMenu.asks_before_quit(false, PackedStringArray([arg])), arg)
	check(SettingsMenu.asks_before_quit(false, PackedStringArray(["--present"])), "a person")
