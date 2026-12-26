extends "res://tests/TestCase.gd"
## Playtest bugs: a site whose listed requirement is met opens, and a craft that
## came back keeps its upgrades through the real Main flow and a save.

var _main: Node
var _slot := 1


func before() -> void:
	_slot = SaveGame.current_slot
	SaveGame.new_game()
	Economy.earn({"iron": 200, "ice": 100, "lumenite": 20})


func after() -> void:
	if _main != null:
		_main.free()  # now: the runner does not await after()
	if RunState.active:  # a run left half-way would be the next test's
		RunState.finish("destroyed")
	RunState.kind = ""
	SaveGame.current_slot = _slot
	SaveGame.new_game()
	Link.reset(0.0)
	HUD.clear()
	HUD.set_mode("")


func _frames(n: int) -> void:
	for i in n:
		await tree.process_frame


func _start_main() -> void:
	_main = load("res://Main.tscn").instantiate()
	tree.root.add_child(_main)
	await _frames(3)
	_main._go("globe")
	await _frames(3)


## Hub -> loadout -> mission, as the player does it.
func _launch(site: String, kind: String) -> void:
	check(_main._screen.select(site), "%s can be briefed" % site)
	GameState.story["deposits"] = [site]
	_main._screen.confirm(kind)
	await _frames(3)
	check(_main._screen.confirm(), "loadout paid")
	await _frames(20)


## Ends the mission with `reason`, then results -> hub.
func _back_to_hub(reason: String) -> void:
	if _main.step == "run":
		_main._mission._end_prospect(reason)
	else:
		_main._mission.finish({"reason": reason})
	await _frames(3)
	_main.skip()  # the sieve
	await _frames(3)
	check_eq(_main.step, "globe", "back at the hub")


func _globe() -> Globe:
	var g: Globe = load("res://scenes/Globe.tscn").instantiate()
	tree.root.add_child(g)
	return g


func _opens(site: String) -> bool:
	var g := _globe()
	var ok := g.select(site)
	g.free()
	return ok


func test_spending_what_plains_asks_for_opens_it() -> void:
	check(not _opens("plains_of_dust"), "locked at the start")
	Economy.spend({"iron": 12})
	check(not _opens("plains_of_dust"), "12 of 20")
	Economy.spend({"ice": 8})
	check(_opens("plains_of_dust"), "20 spent")
	check_eq(GameState.site_state("plains_of_dust"), "available", "state")


func test_a_first_deep_dig_opens_polar_rim() -> void:
	await _start_main()
	await _launch("deep_canyon", "dig")
	check(not _opens("polar_rim"), "not before the dig")
	await _back_to_hub("destroyed")  # a dig counts even if the bot stayed down
	check(_opens("polar_rim"), "after the first deep dig")


func test_a_save_that_already_explored_by_digging_counts() -> void:
	GameState.set_site_state("deep_canyon", "explored")
	check(_opens("polar_rim"), "dug before this rule existed")


func test_run_distance_finds_and_surveys_ash_ridge() -> void:
	SiteRegistry.rng.seed = 1
	await _start_main()
	await _launch("deep_canyon", "run")
	RunState.add_distance(Tuning.PROSPECT_THRESHOLD_M * Tuning.PROSPECT_PITY)
	await _back_to_hub("returned")
	check(SiteRegistry.is_found("ash_ridge"), "a long run finds the prospect")
	check(not SiteRegistry.is_found("plains_of_dust"), "only survey sites are prospects")
	await _launch("deep_canyon", "run")
	RunState.add_distance(Tuning.SITE_UNLOCK_DISTANCE_M)
	await _back_to_hub("returned")
	check(_main._screen.select("ash_ridge"), "surveyed: open")


func test_every_site_states_a_rule_the_game_checks_and_can_be_launched() -> void:
	for s in SiteCatalog.all():
		check(s["playable"], "%s can be launched once open" % s["id"])
		check(s.get("unlock_data", {}).get("type") in SiteRegistry.RULES, "%s rule" % s["id"])


func test_a_surviving_craft_stays_fitted_and_paid_through_the_flow_and_a_save() -> void:
	await _start_main()
	GameState.buildings = {"workshop": 1}  # CB-003: the Prospector needs it
	Loadout.set_chassis("prospector")
	Loadout.toggle_module("shield")
	await _launch("deep_canyon", "run")
	RunState.scoop(4)
	RunState.bank()  # a pad
	await _back_to_hub("returned")
	var store := Economy.inventory()
	SaveGame.restore(JSON.parse_string(JSON.stringify(SaveGame.snapshot())))
	check_eq(Loadout.chassis, "prospector", "still fitted")
	check_eq(Loadout.modules, ["shield"] as Array[String], "module still fitted")
	check(Loadout.cost().is_empty(), "nothing to pay")
	await _launch("deep_canyon", "run")
	check_eq(Economy.inventory(), store, "not charged again")


func test_the_loadout_says_owned_instead_of_a_price() -> void:
	Loadout.set_chassis("prospector")
	Loadout.buy()
	var screen: LoadoutScreen = load("res://scenes/Loadout.tscn").instantiate()
	tree.root.add_child(screen)
	check_eq((screen.button("chassis/prospector") as LoadoutCard).cost_row.text, "Owned", "owned chassis")
	check("Owned" != (screen.button("chassis/hauler") as LoadoutCard).cost_row.text, "not bought")
	check_eq((screen.button("module/shield") as LoadoutCard).cost_row.text, "Iron 10",
			"unbought module keeps its price")
	screen.free()
