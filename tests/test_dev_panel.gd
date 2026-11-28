extends "res://tests/TestCase.gd"
## Dev panel and the keys that work without the Fn row.

var _skips := 0


func before() -> void:
	Link.auto_step = false
	Link.dev_scale = 1.0
	Link.reset(2.0)
	_skips = 0
	Debug.skip_mission.connect(_on_skip)


func after() -> void:
	Debug.skip_mission.disconnect(_on_skip)
	Debug._panel.visible = false
	Link.dev_scale = 1.0
	Link.downlink_scale = 1.0
	GameState.camera_tier = 1
	Link.reset(0.0)
	Link.auto_step = true


func _on_skip() -> void:
	_skips += 1


func _key(code: Key, shift := false) -> InputEventKey:
	var k := InputEventKey.new()
	k.keycode = code
	k.physical_keycode = code
	k.pressed = true
	k.shift_pressed = shift
	return k


func test_minus_and_equals_step_the_delay_multiplier() -> void:
	Debug._input(_key(KEY_MINUS))
	check_near(Link.dev_scale, 0.9, 0.0001, "minus lowers by 0.1")
	check_near(Link.delay, 1.8, 0.0001, "effective delay follows")
	Debug._input(_key(KEY_EQUAL))
	Debug._input(_key(KEY_EQUAL))
	check_near(Link.dev_scale, 1.1, 0.0001, "equals raises by 0.1")
	for i in 30:
		Debug._input(_key(KEY_MINUS))
	check_near(Link.dev_scale, DevPanel.DEV_MIN, 0.0001, "clamped at the bottom")
	for i in 30:
		Debug._input(_key(KEY_EQUAL))
	check_near(Link.dev_scale, DevPanel.DEV_MAX, 0.0001, "clamped at the top")


func test_shift_enter_skips_but_plain_enter_does_not() -> void:
	Debug._input(_key(KEY_ENTER))
	check_eq(_skips, 0, "Enter alone is left to the game")
	Debug._input(_key(KEY_ENTER, true))
	check_eq(_skips, 1, "Shift+Enter skips, like F1")


func test_key_left_of_1_toggles_the_panel_on_us_and_uk_layouts() -> void:
	check(not Debug._panel.visible, "hidden by default")
	Debug._input(_key(KEY_QUOTELEFT))
	check(Debug._panel.visible, "` opens it")
	Debug._input(_key(KEY_SECTION))
	check(not Debug._panel.visible, "§ (UK MacBook) closes it")


func test_game_keys_pass_through() -> void:
	for code: Key in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SPACE, KEY_E, KEY_1, KEY_ENTER, KEY_ESCAPE]:
		var before_scale := Link.dev_scale
		var before_vis: bool = Debug._panel.visible
		Debug._input(_key(code))
		check_eq(Link.dev_scale, before_scale, "%s leaves the delay alone" % OS.get_keycode_string(code))
		check_eq(Debug._panel.visible, before_vis, "%s leaves the panel alone" % OS.get_keycode_string(code))
	check_eq(_skips, 0, "no game key skips")


func test_panel_never_takes_keyboard_focus() -> void:
	var controls := Debug._panel.find_children("*", "Control", true, false)
	check(controls.size() > 10, "panel built")
	for c in controls:
		if c is BaseButton or c is Range:
			check_eq((c as Control).focus_mode, Control.FOCUS_NONE, "%s takes no focus" % c.name)


func test_panel_controls_drive_the_game_state() -> void:
	var p: DevPanel = Debug._panel
	p._slider.value = 0.5
	check_near(Link.dev_scale, 0.5, 0.0001, "slider sets dev_scale")
	p._down_buttons[0.0].pressed.emit()
	check_near(Link.downlink_scale, 0.0, 0.0001, "return delay ×0")
	p._tier_buttons[3].pressed.emit()
	check_eq(GameState.camera_tier, 4, "camera Mk IV")
	p.visible = true
	p._process(0.0)
	check(p._delay_value.text.contains("1.0 s"), "shows the effective delay (%s)" % p._delay_value.text)
	check(p._status.text.contains("effective 1.00 s"), "status line (%s)" % p._status.text)


func test_panel_sits_above_every_screen() -> void:
	check(Debug._panel.layer > 20, "above Main's screens (20) and the HUD (10)")


## Listens like the story cards and the globe (ui_accept, non-exact match, so
## Shift+Enter would count): Shift+Enter must not also reach it.
class AcceptListener:
	extends Node
	var count := 0
	func _unhandled_input(event: InputEvent) -> void:
		if event.is_action_pressed("ui_accept"):
			count += 1


func test_shift_enter_is_consumed_before_cards_and_buttons() -> void:
	var listener := AcceptListener.new()
	tree.root.add_child(listener)
	var b := Button.new()
	tree.root.add_child(b)
	b.grab_focus()
	var pressed := [0]
	b.pressed.connect(func() -> void: pressed[0] += 1)
	tree.root.push_input(_key(KEY_ENTER, true))
	check_eq(_skips, 1, "Shift+Enter skipped once")
	check_eq(listener.count, 0, "a card's ui_accept never saw it (no double skip)")
	check_eq(pressed[0], 0, "a focused editor button never fired")
	tree.root.push_input(_key(KEY_ENTER))
	check_eq(listener.count, 1, "plain Enter still reaches the game")
	check_eq(_skips, 1, "and doesn't skip")
	listener.free()
	b.free()
