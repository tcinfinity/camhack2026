extends "res://tests/TestCase.gd"
## Review issue #173 findings 2, 4, 5 and 6, driven through Main (WS-1).

const Sieve := preload("res://data/Sieve.gd")

var _main: Node
var _demo := false
var _saved := {}


func before() -> void:
	_demo = GameState.demo_mode
	_saved = SaveGame.snapshot()
	GameState.demo_mode = false
	SaveGame.new_game()
	StoryDirector.set_flag(Buildings.OPEN_FLAG)
	StoryDirector.set_flag("base_intro_seen")
	_main = load("res://Main.tscn").instantiate()
	tree.root.add_child(_main)


func after() -> void:
	_main.queue_free()
	await _frames(1)
	GameState.demo_mode = _demo
	GameState.results = {}
	SaveGame.restore(_saved)
	Link.reset(0.0)
	HUD.clear()
	HUD.set_mode("")


func _frames(n: int) -> void:
	for i in n:
		await tree.process_frame


func _go(step: String) -> void:
	await _frames(3)
	_main._go(step)
	await _frames(3)


func _visible_text() -> String:
	var out := ""
	for n: Node in _main.find_children("*", "Control", true, false):
		if (n is Label or n is Button) and (n as Control).is_visible_in_tree():
			out += str(n.get("text")) + "\n"
	return out


# 2: --demo never moves the goal, so it must not show it once the run is done
func test_the_demo_hub_shows_no_stale_goal_after_the_run() -> void:
	GameState.demo_mode = true
	GameState.results["run"] = {"reason": "returned"}
	await _go("globe")
	check(not "NEXT:" in _visible_text(), "globe")
	_main._screen.show_page("base")
	await _frames(2)
	check(not "NEXT:" in _visible_text(), "base")


func test_normal_play_shows_the_next_goal() -> void:
	await _go("globe")
	check("Drive a surface run" in _visible_text())  # on the goal card


# 4: selecting a building must not leave the UPGRADES tab stuck
func test_the_upgrades_tab_ignores_building_selection() -> void:
	await _go("globe")
	var globe: Globe = _main._screen
	globe.show_page("upgrades")
	await _frames(2)
	var base: Control = globe.page_node()
	var right := InputEventAction.new()
	right.action = "move_right"
	right.pressed = true
	base.get_viewport().push_input(right)
	var at: Vector2 = BaseArt.PLOTS["command_hab"][0]
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = base.screen_of(BaseKit.at(at.x, at.y, BaseArt.PLOTS["command_hab"][3] * 0.7))
	base.get_viewport().push_input(click, true)
	check_eq(base.ui.tab, "upgrades", "still on upgrades")
	check_eq(base.ui.selected, "")
	globe.show_page("base")
	base.get_viewport().push_input(click, true)
	check_eq(base.ui.selected, "command_hab", "the base page still selects")


# 5: the loadout and the UPGRADES tab agree
func test_the_loadout_locks_what_has_no_building() -> void:
	Economy.from_dict({"iron": 500, "ice": 200, "lumenite": 50, "areite": 9})
	Loadout.set_chassis("prospector")  # picked, not paid for
	await _go("loadout")
	var screen: LoadoutScreen = _main._screen
	check(screen.button("chassis/prospector").disabled)
	check(screen.button("module/camera_mk2").disabled)
	check(not screen.button("module/shield").disabled, "no requirement")
	check("Needs Workshop tier 1" in _visible_text())
	check_eq(Loadout.chassis, Loadout.FREE_CHASSIS, "the locked pick is dropped")


func test_what_is_owned_stays_usable() -> void:
	Economy.from_dict({"iron": 500, "ice": 200, "lumenite": 50})
	Loadout.restore_garage({"chassis": ["prospector"], "modules": ["camera_mk2"]})
	Loadout.set_chassis("prospector")
	Loadout.toggle_module("camera_mk2")
	await _go("loadout")
	var screen: LoadoutScreen = _main._screen
	check(not screen.button("chassis/prospector").disabled)
	check(not screen.button("module/camera_mk2").disabled)
	check_eq(Loadout.chassis, "prospector")
	check_eq(Loadout.modules, ["camera_mk2"] as Array[String])


func test_a_built_workshop_unlocks_the_chassis() -> void:
	GameState.buildings = {"workshop": 1}
	await _go("loadout")
	check(not _main._screen.button("chassis/prospector").disabled)
	check(_main._screen.button("chassis/hauler").disabled)


# 6: the refinery's tiers do something
func test_results_sieve_at_the_refinery_tier() -> void:
	GameState.buildings = {"refinery": 2}
	GameState.results["run"] = {"reason": "returned", "site_id": "deep_canyon", "banked": 40}
	await _go("results:run")
	check_eq(_main._screen.refinery_tier, 2)
	check_eq(Economy.amount("iron"), Sieve.process(40, "deep_canyon", 2)["iron"])
	check(Economy.amount("iron") > Sieve.process(40, "deep_canyon", 0)["iron"], "more than unrefined")
