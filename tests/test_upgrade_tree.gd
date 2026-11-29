extends "res://tests/TestCase.gd"
## The UPGRADES tab as a graph: what each node's state is, what joins them and
## what its buy button does (base/UpgradeGraph.gd, base/UpgradeTree.gd).

const Graph := preload("res://base/UpgradeGraph.gd")

var _saved := {}


func before() -> void:
	_saved = SaveGame.snapshot()
	SaveGame.new_game()
	StoryDirector.set_flag(Buildings.OPEN_FLAG)


func after() -> void:
	SaveGame.restore(_saved)


func _node(key: String) -> Dictionary:
	return Graph.nodes().get(key, {})


func _rich() -> void:
	Economy.earn({"iron": 900, "ice": 900, "lumenite": 90, "areite": 9})


func test_every_tier_and_every_chassis_and_module_has_a_node() -> void:
	var nodes := Graph.nodes()
	for id: String in Buildings.ids():
		for i in (Buildings.info(id)["tiers"] as Array).size():
			check(nodes.has("%s:%d" % [id, i + 1]), "%s %d" % [id, i + 1])
	for table: String in ["chassis", "modules"]:
		for id: String in Loadout.table(table):
			check(nodes.has("item:" + id), id)
	for key: String in nodes:
		check(nodes[key]["column"] in Graph.COLUMNS, key + " has a column")


func test_built_next_and_later_tiers() -> void:
	GameState.buildings = {"workshop": 1}
	check_eq(_node("workshop:1")["state"], "owned")
	check_eq(_node("workshop:2")["state"], "available")
	check(not _node("workshop:2")["affordable"], "nothing in store")
	check_eq(_node("workshop:3")["state"], "locked")
	check_eq(_node("workshop:3")["reasons"], PackedStringArray(["Needs Workshop tier 2"]))
	_rich()
	check(_node("workshop:2")["affordable"])


func test_a_locked_node_lists_every_prerequisite_in_the_way() -> void:
	StoryDirector.set_flag("unlocked_armoury")
	GameState.buildings = {"armoury": 1, "sensor_mast": 1}
	var turret := _node("armoury:2")
	check_eq(turret["state"], "locked")
	check_eq(turret["reasons"], PackedStringArray(["Needs Sensor Mast tier 2"]))
	var relay := _node("comms_array:3")
	check_eq(relay["reasons"], PackedStringArray(["Needs Comms Array tier 2", "Needs Earth shipment: relay satellite"]))
	check_eq(relay["gate"], "earth")
	check(not relay["gate_met"])
	check_eq(_node("sensor_mast:2")["gate"], "story")


func test_a_full_hab_says_there_is_no_free_plot() -> void:
	_rich()
	GameState.buildings = {"comms_array": 1, "optics_lab": 1, "workshop": 1, "refinery": 1,
			"water_plant": 1, "sensor_mast": 1, "return_launcher": 1}
	check_eq(_node("defence_grid:1")["state"], "locked")
	check_eq(_node("defence_grid:1")["reasons"], PackedStringArray(["No free plot: upgrade the Command Hab"]))


func test_a_story_locked_building_is_an_unnamed_node() -> void:
	for key: String in ["armoury:1", "armoury:3", "item:rover_cannon", "greenhouse:1"]:
		var n := _node(key)
		check_eq(n["state"], "hidden", key)
		check_eq(n["name"], "?", key)
		check_eq(n["cost"], {}, key)
		var words := "%s %s" % [n["unlocks"], " ".join(n["reasons"])]
		check(not "Armoury" in words and "cannon" not in words and "Solkin" not in words, words)
	StoryDirector.set_flag("unlocked_armoury")
	check_eq(_node("armoury:1")["name"], "Armoury I")


func test_chassis_and_modules() -> void:
	check_eq(_node("item:scrap_bot")["state"], "owned")
	check_eq(_node("item:shield")["state"], "available")
	check_eq(_node("item:hauler")["state"], "locked")
	check_eq(_node("item:hauler")["reasons"], PackedStringArray(["Needs Workshop tier 2"]))
	check_eq(_node("item:hauler")["column"], "workshop")
	check_eq(_node("item:hauler")["level"], 2)
	Loadout.restore_garage({"chassis": ["hauler"]})
	check_eq(_node("item:hauler")["state"], "owned")


