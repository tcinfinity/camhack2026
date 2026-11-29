extends "res://tests/TestCase.gd"
## Several save slots: the game in play keeps its slot, Load lists them all and
## New game picks one. Saves go to this process's scratch folder.

## The one save of before there were slots, as it lies on a player's disk.
const LEGACY := {"version": 4, "saved_at": 1.7e9, "economy": {"iron": 7}, "chapter": 3,
	"story": {"landed": true, "distance_m": 5200.0},
	"sites": {"deep_canyon": {"state": "explored", "explored": 1.0}}}

var _snap := {}
var _demo := false
var _slot := 1


func before() -> void:
	_snap = SaveGame.snapshot()
	_slot = SaveGame.current_slot
	_demo = GameState.demo_mode
	GameState.demo_mode = false
	_remove()
	SaveGame.current_slot = SaveGame.AUTO_SLOT
	SaveGame.new_game()


func after() -> void:
	_remove()
	GameState.demo_mode = _demo
	SaveGame.restore(_snap)
	SaveGame.current_slot = _slot


func _remove() -> void:
	for n in range(1, SaveGame.SLOTS + 1):
		for suffix: String in ["", ".tmp", ".bak", ".unreadable"]:
			if FileAccess.file_exists(SaveGame.path(n) + suffix):
				DirAccess.remove_absolute(SaveGame.path(n) + suffix)


