extends "res://tests/TestCase.gd"
## CB-003 hub integration step 2: BASE, UPGRADES and LOGISTICS from the hub, and
## the NEXT goal on the globe (WS-1).

var _globe: Globe
var _saved := {}
var _launched: Array = []


func before() -> void:
	_saved = SaveGame.snapshot()
	SaveGame.new_game()
	StoryDirector.on_event("landed")
	StoryDirector.set_flag(Buildings.OPEN_FLAG)
	StoryDirector.set_flag("base_intro_seen")
	StoryDirector.set_flag("logistics_intro_seen")
	GameState.buildings = {"return_launcher": 1}  # LOGISTICS shows
	_launched = []
	_globe = load("res://scenes/Globe.tscn").instantiate()
	_globe.launch.connect(func(site: String, kind: String) -> void: _launched.append([site, kind]))
	tree.root.add_child(_globe)


func after() -> void:
	_globe.free()
	SaveGame.restore(_saved)
	HUD.clear()


func _text() -> String:
	var out := ""
	for n: Node in _globe.find_children("*", "Control", true, false):
		if (n is Label or n is Button) and (n as Control).is_visible_in_tree():
			out += str(n.get("text")) + "\n"
	return out


func _press(tab: String) -> void:
	_globe.tabs.button(tab).pressed.emit()


func test_the_globe_page_shows_one_tab_row_and_the_next_goal() -> void:
	for tab: String in ["GLOBE", "BASE", "UPGRADES", "LOGISTICS", "LOADOUT"]:
		check_eq(_text().count(tab + "\n"), 1, tab)
	check("Drive a surface run" in _text())  # on the goal card


func test_base_opens_over_the_globe_and_closes_again() -> void:
	_press("base")
	check_eq(_globe.page, "base")
	check(_globe.page_node() != null and _globe.page_node().has_method("pick"), "the diorama")
	check_eq(_text().count("BASE\n"), 1, "still one tab row")
	_press("upgrades")
	_globe.page_node().ui._upgrades.select("item:prospector")
	check("Needs Workshop tier 1" in _text())
	check_eq(_globe.find_children("World", "SubViewport", true, false).size(), 1, "one base, not two")
	_press("globe")
	check_eq(_globe.page, "globe")
	check(_globe.page_node() == null)
	check("Choose a site" in _text())


func test_logistics_opens_the_shipments_panel() -> void:
	_press("logistics")
	check("EARTH LOGISTICS" in _text())
	check("Nothing in flight." in _text())
	check(not "Choose a site" in _text())


func test_the_globe_cannot_launch_from_under_a_page() -> void:
	_globe.select("deep_canyon")
	_press("base")
	var space := InputEventAction.new()
	space.action = "primary"
	space.pressed = true
	_globe.get_viewport().push_input(space)
	check_eq(_launched, [])
	check_eq(_globe.selected, "", "the briefing closed")


func test_loadout_takes_the_open_site_to_the_loadout() -> void:
	_press("loadout")
	check_eq(_launched, [["deep_canyon", "run"]])


func test_a_mouse_click_on_a_building_opens_its_card() -> void:
	_press("base")
	await tree.process_frame
	var base: Control = _globe.page_node()
	var at: Vector2 = BaseArt.PLOTS["command_hab"][0]
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = base.screen_of(BaseKit.at(at.x, at.y, BaseArt.PLOTS["command_hab"][3] * 0.7))
	base.get_viewport().push_input(click, true)
	check_eq(base.ui.selected, "command_hab")


## The panel listens to autoloads; closing it must leave nothing behind.
func test_a_closed_page_hears_nothing() -> void:
	_press("logistics")
	_press("globe")
	await tree.process_frame
	Shipments.shipment_arrived.emit({})
	Economy.changed.emit()
	_press("logistics")
	check("EARTH LOGISTICS" in _text())


## CB-005: the introduction rings the hub's own UPGRADES tab.
func test_the_base_introduction_rings_the_hubs_upgrades_tab() -> void:
	_press("base")
	await tree.process_frame
	var base: Control = _globe.page_node()
	check_eq(base._intro_rect("base_upgrades"), _globe.tabs.button("upgrades").get_global_rect())
	check(base._intro_rect("base_upgrades").has_area())
