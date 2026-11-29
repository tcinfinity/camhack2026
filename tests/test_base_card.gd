extends "res://tests/TestCase.gd"
## CB-003 §1, CB-005: the BASE view's plot tags, the fan of buildings, the
## hologram, the lumenite gate and the introduction.

const BaseScript := preload("res://base/Base.gd")

var _saved := {}
var base: Control


func before() -> void:
	_saved = SaveGame.snapshot()
	SaveGame.new_game()
	Economy.from_dict({"iron": 500, "lumenite": 50, "ice": 50})
	StoryDirector.set_flag("unlocked_armoury")
	StoryDirector.set_flag(BaseScript.INTRO_SEEN)
	_open_base()


func after() -> void:
	base.free()
	tree.paused = false
	SaveGame.restore(_saved)


func _open_base() -> void:
	base = (load("res://base/Base.tscn") as PackedScene).instantiate()
	tree.root.add_child(base)


func _reopen() -> void:
	base.free()
	_open_base()


func _text() -> String:
	var out := ""
	for l: Label in base.find_children("*", "Label", true, false):
		if l.is_visible_in_tree():
			out += l.text + "\n"
	return out


func _icons() -> Array:
	return base.find_children("*", "Control", true, false).filter(
			func(n: Node) -> bool: return n is ResourceIcon and n.is_visible_in_tree()).map(
			func(n: ResourceIcon) -> String: return n.id)


