extends "res://tests/TestCase.gd"
## CB-002 §3: only a destroyed craft loses what was paid for. A craft that came
## back is still yours and is not charged again.

var _snap := {}


func before() -> void:
	_snap = SaveGame.snapshot()
	SaveGame.new_game()
	Economy.earn({"iron": 200, "ice": 100, "lumenite": 20})


func after() -> void:
	SaveGame.new_game()
	SaveGame.restore(_snap)


func _fit_prospector() -> void:
	Loadout.set_chassis("prospector")
	Loadout.toggle_module("shield")


func test_a_surviving_craft_is_not_charged_again() -> void:
	_fit_prospector()
	check_eq(Loadout.cost(), {"iron": 40, "ice": 10}, "first purchase")
	check(Loadout.buy(), "bought")
	check(Loadout.cost().is_empty(), "nothing left to pay")
	check(Loadout.buy(), "launches again")
	check_eq(Economy.amount("iron"), 160, "paid once")


func test_only_what_is_new_is_charged() -> void:
	_fit_prospector()
	Loadout.buy()
	Loadout.toggle_module("cargo_bay")
	check_eq(Loadout.cost(), {"iron": 15}, "the new module only")
	Loadout.set_chassis("scrap_bot")
	Loadout.buy()
	Loadout.set_chassis("prospector")
	check(Loadout.cost().get("ice", 0) == 0, "the parked Prospector is still owned")


func test_a_lost_craft_is_paid_for_again() -> void:
	_fit_prospector()
	Loadout.buy()
	Loadout.toggle_module("shield")  # left at base
	Loadout.toggle_module("cargo_bay")
	Loadout.buy()
	Loadout.on_craft_lost()
	Loadout.set_chassis("prospector")
	Loadout.toggle_module("cargo_bay")
	check_eq(Loadout.cost(), {"iron": 45, "ice": 10}, "chassis and fitted module are gone")
	Loadout.toggle_module("cargo_bay")
	Loadout.set_chassis("scrap_bot")
	Loadout.toggle_module("shield")
	check(Loadout.cost().is_empty(), "the module left at base survived")


func test_only_used_consumables_are_bought_again() -> void:
	Loadout.set_consumable("echo_probe", 2)
	check_eq(Loadout.cost(), {"iron": 12}, "two probes")
	Loadout.buy()
	Loadout.use_up({"echo_probe": 1})
	check_eq(Loadout.consumables, {"echo_probe": 1}, "one still carried")
	check(Loadout.cost().is_empty(), "and it is paid for")
	Loadout.set_consumable("echo_probe", 2)
	check_eq(Loadout.cost(), {"iron": 6}, "replacing the used one")


func test_dropping_to_the_free_craft_keeps_what_is_owned() -> void:
	_fit_prospector()
	Loadout.buy()
	Loadout.from_dict({})  # what the loadout screen does when skipped and unaffordable
	_fit_prospector()
	check(Loadout.cost().is_empty(), "still owned")


func test_owned_craft_are_saved_and_a_new_game_has_none() -> void:
	_fit_prospector()
	Loadout.buy()
	var snap: Dictionary = JSON.parse_string(JSON.stringify(SaveGame.snapshot()))
	SaveGame.new_game()
	_fit_prospector()
	check_eq(Loadout.cost(), {"iron": 40, "ice": 10}, "a new game owns nothing")
	SaveGame.restore(snap)
	check(Loadout.cost().is_empty(), "restored with the save")
