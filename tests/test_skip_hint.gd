extends "res://tests/TestCase.gd"
## One skip key (plain Enter; Shift+Enter stays the dev skip) and one hint for it
## on everything that can be skipped.

const Hint := preload("res://hud/SkipHint.gd")

var _story := {}
var _nodes: Array[Node] = []


func before() -> void:
	_story = GameState.story.duplicate(true)


## The runner does not await this, so nothing here waits a frame.
func after() -> void:
	for n in _nodes:
		if is_instance_valid(n):
			if n is CutscenePlayer:
				n.skip()
			else:
				n.queue_free()
	GameState.story = _story
	tree.paused = false


func _key(code: Key, shift := false, pressed := true, echo := false) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.shift_pressed = shift
	ev.pressed = pressed
	ev.echo = echo
	return ev


func _add(n: Node) -> Node:
	_nodes.append(n)
	tree.root.add_child(n)
	return n


func test_only_a_plain_enter_press_skips() -> void:
	check(Hint.pressed(_key(KEY_ENTER)), "Enter")
	check(Hint.pressed(_key(KEY_KP_ENTER)), "keypad Enter")
	check(not Hint.pressed(_key(KEY_SPACE)), "not Space")
	check(not Hint.pressed(_key(KEY_ENTER, true)), "Shift+Enter is the dev skip")
	check(not Hint.pressed(_key(KEY_ENTER, false, false)), "not the release")
	check(not Hint.pressed(_key(KEY_ENTER, false, true, true)), "not a held key")


func test_the_hint_fades_in_after_a_second_and_out_when_it_cannot_skip() -> void:
	var hint: Hint = _add(Hint.new())
	hint.set_process(false)
	hint.can_skip = true
	hint.advance(0.9)
	check_eq(hint.modulate.a, 0.0, "not yet")
	hint.advance(0.2)
	check(hint.modulate.a > 0.0 and hint.modulate.a < 1.0, "fading in")
	hint.advance(1.0)
	check_eq(hint.modulate.a, 1.0, "there")
	hint.can_skip = false
	hint.advance(1.0)
	check_eq(hint.modulate.a, 0.0, "gone")


func test_the_hint_sits_bottom_right_clear_of_the_subtitles() -> void:
	var hint: Hint = _add(Hint.new())
	var screen := hint.get_viewport_rect().size
	var r := hint.get_global_rect()
	check(r.end.x <= screen.x - HudStyle.INSET + 1.0 and r.position.x > screen.x * 0.5 + 400.0,
			"right of the 700 px subtitle column: %s" % r)
	check(r.end.y <= screen.y - 64.0, "above the bottom HUD text")
	check(r.position.y > screen.y * 0.75, "at the bottom")


func _cutscene() -> CutscenePlayer:
	var p := CutscenePlayer.new()
	p.setup("t", CutsceneScript.new({"duration": 9.0, "skippable": true}))
	p.auto_step = false
	_add(p)
	p.advance(3.0)
	return p


func test_space_does_not_skip_a_cutscene_and_enter_does() -> void:
	var p := _cutscene()
	var done: Array[String] = []
	p.finished.connect(func(id: String) -> void: done.append(id))
	check_eq(p.find_children("*", "SkipHint", true, false).size(), 1, "the shared hint")
	var space := _key(KEY_SPACE)
	p._input(space)
	p._input(_key(KEY_ENTER, true))
	check(done.is_empty(), "neither Space nor the dev chord")
	p._input(_key(KEY_ENTER))
	check_eq(done, ["t"] as Array[String])


func test_a_first_viewing_that_cannot_be_skipped_shows_no_hint() -> void:
	var p := CutscenePlayer.new()
	p.setup("t2", CutsceneScript.new({"duration": 9.0}))
	p.auto_step = false
	_add(p)
	p.advance(3.0)
	var hint: Hint = p.find_children("*", "SkipHint", true, false)[0]
	check(not hint.can_skip)


func test_a_story_card_continues_on_enter_only() -> void:
	var card := StoryCard.new()
	card.setup("TEST", "", "after_launch")
	_add(card)
	var went: Array[bool] = []
	card.continued.connect(func() -> void: went.append(true))
	check_eq(card.find_children("*", "SkipHint", true, false).size(), 1, "the shared hint")
	for i in 2:
		card._unhandled_input(_key(KEY_SPACE))
	check(went.is_empty(), "Space does nothing")
	card._unhandled_input(_key(KEY_ENTER))
	check(went.is_empty(), "the first Enter shows every line")
	card._unhandled_input(_key(KEY_ENTER))
	check_eq(went.size(), 1, "the next continues")