func _key(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	base.get_viewport().push_input(event)


func test_every_building_has_a_plot_and_shows_its_state() -> void:
	for id: String in Buildings.ids():
		check(BaseArt.PLOTS.has(id), id + " has a plot")
	check_eq(base.world.state_of("command_hab"), "tier1")
	check_eq(base.world.state_of("armoury"), "empty")


func test_an_empty_plot_is_lit_and_offers_a_build_button() -> void:
	base.select("workshop")
	check_eq(base.world.highlighted, "workshop")
	check("Empty plot" in _text() and "3 buildings fit here" in _text(), _text())
	check(base.ui.build_button.is_visible_in_tree())
	check_eq(base.world.previewed, "", "no hologram until BUILD")


func test_build_fans_out_what_fits_with_icon_costs_and_a_hologram() -> void:
	base.select("workshop")
	base.ui.build_button.pressed.emit()
	check(base.ui.menu_open)
	check_eq(base.ui.cards.size(), 3)
	for wanted: String in ["Workshop", "Refinery", "Armoury",
			"Prospector chassis and the trench shovel", "30"]:
		check(wanted in _text(), wanted)
	check("iron" in _icons() and "lumenite" in _icons(), str(_icons()))
	check_eq(base.world.previewed, "workshop:1:workshop")
	check(base.world.find_child("Preview", true, false) != null)


func test_the_fan_cycles_until_one_is_picked() -> void:
	base.select("workshop")
	base.ui.open_menu()
	base.ui._process(base.ui.CYCLE_S)
	check_eq(base.ui.preview_id(), base.ui.choices[1])
	base.ui.cards[2].mouse_entered.emit()
	base.ui._process(base.ui.CYCLE_S)
	check_eq(base.ui.preview_id(), base.ui.choices[2], "stays on the pick")


func test_confirming_builds_the_pick_on_that_plot_at_once() -> void:
	base.select("workshop")
	base.ui.open_menu()
	base.ui.choose(base.ui.choices.find("armoury"))
	base.ui.confirm_button.pressed.emit()
	check(not base.ui.menu_open)
	check_eq(base.world.previewed, "")
	check_eq(Buildings.on_plot("workshop"), "armoury")
	check_eq(base.world.state_of("workshop"), "tier1")
	check("Armoury is built" in _text(), "Houston confirms")
	check(Buildings.unlocked("rover_cannon"))


func test_a_built_building_offers_its_next_tier_the_same_way() -> void:
	GameState.buildings["workshop"] = 1
	base.refresh()
	base.select("workshop")
	check_eq(base.ui.build_button.text, "UPGRADE")
	base.ui.open_menu()
	check_eq(base.ui.cards.size(), 1)
	check("Hauler chassis and ice tyres" in _text(), _text())
	check_eq(base.world.previewed, "workshop:2:workshop")


func test_keys_walk_the_plots_and_the_fan() -> void:
	base.select("command_hab")
	_key("move_right")
	check_eq(base.ui.selected, Buildings.ids()[1])
	base.select("workshop")
	_key("primary")
	check(base.ui.menu_open, "accept presses BUILD")
	_key("move_right")
	check_eq(base.ui.focus, 1)
	_key("ui_cancel")
	check(not base.ui.menu_open)
	_key("primary")
	_key("primary")
	check(Buildings.on_plot("workshop") != "", "accept again confirms")


func test_a_story_locked_building_is_not_on_the_menu_until_the_story_opens_it() -> void:
	GameState.story.erase("unlocked_armoury")
	base.select("workshop")
	check("2 buildings fit here" in _text(), _text())
	base.ui.open_menu()
	check_eq(base.ui.choices, ["workshop", "refinery"] as Array[String])
	check("Armoury" not in _text() and "Greenhouse" not in _text(), _text())
	base.ui.close_menu()
	StoryDirector.set_flag("unlocked_armoury")
	base.ui.open_menu()
	check("armoury" in base.ui.choices and "greenhouse" not in base.ui.choices, str(base.ui.choices))


func test_a_tier_lock_on_a_standing_building_shows_its_reason() -> void:
	GameState.buildings["armoury"] = 1
	base.refresh()
	base.select("armoury")
	base.ui.open_menu()
	check(base.ui.confirm_button.disabled)
	check("Needs Sensor Mast tier 2" in _text(), _text())


func test_before_lumenite_the_base_is_bare_with_a_hint_and_no_upgrades() -> void:
	SaveGame.new_game()
	Economy.from_dict({"iron": 500})
	_reopen()
	base.select("workshop")
	check(not base.ui.tag.visible)
	check_eq(base.world.highlighted, "")
	check(not base.ui.tabs.button("upgrades").visible)
	check(StoryText.text("radio", "base_locked") in _text(), _text())
	base.show_tab("upgrades")
	check_eq(base.ui.tab, "base")


func test_the_first_visit_after_lumenite_is_introduced_once() -> void:
	GameState.story.erase(BaseScript.INTRO_SEEN)
	_reopen()
	for i in 5:
		await tree.process_frame
	check(base.teach != null and base.teach.is_active(), "the introduction")
	check(tree.paused)
	var rung: Array = []
	while base.teach.is_active():
		rung.append(base.teach.element())
		check(base._intro_rect(base.teach.element()).has_area(), base.teach.element() + " is ringed")
		base.teach.proceed()
	check_eq(rung, ["base_plot", "base_build", "base_upgrades"])
	check(not tree.paused)
	_reopen()
	for i in 5:
		await tree.process_frame
	check(base.teach == null, "once")


func test_leaving_mid_introduction_unpauses() -> void:
	GameState.story.erase(BaseScript.INTRO_SEEN)
	_reopen()
	for i in 5:
		await tree.process_frame
	_reopen()
	check(not tree.paused)


func test_a_locked_upgrade_shows_the_exact_requirement() -> void:
	base.show_tab("upgrades")
	base.ui._upgrades.select("item:prospector")
	check("Prospector" in _text())
	check("Needs Workshop tier 1" in _text())


func test_a_click_on_a_plot_points_at_it() -> void:
	await tree.process_frame
	for id: String in ["command_hab", "armoury", "workshop", "refinery"]:
		var at: Vector2 = BaseArt.PLOTS[id][0]
		var height: float = BaseArt.PLOTS[id][3] if Buildings.on_plot(id) != "" else 2.0
		check_eq(base.pick(base.screen_of(BaseKit.at(at.x, at.y, height * 0.7))), id)
	check_eq(base.pick(Vector2(5, 5)), "", "sky")


## The greenhouse plot's centre, read off a 1600x900 capture.
func test_the_screen_position_of_a_plot_matches_the_picture() -> void:
	var at: Vector2 = BaseArt.PLOTS["greenhouse"][0]
	var uv: Vector2 = base.world.screen_uv(BaseKit.at(at.x, at.y, 0.0), Vector2(1600, 900))
	check_near(uv.x * 1600.0, 772.0, 14.0, "x")
	check_near(uv.y * 900.0, 692.0, 8.0, "y")


func test_the_stores_and_shards_are_listed() -> void:
	GameState.echo_shards = 2
	base.ui.refresh()
	check("500" in _text() and "Echo shards 2" in _text(), _text())
