extends "res://tests/TestCase.gd"
## The demo review's visible errors: the chase result text, the delay shown on
## the link panel, the bare demo end card, the after-launch card, the uplink
## queue and the settings hint.

const LinkPanelScript := preload("res://hud/LinkPanel.gd")
const UplinkQueueScript := preload("res://hud/UplinkQueue.gd")
const MainScript := preload("res://Main.gd")

var _demo := false
var _feed_delay := 0.0
var _nodes: Array[Node] = []


func before() -> void:
	_demo = GameState.demo_mode
	_feed_delay = Tuning.FEED_DELAY
	Link.auto_step = false
	Link.reset(0.0)


func after() -> void:
	for n in _nodes:
		n.free()
	GameState.demo_mode = _demo
	GameState.results.erase("chase")
	Tuning.FEED_DELAY = _feed_delay
	Link.reset(0.0)
	Link.auto_step = true


func _add(n: Node) -> Node:
	_nodes.append(n)
	tree.root.add_child(n)
	return n


func _text(n: Node) -> String:
	var parts := PackedStringArray()
	for l: Label in n.find_children("*", "Label", true, false):
		if l.is_visible_in_tree():
			parts.append(l.text)
	return "\n".join(parts)


func test_a_won_chase_says_the_echo_is_destroyed() -> void:
	GameState.results["chase"] = {"kind": "chase", "reason": "destroyed"}
	var screen: Control = load("res://scenes/Results.tscn").instantiate()
	screen.result = {"reason": "returned", "kind": "chase", "site_id": "deep_canyon", "banked": 0, "lost": 0}
	_add(screen)
	check("Echo destroyed" in _text(screen), "says what happened")
	check(not "got away" in _text(screen), "it did not just get away")


func test_with_a_live_feed_the_link_panel_shows_when_orders_arrive() -> void:
	Tuning.FEED_DELAY = 0.0
	Link.delay = 1.0
	var panel: Control = _add(LinkPanelScript.new())
	panel._process(0.0)
	check("SENT " in _text(panel), "sent time")
	check("ARRIVES +1.0 s" in _text(panel), "arrival")
	check(not "EARTH " in _text(panel), "no twin clock")


func test_with_a_late_feed_the_link_panel_keeps_both_clocks() -> void:
	Tuning.FEED_DELAY = 1.0
	Link.delay = 1.0
	var panel: Control = _add(LinkPanelScript.new())
	panel._process(0.0)
	check("EARTH " in _text(panel) and "SIGNAL " in _text(panel), "two clocks")


func test_the_demo_end_card_is_the_title_and_the_closing_lines() -> void:
	GameState.demo_mode = true
	var main: Node = MainScript.new()
	var card: Control = main._end_card()
	_add(card)
	main.free()
	var shown := _text(card)
	check("END OF TRANSMISSION" in shown, "title")
	for gone: String in ["MISSION TIME", "LAUNCH", "ORE CARRIED", "WALL CLOCK", "INCOMING"]:
		check(not gone in shown.to_upper().replace("END OF TRANSMISSION", ""), "no " + gone)
	for line in StoryCards.lines("end"):
		var found := false
		for l: Label in card.find_children("*", "Label", true, false):
			if l.text == line:
				found = true
				# LabelSettings is what draws: theme overrides are ignored beside it.
				check_eq(l.label_settings.font_size, MainScript.DEMO_END_LINE_SIZE, "larger")
		check(found, "closing line shown")


func test_the_after_launch_card_names_no_delay_figure() -> void:
	check(not "Delay" in " ".join(StoryCards.lines("after_launch")), "the HUD states the delay")


func test_the_uplink_queue_is_larger_in_the_demo_and_stays_bottom_left() -> void:
	GameState.demo_mode = true
	var queue: Control = _add(UplinkQueueScript.new())
	queue.size = Vector2(300.0, 200.0)
	queue._process(0.0)
	check_eq(queue.scale, Vector2.ONE * 1.4, "1.4x")
	check_eq(queue.pivot_offset, Vector2(0.0, 200.0), "grows up and right")
	queue.set_craft("LANDER")
	queue._process(0.0)
	check_eq(queue.scale, Vector2.ONE, "the landing's descent gauge sits where it would grow")
	GameState.demo_mode = false
	var normal: Control = _add(UplinkQueueScript.new())
	normal._process(0.0)
	check_eq(normal.scale, Vector2.ONE, "normal play unchanged")


func test_an_arrived_command_leaves_no_ghost_over_the_next_row() -> void:
	Link.delay = 1.0
	var queue: Control = _add(UplinkQueueScript.new())
	Link.send({"type": "jump"})
	Link.advance(0.5)
	Link.send({"type": "bank"})
	queue._process(0.016)
	Link.advance(0.6)
	queue._process(0.016)
	check_eq(queue._chips.size(), 1, "only the command still in flight has a row")


func test_the_settings_hint_is_hidden_in_the_demo() -> void:
	GameState.demo_mode = true
	Controls.settings_menu._process(0.0)
	check(not Controls.settings_menu.hint.visible, "hidden")
	Controls.settings_menu.open()
	Controls.settings_menu.close()
	Controls.settings_menu._process(0.0)
	check(not Controls.settings_menu.hint.visible, "still hidden after the menu")
	GameState.demo_mode = false
	Controls.settings_menu._process(0.0)
	check(Controls.settings_menu.hint.visible, "shown in normal play")
