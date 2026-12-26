extends "res://tests/TestCase.gd"
## The hub goal card's guidance (story/GoalGuide.gd): which goal is current and
## the steps to it, read from chapters.json, Buildings and Shipments.

const Guide := preload("res://story/GoalGuide.gd")

var _saved := {}


func before() -> void:
	_saved = SaveGame.snapshot()
	SaveGame.new_game()
	StoryDirector.on_event("landed")


func after() -> void:
	Buildings.data = {}
	SaveGame.restore(_saved)


## Chapter 3 under way with the base open: the goal is the first canister.
func _canister_goal() -> void:
	GameState.chapter = 3
	StoryDirector.set_flag(Buildings.OPEN_FLAG)


func _step(key: String, title: String) -> Dictionary:
	for step: Dictionary in Guide.steps(key):
		if title in str(step["title"]):
			return step
	check(false, "no step '%s' in %s" % [title, Guide.steps(key).map(
			func(s: Dictionary) -> String: return s["title"])])
	return {"title": "", "where": "", "note": "", "costs": [], "done": false}


func test_the_current_goal_follows_the_story() -> void:
	check_eq(Guide.current(), {"key": "chapter:2", "title": "Drive a surface run"})
	_canister_goal()
	check_eq(Guide.current()["key"], "chapter:4")
	check_eq(Guide.current()["title"], "Build the Return Launcher and send a canister home")


func test_the_launcher_step_says_where_and_what_is_short() -> void:
	_canister_goal()
	Economy.from_dict({"iron": 60, "ice": 30})
	var step := _step("chapter:4", "Build the Return Launcher")
	check_eq(step["where"], "On the Base tab, point at an empty plot, press Build and pick Return Launcher")
	check_eq(step["costs"], [{"id": "iron", "need": 100, "have": 60}, {"id": "ice", "need": 30, "have": 30}])
	check_eq(step["note"], "Short 40 iron: surface run at Deep Canyon.")
	check(not step["done"])
	check(step["plot"] in BaseArt.PLOTS, "a plot to light: " + str(step.get("plot")))
	check_eq(step["tab"], "base")


func test_costs_come_from_the_building_data() -> void:
	_canister_goal()
	var table: Dictionary = Buildings.data.duplicate(true)
	table["return_launcher"]["tiers"][0]["cost"] = {"iron": 7}
	Buildings.data = table
	Economy.from_dict({"iron": 7})
	var step := _step("chapter:4", "Build the Return Launcher")
	check_eq(step["costs"], [{"id": "iron", "need": 7, "have": 7}])
	check_eq(step["note"], "", "nothing short")


func test_propellant_needs_the_water_plant_and_ice() -> void:
	_canister_goal()
	_step("chapter:4", "Build the Water Plant")
	_step("chapter:4", "Upgrade the Water Plant to tier 2")
	var fuel := _step("chapter:4", "Make 2 propellant")
	check_eq(fuel["costs"], [{"id": "ice", "need": 12, "have": 0}], "3 melts, 2 electrolyses")
	check("deep dig at Deep Canyon" in fuel["note"], "the only open source: " + fuel["note"])
	GameState.water = 6
	check_eq(_step("chapter:4", "Make 2 propellant")["costs"], [])
	GameState.propellant = 2
	check(_step("chapter:4", "Make 2 propellant")["done"])
	check(_step("chapter:4", "Water Plant to tier 2")["done"], "not needed once fuelled")


func test_the_canister_step_names_a_payload_earth_takes_now() -> void:
	_canister_goal()
	check(not _step("chapter:4", "Send a canister").has("tab"), "no LOGISTICS tab without a launcher")
	GameState.buildings = {"return_launcher": 1}
	var send := _step("chapter:4", "Send a canister")
	check_eq(send.get("tab"), "logistics")
	check("Funding" in send["where"], send["where"])
	check_eq(send["costs"], [{"id": "lumenite", "need": 6, "have": 0}])
	check("deep dig at Deep Canyon" in send["note"], send["note"])


func test_built_steps_are_ticked_and_the_next_one_moves_on() -> void:
	_canister_goal()
	check("Return Launcher" in Guide.next_step("chapter:4")["title"])
	GameState.buildings = {"return_launcher": 1}
	check(_step("chapter:4", "Build the Return Launcher")["done"])
	check("Water Plant" in Guide.next_step("chapter:4")["title"])


func test_a_shut_base_is_the_first_step() -> void:
	GameState.chapter = 3
	var first: Dictionary = Guide.next_step("chapter:4")
	check("lumenite" in str(first["title"]).to_lower(), str(first["title"]))


func test_a_full_base_asks_for_the_command_hab_first() -> void:
	_canister_goal()
	GameState.buildings = {"command_hab": 1, "comms_array": 1, "optics_lab": 1, "workshop": 1,
			"refinery": 1, "sensor_mast": 1, "armoury": 1, "defence_grid": 1}
	_step("chapter:4", "Upgrade the Command Hab to tier 2")


func test_a_goal_is_done_when_its_conditions_hold() -> void:
	check(not Guide.done("chapter:2"))
	GameState.chapter = 2
	check(Guide.done("chapter:2"))
	check(not Guide.done("arm:build"))
	GameState.buildings = {"armoury": 1}
	check(Guide.done("arm:build"))
	check(not Guide.done("arm:fit"))
	StoryDirector.set_flag("echo_armed")
	check(Guide.done("arm:fit"))
	check(not Guide.done("finale"))
	StoryDirector.set_flag("silence_defeated")
	check(Guide.done("finale"))


func test_after_the_first_echo_the_goal_is_a_weapon() -> void:
	GameState.chapter = 3
	StoryDirector.set_flag("chase_finished")
	check_eq(Guide.current()["key"], "arm:build")
	GameState.buildings = {"armoury": 1}
	check_eq(Guide.current()["key"], "arm:fit")
	var fit := _step("arm:fit", "Fit the Rover cannon")
	check_eq(fit["tab"], "loadout")
	check_eq(fit["costs"], [{"id": "iron", "need": 20, "have": 0}])


func test_every_goal_has_a_way_to_it() -> void:
	var keys := ["arm:build", "arm:fit", "finale"]
	for chapter: Dictionary in StoryDirector.chapters():
		keys.append("chapter:%d" % int(chapter["n"]))
	for key: String in keys:
		var steps: Array = Guide.steps(key)
		check(not steps.is_empty(), key)
		for step: Dictionary in steps:
			check(str(step["title"]) != "" and str(step["where"]) != "", "%s: %s" % [key, step])


func test_the_readiness_list_is_spelt_out() -> void:
	GameState.chapter = 6
	_step("chapter:7", "Upgrade the Command Hab to tier 3")
	for item: Dictionary in Bosses.readiness(Bosses.FINAL):
		check(str(_step("chapter:7", item["item"])["where"]).length() > 10, item["item"])


func test_no_goal_once_the_story_is_over() -> void:
	GameState.chapter = 7
	check_eq(Guide.current()["key"], "finale")
	StoryDirector.set_flag("silence_defeated")
	check_eq(Guide.current(), {})
