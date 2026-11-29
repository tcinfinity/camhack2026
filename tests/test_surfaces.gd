extends "res://tests/TestCase.gd"
## CB-003 §2.2: ice is a predictable extra delay. Commands landing on a patch
## fire at its exit; ice tyres allow lane changes on ice.

const LANE_OPS := ["lane_left", "lane_right"]


func _rover(surfaces: Array, tyres := false) -> IceRover:
	var r := IceRover.new()
	r.ice = IceTrack.new(surfaces, tyres)
	r.speed = Tuning.RUN_SPEEDS[r.speed_step]
	return r


func _drive(r: IceRover, to: float) -> void:
	while r.distance < to:
		r.step(1.0 / 120.0)


func after() -> void:
	Tuning.FEED_DELAY = 0.0
	Loadout.modules.clear()
	SaveGame.new_game()


func _patch(at := 20.0, length := 18.0, lane := 1) -> Dictionary:
	return {"lane": lane, "at": at, "length": length, "surface": "ice"}


func test_modifiers() -> void:
	var road := IceRules.modifiers("dirt", false)
	check_eq(road, {"defer_until_exit": [], "lane_change_mult": 1.0,
		"allows_lane_change_on_surface": true}, "plain road changes nothing")
	var ice := IceRules.modifiers("ice", false)
	check_eq(ice["defer_until_exit"], ["lane_left", "lane_right", "speed_up", "slow_down"], "ice")
	check_eq(ice["allows_lane_change_on_surface"], false, "no lane change")
	var tyres := IceRules.modifiers("ice", true)
	check_eq(tyres["defer_until_exit"], ["speed_up", "slow_down"], "tyres: speed still waits")
	check_eq(tyres["allows_lane_change_on_surface"], true, "tyres: lanes")
	check_near(float(tyres["lane_change_mult"]), 1.6, 0.001, "slower lane change")


func test_command_on_ice_fires_at_the_exit() -> void:
	for type: String in ["lane_left", "lane_right", "speed_up", "slow_down"]:
		var r := _rover([_patch()])
		var lane := r.lane
		var step := r.speed_step
		_drive(r, 25.0)
		r.apply({"type": type})
		_drive(r, 37.5)
		check_eq([r.lane, r.speed_step], [lane, step], type + " waits on the ice")
		_drive(r, 38.5)
		check([r.lane, r.speed_step] != [lane, step], type + " fires at the exit")


func test_held_commands_keep_their_order_and_jump_is_not_held() -> void:
	var r := _rover([_patch()])
	_drive(r, 25.0)
	r.apply({"type": "lane_left"})
	r.apply({"type": "lane_right"})
	r.apply({"type": "lane_right"})
	r.apply({"type": "jump"})
	check(r.airborne(), "jump is immediate")
	_drive(r, 39.0)
	check_eq(r.lane, 2, "left, right, right")


func test_off_the_patch_nothing_waits() -> void:
	var r := _rover([_patch(20.0, 18.0, 0)])   # ice in another lane
	_drive(r, 25.0)
	r.apply({"type": "lane_right"})
	check_eq(r.lane, 2, "the rover's lane is dry")


func test_back_to_back_patches_are_one_patch() -> void:
	var t := IceTrack.new([_patch(20.0, 10.0), _patch(30.0, 10.0)], false)
	check_near(t.exit_at(1, 22.0), 40.0, 0.001, "contiguous ice")
	check_near(t.exit_at(1, 45.0), -1.0, 0.001, "past it")
	check_near(t.exit_at(0, 22.0), -1.0, 0.001, "other lane")


func test_ice_tyres_allow_a_slower_lane_change() -> void:
	var r := _rover([_patch()], true)
	_drive(r, 22.0)
	r.apply({"type": "lane_right"})
	check_eq(r.lane, 2, "applies on the ice")
	var t := 0.0
	while r.x < RunRover.lane_x(2) - 0.001:
		r.step(1.0 / 240.0)
		t += 1.0 / 240.0
	check_near(t, Tuning.RUN_LANE_CHANGE_S * 1.6, 0.01, "x1.6 duration")


func test_nothing_random() -> void:
	var results := []
	for i in 2:
		var r := _rover([_patch()])
		_drive(r, 25.0)
		r.apply({"type": "lane_left"})
		_drive(r, 80.0)
		results.append([r.lane, r.x, r.distance])
	check_eq(results[0], results[1], "same inputs, same road")


func test_prediction_matches_the_true_rover() -> void:
	var r := _rover([_patch()])
	_drive(r, 25.0)
	r.apply({"type": "lane_left"})
	var ghost := IceRover.predictor(r.get_true_state(), null, INF, r.ice)
	_drive(r, 50.0)
	_drive(ghost, 50.0)
	check_eq([ghost.lane, ghost.speed_step], [r.lane, r.speed_step], "ghost holds it too")
	check_eq(r.get_true_state()["waiting"], [], "released")


