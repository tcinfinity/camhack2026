extends "res://tests/TestCase.gd"
## Review #173 finding 3: something has to make propellant, or no canister ever
## leaves and chapter 4 onwards cannot be reached.

const MainScript := preload("res://Main.gd")


func before() -> void:
	SaveGame.new_game()


func after() -> void:
	SaveGame.new_game()


## One run's end, as the flow does it.
func _end_a_run() -> void:
	var main: Node = MainScript.new()
	main._advance_one_run()
	main.free()


func test_after_a_run_the_plant_makes_one_launch_of_propellant() -> void:
	GameState.buildings = {"water_plant": 2, "return_launcher": 1}
	Economy.earn({"ice": 100, "lumenite": 6})
	var payload: Dictionary = Shipments.payload_for("funding")
	check_eq(Shipments.can_send(payload)["reason"], "Needs 2 propellant", "dry before")
	_end_a_run()
	check_eq(GameState.propellant, int(Shipments.data()["propellant"]), "one launch's worth")
	check(Shipments.can_send(payload)["ok"], "the canister can go")
	var ice: int = Economy.amount("ice")
	check(ice >= 76, "no more ice than that takes: %d left" % ice)
	_end_a_run()
	check_eq(Economy.amount("ice"), ice, "full tanks take nothing")


func test_without_a_launcher_or_electrolysis_the_ice_is_left_alone() -> void:
	for buildings: Dictionary in [{"water_plant": 2}, {"water_plant": 1, "return_launcher": 1}, {}]:
		SaveGame.new_game()
		GameState.buildings = buildings
		Economy.earn({"ice": 40})
		_end_a_run()
		check_eq([Economy.amount("ice"), GameState.water, GameState.propellant], [40, 0, 0], str(buildings))


func test_short_of_ice_it_does_what_it_can_and_finishes_later() -> void:
	GameState.buildings = {"water_plant": 2, "return_launcher": 1}
	Economy.earn({"ice": 8})
	_end_a_run()
	check_eq([GameState.propellant, Economy.amount("ice")], [1, 0])
	Economy.earn({"ice": 8})
	_end_a_run()
	check_eq(GameState.propellant, 2)


func test_the_demo_is_left_as_it_was() -> void:
	GameState.buildings = {"water_plant": 2, "return_launcher": 1}
	Economy.earn({"ice": 40})
	var demo := GameState.demo_mode
	GameState.demo_mode = true
	_end_a_run()
	GameState.demo_mode = demo
	check_eq(GameState.propellant, 0)