func test_edges_join_tiers_items_and_cross_requirements() -> void:
	var edges := Graph.edges()
	for e: Array in [["workshop:1", "workshop:2", false], ["workshop:2", "item:hauler", false],
			["sensor_mast:2", "armoury:2", true], ["water_plant:3", "armoury:3", true],
			["sensor_mast:2", "item:auto_turret", true], ["armoury:2", "item:auto_turret", false]]:
		check({"from": e[0], "to": e[1], "cross": e[2]} in edges, str(e))


func test_buying_a_tier_builds_it() -> void:
	check(not Graph.buy("workshop:1"), "cannot pay")
	_rich()
	check(not Graph.buy("workshop:2"), "not the next tier")
	check(Graph.buy("workshop:1"))
	check_eq(_node("workshop:1")["state"], "owned" if Buildings.pending().is_empty() else "building")
	check_eq(Economy.amount("iron"), 870)


func test_buying_an_item_owns_it_and_leaves_the_loadout_picks_alone() -> void:
	_rich()
	GameState.buildings = {"workshop": 1}
	Loadout.toggle_module("battery")
	check(Graph.buy("item:prospector"))
	check(Loadout.owns("prospector"))
	check(not Loadout.owns("battery"), "only what was bought")
	check_eq(Loadout.chassis, Loadout.FREE_CHASSIS)
	check_eq(Loadout.modules, ["battery"] as Array[String])
	check_eq(Economy.amount("iron"), 870)
	check(not Graph.buy("item:prospector"), "once")
	check(not Graph.buy("item:hauler"), "locked")


# --- the tab ------------------------------------------------------------------

func _tab() -> Control:
	var tab: Control = load("res://base/UpgradeTree.gd").new()
	tree.root.add_child(tab)
	tab.visible = true
	tab.refresh()
	# a screen another test left behind may hold focus, which takes the arrows
	tree.root.gui_release_focus()
	return tab


func _shown(tab: Control) -> String:
	var out := ""
	for n: Node in tab.find_children("*", "Control", true, false):
		if (n is Label or n is Button) and (n as Control).is_visible_in_tree():
			out += str(n.get("text")) + "\n"
	return out


func _key(tab: Control, action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	tab.get_viewport().push_input(event)


func test_selecting_a_locked_node_shows_why_and_disables_buying() -> void:
	var tab := _tab()
	tab.select("item:hauler")
	check("Needs Workshop tier 2" in _shown(tab), _shown(tab))
	check(tab.buy_button.disabled)
	tab.free()


func test_the_shortfall_is_spelled_out() -> void:
	Economy.earn({"iron": 10})
	var tab := _tab()
	tab.select("workshop:1")
	check("Need 20 more iron" in _shown(tab), _shown(tab))
	check(tab.buy_button.disabled)
	tab.free()


func test_the_buy_button_and_the_keyboard_buy_the_selection() -> void:
	_rich()
	var tab := _tab()
	tab.select("workshop:1")
	check(not tab.buy_button.disabled)
	tab.buy_button.pressed.emit()
	check(Buildings.tier("workshop") == 1 or not Buildings.pending().is_empty(), "built")
	tab.select("item:shield")
	_key(tab, "ui_accept")
	check(Loadout.owns("shield"))
	tab.free()


func test_the_arrows_walk_the_graph() -> void:
	var tab := _tab()
	tab.select("workshop:1")
	_key(tab, "ui_right")
	check(tab.selected != "workshop:1", "moved")
	tab.select("comms_array:1")
	_key(tab, "ui_down")
	check_eq(tab.selected, "comms_array:2")
	_key(tab, "ui_up")
	check_eq(tab.selected, "comms_array:1")
	tab.visible = false
	_key(tab, "ui_down")
	check_eq(tab.selected, "comms_array:1", "a hidden tab takes no keys")
	tab.free()


func test_a_hidden_building_is_not_named_anywhere_on_the_tab() -> void:
	var tab := _tab()
	tab.select("armoury:1")
	var words := _shown(tab)
	check("Armoury" not in words and "cannon" not in words and "Greenhouse" not in words, words)
	tab.free()


## Through the hub, where the base view and the tab row share the screen.
func test_a_mouse_click_on_a_node_selects_it_in_the_hub() -> void:
	var globe: Globe = load("res://scenes/Globe.tscn").instantiate()
	tree.root.add_child(globe)
	globe.show_page("upgrades")
	await tree.process_frame
	await tree.process_frame
	var tab: Control = globe.page_node().ui._upgrades
	var node: Control = tab.find_child("item_hauler", true, false)
	for down: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.position = node.get_global_rect().get_center()
		tab.get_viewport().push_input(click, true)
	check_eq(tab.selected, "item:hauler")
	globe.free()
	HUD.clear()