func test_waiting_commands_are_in_telemetry() -> void:
	var r := _rover([_patch()])
	_drive(r, 25.0)
	r.apply({"type": "lane_left"})
	var waiting: Array = r.get_true_state()["waiting"]
	check_eq(waiting.size(), 1, "one held")
	check_eq(waiting[0]["type"], "lane_left", "which")
	check_near(waiting[0]["exit"], 38.0, 0.001, "where it will fire")


func test_cold_drains_the_battery_faster() -> void:
	var r := _rover([])
	r.battery_max = 60.0
	r.battery = 60.0
	r.drain_mult = Tuning.POLAR_BATTERY_DRAIN_MULT
	check(r.drain_mult > 1.0, "cold")
	r.step(2.0)
	check_near(r.battery, 60.0 - Tuning.RUN_BATTERY_PER_S * 2.0 * r.drain_mult, 0.001, "drain")


func test_notice_lead_covers_delay_plus_feed_delay() -> void:
	for d: float in [0.5, 1.6, 2.5]:
		for f: float in [0.0, d]:
			var lead := IceRules.notice_lead(d, f)
			check(lead >= d + f + Tuning.ICE_NOTICE_MARGIN_S - 0.001, "d=%.1f f=%.1f" % [d, f])
			check(lead >= Tuning.ICE_NOTICE_S, "never under the floor")
	check_near(IceRules.notice_lead(0.5, 0.0), Tuning.ICE_NOTICE_S, 0.001, "about 2 s")


func test_fairness_check_finds_a_hazard_close_to_an_exit() -> void:
	var patches := [_patch(20.0, 18.0)]
	var clear_m := Tuning.ICE_EXIT_CLEAR_SECONDS * IceRules.top_speed()
	for at: float in [25.0, 38.0 + clear_m - 0.5]:
		check_eq(IceRules.unfair(patches, [{"at": at}]).size(), 1, "hazard at %.0f" % at)
	for at: float in [10.0, 38.0 + clear_m + 0.5]:
		check_eq(IceRules.unfair(patches, [{"at": at}]).size(), 0, "hazard at %.0f" % at)


func test_polar_rim_road_is_fair_at_every_chunk_joint() -> void:
	var pool := PolarSite.chunks()
	var ids: Array = pool["chunks"].keys()
	check(ids.size() >= 5, "chunks")
	var iced := 0
	for a: String in ids:
		iced += 1 if not pool["chunks"][a].get("surfaces", []).is_empty() else 0
		for p: Dictionary in pool["chunks"][a].get("surfaces", []):
			check(float(p["length"]) <= Tuning.ICE_PATCH_MAX_SECONDS * Tuning.RUN_SPEEDS[Tuning.RUN_START_STEP],
				a + ": short patch")
		for b: String in ids:
			var joined := PolarSite.join([a, b])
			check_eq(IceRules.unfair(joined["surfaces"], joined["hazards"]), [], a + " + " + b)
	check(iced >= 3, "polar rim is icy")


func test_polar_rim_tiers_name_real_chunks() -> void:
	var pool := PolarSite.chunks()
	for tier: Array in pool["tiers"]:
		for id: String in tier:
			check(pool["chunks"].has(id), id)
	check(pool["chunks"].has("start") and pool["chunks"].has("pad"), "start and pad")


func test_ice_melts_to_water_and_water_to_propellant() -> void:
	var stock := {"ice": 9, "water": 0, "propellant": 0}
	var locked := WaterPlant.exchange(stock, "melt", 0)
	check_eq(locked["ok"], false, "needs a Water Plant")
	check_eq(locked["reason"], "Needs Water Plant tier 1", "says why")
	stock = WaterPlant.exchange(stock, "melt", 1, 2)["stock"]
	check_eq(stock, {"ice": 1, "water": 4, "propellant": 0}, "melted")
	check_eq(WaterPlant.exchange(stock, "electrolysis", 1)["ok"], false, "electrolysis is tier 2")
	check_eq(WaterPlant.exchange(stock, "melt", 1)["reason"], "Not enough ice", "short")
	stock = WaterPlant.exchange(stock, "electrolysis", 2)["stock"]
	check_eq(stock, {"ice": 1, "water": 1, "propellant": 1}, "propellant")


func test_surfaces_follow_the_loadout_s_ice_tyres() -> void:
	check_eq(Surfaces.get_modifiers("dirt")["defer_until_exit"], [], "dirt")
	check_eq(Surfaces.get_modifiers("ice"), IceRules.modifiers("ice", false), "no tyres fitted")


func test_the_water_plant_works_in_the_economy() -> void:
	SaveGame.new_game()
	Economy.earn({"ice": 10})
	check_eq(WaterPlant.run("melt")["ok"], false, "no plant yet")
	check_eq(Economy.amount("ice"), 10, "nothing taken")
	GameState.buildings = {"water_plant": 2}
	check_eq(WaterPlant.run("melt", 2)["ok"], true, "melted")
	check_eq([Economy.amount("ice"), GameState.water], [2, 4], "ice became water")
	check_eq(WaterPlant.run("electrolysis")["ok"], true, "electrolysis")
	check_eq([GameState.water, GameState.propellant], [1, 1], "water became propellant")
