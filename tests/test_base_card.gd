extends "res://tests/TestCase.gd"
## CB-003 §1: the BASE view's card, Build button, stores and Houston line (WS-1).

var _saved := {}
var base: Control


func before() -> void:
	_saved = SaveGame.snapshot()
	SaveGame.new_game()
	Economy.from_dict({"iron": 500, "lumenite": 50, "ice": 50})
	StoryDirector.set_flag("unlocked_armoury")
	base = (load("res://base/Base.tscn") as PackedScene).instantiate()
	tree.root.add_child(base)


func after() -> void:
	base.free()
	SaveGame.restore(_saved)


func _text() -> String:
	var out := ""
	for l: Label in base.find_children("*", "Label", true, false):
		if l.is_visible_in_tree():
			out += l.text + "\n"
	return out


func test_every_building_has_a_plot_and_shows_its_state() -> void:
	for id: String in Buildings.ids():
		check(BaseArt.PLOTS.has(id), id + " has a plot")
	check_eq(base.world.state_of("command_hab"), "tier1")
	check_eq(base.world.state_of("armoury"), "empty")


func test_building_the_armoury_scaffolds_then_finishes_after_a_run() -> void:
	base.select("armoury")
	check("Rover cannon" in _text(), "what it unlocks")
	check("90" in _text(), "the cost")
	base.ui.build_button.pressed.emit()
	check_eq(base.world.state_of("armoury"), "scaffold")
	check(base.ui.build_button.disabled, "already building")
	check("Under construction" in _text())
	Buildings.complete_pending()
	check_eq(base.world.state_of("armoury"), "tier1")
	check("Armoury is built" in _text(), "Houston confirms")
	check(Buildings.unlocked("rover_cannon"))


func test_a_locked_upgrade_shows_the_exact_requirement() -> void:
	base.show_tab("upgrades")
	check("Prospector" in _text())
	check("Needs Workshop tier 1" in _text())


func test_a_click_on_a_building_opens_its_card() -> void:
	await tree.process_frame
	for id: String in ["command_hab", "armoury", "workshop", "refinery"]:
		var at: Vector2 = BaseArt.PLOTS[id][0]
		check_eq(base.pick(base.feed.project(BaseKit.at(at.x, at.y, BaseArt.PLOTS[id][3] * 0.7))), id)
	check_eq(base.pick(Vector2(5, 5)), "", "sky")


func test_the_story_gate_is_named_and_the_next_goal_shown() -> void:
	GameState.story.erase("unlocked_armoury")
	StoryDirector.on_event("landed")
	base.select("armoury")
	check(base.ui.build_button.disabled)
	check("Needs the story: chapter 3" in _text())
	check("NEXT: drive the story run" in _text())


func test_the_stores_and_shards_are_listed() -> void:
	GameState.echo_shards = 2
	base.ui.refresh()
	check("500" in _text() and "Echo shards 2" in _text(), _text())
