extends "res://tests/TestCase.gd"
## CB-002 contract stubs: Economy, Loadout, RunState, SiteRegistry, Link command states.

const DT := 1.0 / 60.0


func before() -> void:
	Economy.reset()
	Loadout.from_dict({})
	SiteRegistry.from_dict({})
	Link.auto_step = false
	Link.reset(2.0)


func after() -> void:
	Tuning.FEED_DELAY = 0.0
	Economy.reset()
	Loadout.from_dict({})
	SiteRegistry.from_dict({})
	Link.reset(0.0)
	Link.auto_step = true


func test_economy_spend_is_all_or_nothing() -> void:
	Economy.earn({"iron": 20, "ice": 5, "nonsense": 9})
	check_eq(Economy.amount("iron"), 20, "earned")
	check(not Economy.spend({"iron": 10, "ice": 6}), "cannot afford")
	check_eq(Economy.amount("iron"), 20, "nothing taken")
	check(Economy.spend({"iron": 10, "ice": 5}), "can afford")
	check_eq(Economy.inventory(), {"iron": 10, "ice": 0, "lumenite": 0, "vantrium": 0, "areite": 0, "solite": 0}, "spent")


func test_scrap_bot_is_free_and_loss_falls_back_to_it() -> void:
	check_eq(Loadout.chassis, "scrap_bot", "default chassis")
	check(Loadout.cost().is_empty(), "the Scrap Bot costs nothing")
	check(Loadout.buy(), "always affordable")
	Loadout.set_chassis("prospector")
	Loadout.toggle_module("shield")
	check_eq(Loadout.cost(), {"iron": 40, "ice": 10}, "chassis + module")
	check(not Loadout.buy(), "not affordable with an empty inventory")
	check(int(Loadout.stats()["cargo"]) > 8, "better chassis carries more")
	Loadout.on_craft_lost()
	check_eq(Loadout.chassis, "scrap_bot", "back to the free chassis")
	check(Loadout.modules.is_empty(), "paid modules are lost")


func test_unbanked_cargo_is_lost_and_banked_is_safe() -> void:
	RunState.begin("prospect", "deep_canyon", 8)
	check_eq(RunState.scoop(5), 5, "scooped")
	check_eq(RunState.bank(), 5, "banked at a pad")
	check_eq(RunState.scoop(20), 8, "the hold is capped")
	check(RunState.cargo_full(), "full")
	var lost := RunState.finish("destroyed")
	check_eq(lost["banked"], 5, "banked cargo is safe")
	check_eq(lost["lost"], 8, "unbanked cargo is lost")
	RunState.begin("prospect", "deep_canyon", 8)
	RunState.scoop(3)
	check_eq(RunState.finish("returned")["banked"], 3, "returning banks the hold")


func test_prospect_is_found_by_the_pity_distance_and_unlocks_by_total_distance() -> void:
	SiteRegistry.rng.seed = 1
	var found := ""
	var d := 0.0
	while found == "" and d < Tuning.PROSPECT_THRESHOLD_M * Tuning.PROSPECT_PITY + 200.0:
		found = SiteRegistry.roll_discovery("deep_canyon", d, d + 50.0)
		d += 50.0
	check(found != "", "found by threshold x pity")
	check(d >= Tuning.PROSPECT_THRESHOLD_M, "never before the threshold")
	check_eq(GameState.site_state(found), "locked", "found is not yet unlocked")
	SiteRegistry.add_survey_distance(Tuning.SITE_UNLOCK_DISTANCE_M * 0.5)
	check_near(SiteRegistry.unlock_progress(found), 0.5, 0.001, "half surveyed")
	SiteRegistry.add_survey_distance(Tuning.SITE_UNLOCK_DISTANCE_M)
	check_eq(GameState.site_state(found), "available", "unlocked by total distance")
	GameState.set_site_state(found, "locked")


func test_command_goes_sent_received_confirmed_then_idle() -> void:
	Tuning.FEED_DELAY = 2.0  # the delayed-feed model
	check_eq(Link.command_status(), "idle", "nothing in flight")
	Link.send({"type": "jump"})
	check_eq(Link.command_status(), "sent", "sent")
	_step(2.05)
	check_eq(Link.command_status(), "received", "at the craft, confirmation not back")
	_step(2.2)
	check_eq(Link.command_status(), "confirmed", "telemetry with its effect is back")
	check_eq(Link.command_states()[0]["state"], "confirmed", "listed as confirmed")
	_step(Tuning.COMMAND_CONFIRMED_SHOW_S + 0.2)
	check_eq(Link.command_status(), "idle", "forgotten after a moment")


func test_save_snapshot_round_trips() -> void:
	Economy.earn({"iron": 12})
	Loadout.set_chassis("prospector")
	var snap := SaveGame.snapshot()
	Economy.reset()
	Loadout.from_dict({})
	SaveGame.restore(JSON.parse_string(JSON.stringify(snap)))
	check_eq(Economy.amount("iron"), 12, "inventory restored")
	check_eq(Loadout.chassis, "prospector", "loadout restored")


func _step(seconds: float) -> void:
	for i in int(round(seconds / DT)):
		Link.advance(DT)


func test_teach_emits_teach_done_with_the_element() -> void:
	var ids: Array[String] = []
	var record := func(id: String) -> void: ids.append(id)
	HUD.teach_done.connect(record)
	HUD.teach("delay", "That number is how long our signals take to reach you.")
	check(HUD.is_teaching(), "waiting for Space")
	HUD._teach.proceed()
	HUD.teach_done.disconnect(record)
	check_eq(ids, ["delay"] as Array[String], "teach_done names the element")
	check(not HUD.is_teaching(), "done")
	check(not tree.paused, "the game runs again")
