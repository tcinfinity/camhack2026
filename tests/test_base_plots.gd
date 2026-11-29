extends "res://tests/TestCase.gd"
## CB-005: the base opens with the first lumenite, and an empty plot offers the
## buildings that fit it.

var _saved := {}


func before() -> void:
	_saved = SaveGame.snapshot()
	SaveGame.new_game()


func after() -> void:
	SaveGame.restore(_saved)


func test_the_base_opens_with_the_first_lumenite_and_stays_open() -> void:
	Economy.from_dict({"iron": 500})
	check(not Buildings.open(), "iron alone opens nothing")
	Economy.earn({"lumenite": 1})
	check(Buildings.open())
	Economy.from_dict({})
	check(Buildings.open(), "spending it does not shut the base again")


func test_the_dig_flag_opens_it_and_so_does_an_old_save_with_a_building() -> void:
	StoryDirector.set_flag(Buildings.OPEN_FLAG)
	check(Buildings.open())
	SaveGame.new_game()
	StoryDirector.set_flag("dig_done")
	check(Buildings.open(), "the first dig, whatever it brought up")
	SaveGame.new_game()
	GameState.buildings = {"workshop": 1}
	check(Buildings.open())


func test_an_empty_plot_offers_the_buildings_of_its_district() -> void:
	StoryDirector.set_flag("unlocked_armoury")
	StoryDirector.set_flag("unlocked_greenhouse")
	var offered := Buildings.options("refinery")
	check_eq(offered[0], "refinery", "its own building first")
	offered.sort()
	check_eq(offered, ["armoury", "greenhouse", "refinery", "workshop"])
	check_eq(Buildings.options("command_hab"), [], "the hab stands there")


func test_a_building_stands_on_the_plot_it_was_put_on() -> void:
	Economy.from_dict({"iron": 500})
	Buildings.build_on("workshop", "refinery")
	check_eq(Buildings.plot_of("workshop"), "refinery")
	check_eq(Buildings.on_plot("refinery"), "workshop", "stands there at once")
	check_eq(Buildings.on_plot("workshop"), "")
	check_eq(Buildings.options("refinery"), [], "taken")
	check("workshop" not in Buildings.options("workshop"), "already placed")
	check("refinery" in Buildings.options("workshop"), "the refinery moves next door")


func test_a_plot_takes_nothing_from_another_district() -> void:
	Economy.from_dict({"iron": 500, "lumenite": 50})
	Buildings.build_on("optics_lab", "refinery")
	check_eq(Buildings.pending(), [], "nothing started")
	check_eq(Economy.amount("iron"), 500, "nothing paid")


func test_without_a_plot_a_building_takes_its_own_or_the_next_free_one() -> void:
	Economy.from_dict({"iron": 500, "ice": 50})
	Buildings.build_on("workshop", "refinery")
	Buildings.build("refinery")
	check(Buildings.plot_of("refinery") != "refinery", "its own plot is taken")
	check_eq(Buildings.on_plot(Buildings.plot_of("refinery")), "refinery")


func test_every_building_has_somewhere_to_stand() -> void:
	var plots := 0
	for district: Array in Buildings.DISTRICTS:
		plots += district.size()
	check_eq(plots, Buildings.ids().size() - 2, "all but the hab and the dish")
	for district: Array in Buildings.DISTRICTS:
		for id: String in district:
			check(BaseArt.PLOTS.has(id) and Buildings.data.has(id), id)


func test_the_plot_survives_a_save() -> void:
	Economy.from_dict({"iron": 500})
	Buildings.build_on("workshop", "armoury")
	var saved: Variant = JSON.parse_string(JSON.stringify(SaveGame.snapshot()))
	SaveGame.new_game()
	SaveGame.restore(saved)
	check_eq(Buildings.on_plot("armoury"), "workshop")
