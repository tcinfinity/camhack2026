extends "res://tests/TestCase.gd"
## The Esc settings menu: pause, apply, save and load (GraphicsSettings).

const TMP := "user://test_settings.cfg"

var _saved: Dictionary
var _save_path := ""


func before() -> void:
	var g := GraphicsSettings.current
	_saved = {"quality": g.quality, "render_scale": g.render_scale, "display": g.display,
		"vsync": g.vsync, "max_fps": g.max_fps, "show_fps": g.show_fps}
	_save_path = Controls.settings_menu.save_path
	Controls.settings_menu.save_path = TMP


func after() -> void:
	var g := GraphicsSettings.current
	for k: String in _saved:
		g.set(k, _saved[k])
	g.apply(tree)
	Controls.settings_menu.close()
	Controls.settings_menu.save_path = _save_path
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))


func test_the_menu_exists_in_every_scene_and_starts_closed() -> void:
	check(Controls.settings_menu != null, "Controls made the menu")
	check(not Controls.settings_menu.is_open(), "closed at start")


func test_esc_pauses_and_esc_again_resumes() -> void:
	var menu: SettingsMenu = Controls.settings_menu
	check(not tree.paused, "running before")
	var esc := InputEventAction.new()
	esc.action = "ui_cancel"
	esc.pressed = true
	menu._unhandled_input(esc)
	check(menu.is_open(), "Esc opens")
	check(tree.paused, "and pauses the game")
	menu._unhandled_input(esc)
	check(not menu.is_open(), "Esc again closes")
	check(not tree.paused, "and resumes")


func _esc(pressed := true) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = KEY_ESCAPE
	e.physical_keycode = KEY_ESCAPE
	e.pressed = pressed
	return e


## The real key through the window's input pipeline, with a focused button in
## the game (the splash menu), not just the method call.
func test_the_escape_key_opens_and_closes_through_the_viewport() -> void:
	var menu: SettingsMenu = Controls.settings_menu
	var b := Button.new()
	tree.root.add_child(b)
	b.grab_focus()
	tree.root.push_input(_esc())
	tree.root.push_input(_esc(false))
	check(menu.is_open(), "Esc opens over a focused game button")
	check(tree.paused, "paused")
	tree.root.push_input(_esc())
	tree.root.push_input(_esc(false))
	check(not menu.is_open(), "Esc closes")
	check(not tree.paused, "resumed")
	await tree.process_frame
	check(b.has_focus(), "the game's button gets its focus back")
	b.free()


## Like the globe closing a briefing: a scene that handles Esc itself wins.
class EscListener:
	extends Node
	var count := 0
	func _unhandled_input(event: InputEvent) -> void:
		if event.is_action_pressed("ui_cancel"):
			count += 1
			get_viewport().set_input_as_handled()


func test_a_scene_that_uses_esc_itself_keeps_it() -> void:
	var listener := EscListener.new()
	tree.root.add_child(listener)
	tree.root.push_input(_esc())
	check_eq(listener.count, 1, "the scene got Esc")
	check(not Controls.settings_menu.is_open(), "and the menu stayed shut")
	listener.free()
	tree.root.push_input(_esc())
	check(Controls.settings_menu.is_open(), "the next Esc (nothing else wants it) opens the menu")


func test_dropdowns_work_while_the_game_is_paused() -> void:
	var menu: SettingsMenu = Controls.settings_menu
	menu.open()
	for id: String in menu._rows:
		var b: OptionButton = menu._rows[id]
		check(b.can_process(), "%s dropdown takes input while paused" % id)
		check(b.get_popup().can_process(), "%s list takes input while paused" % id)
	var fps: OptionButton = menu._rows["max_fps"]
	fps.show_popup()
	check(fps.get_popup().visible, "the list opens")
	fps.get_popup().hide()
	menu.close()


func test_the_menu_draws_above_every_screen_and_takes_the_clicks() -> void:
	var menu: SettingsMenu = Controls.settings_menu
	check(menu.layer > Debug._panel.layer, "above the dev panel, Main's screens and the HUD")
	check_eq(menu._root.mouse_filter, Control.MOUSE_FILTER_STOP, "clicks never reach the paused game")


func test_the_esc_hint_sits_top_left_above_the_hud() -> void:
	var menu: SettingsMenu = Controls.settings_menu
	var hint := menu.hint
	check(hint != null and hint.visible, "shown while playing")
	var words := ""
	for l: Node in hint.find_children("*", "Label", true, false):
		words += (l as Label).text.to_upper() + " "
	check(words.contains("ESC") and words.contains("SETTINGS"), "says Esc for settings (%s)" % words)
	var r := Rect2(hint.position, hint.get_combined_minimum_size())
	check_near(r.position.x, HudStyle.INSET, 0.5, "at the HUD's left inset")
	check(r.end.y <= HUD.TOP, "ends above the link block (%.0f <= %.0f)" % [r.end.y, HUD.TOP])
	var link: Control = HUD._link_panel
	check(not r.intersects(link.get_global_rect()), "never covers the clocks and delay")
	check_eq(hint.mouse_filter, Control.MOUSE_FILTER_IGNORE, "never takes a click")
	menu.open()
	check(not hint.visible, "hidden while the menu is open")
	menu.close()
	check(hint.visible, "back after closing")


func test_closing_keeps_a_pause_that_was_already_there() -> void:
	tree.paused = true
	Controls.settings_menu.open()
	Controls.settings_menu.close()
	check(tree.paused, "still paused by whoever paused it")
	tree.paused = false


func test_max_fps_applies_at_once_and_is_saved() -> void:
	var menu: SettingsMenu = Controls.settings_menu
	menu.choose("max_fps", GraphicsSettings.FPS_CAPS.find(60))
	check_eq(Engine.max_fps, 60, "engine capped at 60")
	menu.choose("quality", 0)
	menu.choose("scale", 0)
	menu.choose("show_fps", 0)
	var loaded := GraphicsSettings.new()
	loaded.load_file(TMP)
	check_eq(loaded.max_fps, 60, "cap saved")
	check_eq(loaded.quality, 0, "quality saved")
	check_near(loaded.render_scale, GraphicsSettings.SCALES[0], 0.001, "scale saved")
	check(loaded.show_fps, "fps counter saved")
	menu.choose("max_fps", GraphicsSettings.FPS_CAPS.find(0))
	check_eq(Engine.max_fps, 0, "unlimited")


func test_resolution_scale_skips_the_low_res_feed() -> void:
	GraphicsSettings.current.render_scale = 0.5
	var feed := FeedView.new()
	tree.root.add_child(feed)
	feed.apply_tier(1)
	check_near(feed.world.scaling_3d_scale, 1.0, 0.001, "Mk I renders at its own 320x180")
	feed.apply_tier(4)
	check_near(feed.world.scaling_3d_scale, 0.5, 0.001, "Mk IV native view is scaled")
	check_eq(feed.world.scaling_3d_mode, Viewport.SCALING_3D_MODE_FSR, "with FSR upscaling")
	feed.free()


func test_a_missing_or_broken_file_keeps_the_defaults() -> void:
	var g := GraphicsSettings.new()
	g.load_file("user://no_such_settings.cfg")
	check_eq(g.quality, 2, "High by default")
	check_near(g.render_scale, 1.0, 0.001, "full resolution by default")
	check_eq(g.max_fps, 0, "no cap by default")
	check(g.vsync, "VSync on by default")