func _write(slot: int, save: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(SaveGame.dir)
	var f := FileAccess.open(SaveGame.path(slot), FileAccess.WRITE)
	f.store_string(JSON.stringify(save))
	f.close()


## A save in `slot` holding `iron` iron.
func _game_in(slot: int, iron: int, saved_at := 1.7e9) -> void:
	var save := LEGACY.duplicate(true)
	save["economy"] = {"iron": iron}
	save["saved_at"] = saved_at
	_write(slot, save)


func _iron(slot: int) -> int:
	return int(SaveGame.slot_info(slot).get("economy", {}).get("iron", -1))


func test_the_game_autosaves_into_the_slot_it_was_loaded_from() -> void:
	_game_in(1, 7)
	_game_in(3, 30)
	check(SaveGame.load_slot(3), "loads")
	check_eq(SaveGame.current_slot, 3, "now in slot 3")
	Economy.earn({"iron": 1})
	SaveGame.autosave()
	check_eq([_iron(3), _iron(1)], [31, 7], "slot 3 written, slot 1 left alone")


func test_a_slot_that_does_not_load_does_not_become_the_current_one() -> void:
	_game_in(2, 5)
	SaveGame.load_slot(2)
	check(not SaveGame.load_slot(4), "empty")
	check_eq(SaveGame.current_slot, 2, "still slot 2")


func test_the_one_save_of_before_is_slot_1() -> void:
	_write(1, LEGACY)
	check_eq(SaveGame.latest_slot(), 1, "and the latest")
	check_eq(SaveGame.first_empty_slot(), 2, "the others are free")
	check(SaveGame.load_slot(1), "loads")
	check_eq([Economy.amount("iron"), GameState.chapter, SaveGame.current_slot], [7, 3, 1], "nothing lost")
	var info := SaveGame.slot_info(1)
	check_eq([info["chapter"], info["sites_explored"], info["distance_m"], info["play_s"]], [3, 1, 5200.0, 0.0], "summary")


func test_the_latest_slot_is_the_one_saved_last_that_loads() -> void:
	check_eq(SaveGame.latest_slot(), 0, "none yet")
	_game_in(2, 2, 2.0e9)
	_game_in(4, 4, 1.8e9)
	_write(5, {"version": 99, "saved_at": 3.0e9, "economy": {}})
	check_eq(SaveGame.latest_slot(), 2, "not one this game cannot load")


func test_the_first_empty_slot() -> void:
	for n in [1, 2, 4]:
		_game_in(n, n)
	check_eq(SaveGame.first_empty_slot(), 3, "the gap")
	_game_in(3, 3)
	_game_in(5, 5)
	check_eq(SaveGame.first_empty_slot(), 0, "all used")


func test_deleting_a_slot_removes_it_and_its_copies_only() -> void:
	_game_in(2, 2)
	_game_in(3, 3)
	SaveGame.load_slot(2)
	SaveGame.autosave()  # leaves a .bak
	SaveGame.delete_slot(2)
	check(not SaveGame.has_slot(2), "gone, backup and all")
	check_eq(SaveGame.status(2), "empty", "status")
	check_eq(_iron(3), 3, "the other is kept")


func test_play_time_counts_while_a_game_is_played_and_is_saved_with_it() -> void:
	await tree.process_frame
	await tree.create_timer(0.3).timeout
	SaveGame.autosave()
	var played: float = SaveGame.slot_info(1)["play_s"]
	check(played > 0.1, "counted: %s" % played)
	SaveGame.new_game()
	check_eq(SaveGame.play_s, 0.0, "a new game starts from nothing")
	SaveGame.load_slot(1)
	check_near(SaveGame.play_s, played, 0.001, "and a loaded one goes on")


# --- The splash --------------------------------------------------------------

func _splash(got: Array = []) -> Splash:
	var splash: Splash = load("res://scenes/Splash.tscn").instantiate()
	tree.root.add_child(splash)
	splash.new_game.connect(func() -> void: got.append("new"))
	splash.continue_game.connect(func() -> void: got.append("continue"))
	return splash


func _press(splash: Splash, id: String) -> void:
	(splash._buttons[id] as Button).pressed.emit()


func test_load_game_lists_the_autosave_and_every_slot() -> void:
	_game_in(1, 7, 1.7e9)
	var three := LEGACY.duplicate(true)
	three.merge({"saved_at": 1.8e9, "play_s": 4320.0}, true)
	_write(3, three)
	var splash := _splash()
	_press(splash, "load")
	check_eq(splash.listing(), "load", "the list is up")
	check(splash.row_text("auto").begins_with("slot 3"), "the autosave is the latest: " + splash.row_text("auto"))
	for part: String in ["chapter 3", "Not ours", "1/4 sites", "5.2 km", "1 h 12 min", "saved "]:
		check(part in splash.row_text("slot_3"), "slot 3 says %s: %s" % [part, splash.row_text("slot_3")])
	check(not "min" in splash.row_text("slot_1"), "no play time is made up for an old save")
	for n in [2, 4, 5]:
		check_eq(splash.row_text("slot_%d" % n), "empty", "slot %d" % n)
		check(splash._buttons["slot_%d" % n].disabled, "nothing to load in %d" % n)
		check(not splash._buttons.has("delete_%d" % n), "nor to delete")
	_press(splash, "back")
	check_eq(splash.listing(), "", "back at the menu")
	splash.free()


func test_loading_a_slot_from_the_list_plays_on_in_it() -> void:
	_game_in(1, 7, 1.8e9)
	_game_in(3, 30, 1.7e9)
	var got := []
	var splash := _splash(got)
	_press(splash, "load")
	_press(splash, "slot_3")
	check_eq(got, ["continue"], "on to the hub")
	check_eq([Economy.amount("iron"), SaveGame.current_slot], [30, 3], "slot 3")
	splash.free()


func test_the_autosave_row_loads_the_latest() -> void:
	_game_in(1, 7, 1.7e9)
	_game_in(2, 20, 1.8e9)
	var got := []
	var splash := _splash(got)
	_press(splash, "load")
	_press(splash, "auto")
	check_eq([got, Economy.amount("iron"), SaveGame.current_slot], [["continue"], 20, 2], "the latest")
	splash.free()


func test_new_game_takes_the_first_empty_slot_by_default() -> void:
	_game_in(1, 7)
	var got := []
	var splash := _splash(got)
	_press(splash, "new")
	check_eq([splash.listing(), got], ["new", []], "asks which slot")
	await tree.process_frame
	await tree.process_frame
	check(splash._buttons["slot_2"].has_focus(), "the first empty one")
	_press(splash, "slot_2")
	check_eq([got, SaveGame.current_slot, splash.asking()], [["new"], 2, false], "no confirm for an empty slot")
	check_eq(Economy.amount("iron"), 0, "fresh")
	check(not SaveGame.has_slot(2), "written only once it reaches the hub")
	splash.free()


func test_new_game_over_a_used_slot_asks_first() -> void:
	_game_in(1, 7)
	_game_in(2, 20)
	var got := []
	var splash := _splash(got)
	_press(splash, "new")
	_press(splash, "slot_2")
	check_eq([splash.asking(), got], [true, []], "confirm")
	_press(splash, "keep")
	check_eq([splash.asking(), splash.listing()], [false, "new"], "back to the slots")
	_press(splash, "slot_2")
	_press(splash, "replace")
	check_eq([got, SaveGame.current_slot], [["new"], 2], "starts in slot 2")
	check_eq([_iron(1), _iron(2)], [7, 20], "nothing touched yet")
	splash.free()


func test_deleting_from_the_list_asks_first() -> void:
	_game_in(1, 7, 1.7e9)
	_game_in(2, 20, 1.8e9)
	var splash := _splash()
	_press(splash, "load")
	_press(splash, "delete_2")
	check(splash.asking(), "confirm")
	_press(splash, "keep")
	check(SaveGame.has_slot(2) and splash.listing() == "load", "kept")
	_press(splash, "delete_2")
	_press(splash, "replace")
	check(not SaveGame.has_slot(2), "deleted")
	check_eq([splash.listing(), splash.row_text("slot_2")], ["load", "empty"], "the list shows it gone")
	check(splash.row_text("auto").begins_with("slot 1"), "and the autosave moves back")
	_press(splash, "delete_1")
	_press(splash, "replace")
	check_eq(splash.listing(), "", "nothing left to load: the menu")
	check(splash._buttons["load"].disabled, "Load off")
	check_eq(splash.note(), "no saved game yet", "note")
	splash.free()


func test_a_slot_that_cannot_be_loaded_says_so_and_can_be_deleted() -> void:
	_game_in(1, 7)
	_write(2, {"version": 99, "economy": {}})
	var splash := _splash()
	_press(splash, "load")
	check_eq(splash.row_text("slot_2"), StoryText.text("titles", "save_newer"), "says why")
	check(splash._buttons["slot_2"].disabled, "no load")
	check(splash._buttons.has("delete_2"), "but can be cleared")
	splash.free()


func test_the_demo_is_never_asked_for_a_slot() -> void:
	_game_in(1, 7)
	GameState.demo_mode = true
	var got := []
	var splash := _splash(got)
	_press(splash, "new")
	check_eq([got, splash.listing(), SaveGame.current_slot], [["new"], "", 1], "one press")
	splash.free()
