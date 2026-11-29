extends "res://tests/TestCase.gd"
## The hub's gold goal card (base/GoalCard.gd): one on every hub page, HELP's
## steps, SHOW ME, the flash when a goal completes.

const Card := preload("res://base/GoalCard.gd")

var _saved := {}
var _demo := false
var globe: Globe


func before() -> void:
	_saved = SaveGame.snapshot()
	_demo = GameState.demo_mode
	GameState.demo_mode = false
	SaveGame.new_game()
	StoryDirector.on_event("landed")
	StoryDirector.set_flag(Buildings.OPEN_FLAG)
	StoryDirector.set_flag("base_intro_seen")


func after() -> void:
	if is_instance_valid(globe):
		globe.free()
	GameState.demo_mode = _demo
	SaveGame.restore(_saved)
	HUD.clear()


func _open() -> Control:
	globe = load("res://scenes/Globe.tscn").instantiate()
	tree.root.add_child(globe)
	await _frames(2)
	return _card()


func _frames(n: int) -> void:
	for i in n:
		await tree.process_frame


func _card() -> Control:
	var found := globe.find_children("*", "Control", true, false).filter(
			func(n: Node) -> bool: return n.get_script() == Card and not n.is_queued_for_deletion())
	check_eq(found.size(), 1, "one card in the hub")
	return found[0]


func _text(of: Node) -> String:
	var out := ""
	for n: Node in of.find_children("*", "Control", true, false):
		if (n is Label or n is Button) and (n as Control).is_visible_in_tree():
			out += str(n.get("text")) + "\n"
	return out


func test_the_card_is_on_every_hub_page_with_the_goal() -> void:
	var card: Control = await _open()
	for page: String in ["globe", "base", "upgrades", "logistics", "globe"]:
		globe.show_page(page)
		await _frames(2)
		card = _card()
		check(card.is_visible_in_tree(), page)
		check("Drive a surface run" in _text(card), page + ": " + _text(card))
		check_eq(card.get_index(), globe.get_child_count() - 1, page + ": on top")
		check(card.face.get_global_rect().end.x > globe.size.x - 60.0, page + ": at the right")
		check(card.face.position.y < 120.0, page + ": at the top")


func test_the_bottom_line_and_the_globe_title_no_longer_repeat_the_goal() -> void:
	await _open()
	check(not "NEXT:" in _text(globe), _text(globe))
	globe.show_page("base")
	await _frames(2)
	check(not "NEXT:" in _text(globe), _text(globe))


func test_help_opens_the_steps_and_closes_again() -> void:
	GameState.chapter = 3
	Economy.from_dict({"iron": 60, "ice": 30})
	var card: Control = await _open()
	check(not card.help.visible)
	card.help_button.pressed.emit()
	check(card.help.visible)
	for wanted: String in ["Build the Return Launcher", "point at an empty plot", "need 100 · have 60",
			"Short 40 iron", "Send a canister home"]:
		check(wanted in _text(card.help), wanted + " in " + _text(card.help))
	var cancel := InputEventAction.new()
	cancel.action = "ui_cancel"
	cancel.pressed = true
	card.get_viewport().push_input(cancel)
	check(not card.help.visible)


func test_show_me_opens_the_page_and_lights_the_plot() -> void:
	GameState.chapter = 3
	var card: Control = await _open()
	card.help_button.pressed.emit()
	var show: Button = card.help.find_children("*", "Button", true, false).filter(
			func(b: Button) -> bool: return b.text == "SHOW ME")[0]
	show.pressed.emit()
	await _frames(2)
	check_eq(globe.page, "base")
	check("return_launcher" in Buildings.options(globe.page_node().ui.selected),
			"lit: " + str(globe.page_node().ui.selected))
	check(not card.help.visible)


func test_a_completed_goal_flashes_and_gives_way_to_the_next() -> void:
	var card: Control = await _open()
	globe.free()
	StoryDirector.set_flag("surface_run_done")
	StoryDirector.on_event("run_finished")
	card = await _open()
	check(card.celebrating(), "the goal last shown is done")
	check("Goal complete" in _text(card), _text(card))
	check("Drive a surface run" in _text(card), "still the old one")
	card.advance(Card.CELEBRATE_S + 0.1)
	check(not card.celebrating())
	check("Drive 5 km in total" in _text(card), _text(card))
	globe.free()
	card = await _open()
	check(not card.celebrating(), "only once")


func test_a_goal_completing_while_the_hub_is_up_flashes_too() -> void:
	GameState.chapter = 3
	StoryDirector.set_flag("unlocked_armoury")
	var card: Control = await _open()
	GameState.chapter = 4
	card.advance(1.0)
	check(card.celebrating())


func test_no_card_in_the_demo() -> void:
	GameState.demo_mode = true
	var card: Control = await _open()
	check(not card.is_visible_in_tree())


func test_the_base_alone_has_a_card_too() -> void:
	var base: Control = load("res://base/Base.tscn").instantiate()
	tree.root.add_child(base)
	await _frames(2)
	var found := base.find_children("*", "Control", true, false).filter(
			func(n: Node) -> bool: return n.get_script() == Card)
	check_eq(found.size(), 1)
	check(found[0].is_visible_in_tree())
	base.free()
