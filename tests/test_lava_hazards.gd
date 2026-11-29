extends "res://tests/TestCase.gd"
## CB-005 lava hazards: every one is telegraphed at least d + f + 1.5 s ahead,
## can be answered over the delayed link, and hits only what it shows.

const DT := 1.0 / 60.0

var lava: LavaHazards
var rover: RunRover


func before() -> void:
	Link.auto_step = false
	Link.reset(1.5)
	lava = LavaHazards.new()
	tree.root.add_child(lava)
	lava.level = _road()
	rover = RunRover.new()
	rover.level = lava.level
	rover.speed = Tuning.RUN_SPEEDS[rover.speed_step]


func after() -> void:
	lava.free()
	HUD.clear()
	Tuning.FEED_DELAY = 0.0
	Link.reset(0.0)
	Link.auto_step = true


func _road() -> RunLevel:
	var level := RunLevel.endless("lava_test")
	level.is_endless = false
	level.append_chunk({"slope": 0.0, "length": 800.0})
	return level


## Drives until `until` seconds or the predicate is true.
func _drive(seconds: float) -> void:
	for i in roundi(seconds / DT):
		Link.advance(DT)
		rover.step(DT)
		lava.tick(rover)


func _drive_to(metres: float) -> void:
	while rover.distance < metres:
		_drive(DT)


func _drive_until_warned() -> Dictionary:
	for i in 3000:
		if not lava.items.is_empty() and lava.items[0]["state"] != LavaHazards.WAIT:
			return lava.items[0]
		_drive(DT)
	check(false, "never warned")
	return lava.items[0]


func _bomb(lane := 1, at := 200.0) -> void:
	lava.add_events([{"type": "lava_bomb", "lane": lane, "at": at}])


func test_every_warning_leads_by_delay_plus_feed_delay() -> void:
	for d: float in [0.5, 1.5, 2.0, 5.0]:
		for f: float in [0.0, 2.0]:
			Link.reset(d)
			Tuning.FEED_DELAY = f
			check(LavaRules.notice_lead(Link.delay) >= d + f + 1.5, "d %.1f f %.1f" % [d, f])
	Tuning.FEED_DELAY = 0.0
	Link.reset(1.5)
	for type: String in ["lava_bomb", "lava_flow", "ash_cloud"]:
		lava.clear()
		rover.distance = 0.0
		lava.add_events([{"type": type, "at": 200.0}])
		var item := _drive_until_warned()
		check_near(item["strike_at"] - item["warned_at"], LavaRules.notice_lead(1.5), 0.001, type)


func test_a_bomb_hits_its_lane_where_the_rover_would_be() -> void:
	_bomb()
	_drive_to(215.0)
	check_eq(rover.hull, Tuning.HULL_MAX - 1, "one hit, even through the patch")


func test_a_command_sent_after_seeing_the_warning_dodges_it() -> void:
	for f: float in [0.0, 2.0]:
		Tuning.FEED_DELAY = f
		lava.clear()
		rover = RunRover.new()
		rover.level = lava.level
		_bomb()
		_drive_until_warned()
		# Earth sees it f late, takes a second, and the command takes d to arrive
		_drive(f + 1.0 + Link.delay)
		rover.apply({"type": "lane_left"})
		_drive_to(230.0)
		check_eq(rover.hull, Tuning.HULL_MAX, "dodged with feed delay %.0f" % f)


func test_the_hot_patch_burns_a_late_rover_until_it_cools() -> void:
	for wait: float in [1.0, Tuning.LAVA_PATCH_S + 0.5]:
		lava.clear()
		rover = RunRover.new()
		rover.level = lava.level
		_bomb()
		var item := _drive_until_warned()
		rover.distance = 150.0   # held back: the bomb lands ahead of it
		while Link.now < item["strike_at"] + wait:
			Link.advance(DT)
			lava.tick(rover)
		rover.distance = 190.0
		rover.speed = Tuning.RUN_SPEEDS[rover.speed_step]
		_drive_to(215.0)
		var hot := wait < Tuning.LAVA_PATCH_S
		check_eq(rover.hull, Tuning.HULL_MAX - (1 if hot else 0), "after %.1f s" % wait)


func test_a_jump_clears_a_lava_flow_but_driving_into_it_does_not() -> void:
	for jump: bool in [false, true]:
		lava.clear()
		rover = RunRover.new()
		rover.level = lava.level
		rover.speed = Tuning.RUN_SPEEDS[rover.speed_step]
		lava.add_events([{"type": "lava_flow", "side": "left", "reach": 2, "at": 200.0}])
		var near: float = 200.0 - LavaRules.FLOW_HALF_M - 1.0
		_drive_to(near)
		if jump:
			rover.apply({"type": "jump"})
		_drive_to(215.0)
		check_eq(rover.hull, Tuning.HULL_MAX - (0 if jump else 1), "jump %s" % jump)


func test_a_flow_leaves_its_far_lane_open_and_stops() -> void:
	lava.add_events([{"type": "lava_flow", "side": "left", "reach": 3, "at": 200.0}])
	check_eq(lava.items[0]["lanes"], [0, 1] as Array[int], "never the whole road")
	rover.apply({"type": "lane_right"})
	_drive_to(215.0)
	check_eq(rover.hull, Tuning.HULL_MAX, "the open lane is safe")
	_drive(Tuning.LAVA_FLOW_S)
	check_eq(lava.items[0]["state"], LavaHazards.DONE, "the flow stops")


func test_bombs_never_close_every_lane() -> void:
	lava.add_events([{"type": "lava_bomb", "lanes": [0, 1, 2], "at": 200.0}])
	check_eq(lava.items[0]["lanes"].size(), Tuning.RUN_LANES - 1, "one lane open")


func test_an_ash_cloud_only_blinds() -> void:
	lava.add_events([{"type": "ash_cloud", "at": 120.0}])
	var item := _drive_until_warned()
	check_eq(lava.ash_amount(), 0.0, "clear during the warning")
	while Link.now < item["strike_at"] + Tuning.LAVA_ASH_S * 0.5:
		_drive(DT)
	check(lava.ash_amount() > 0.9, "thick in the middle")
	_drive(Tuning.LAVA_ASH_S)
	check_eq(lava.ash_amount(), 0.0, "gone")
	check_eq(rover.hull, Tuning.HULL_MAX, "no damage")


func test_rewind_restores_what_is_still_ahead() -> void:
	_bomb(1, 200.0)
	_bomb(1, 600.0)
	_drive_to(215.0)
	lava.rewind(0.0)
	check_eq(lava.items[0]["state"], LavaHazards.WAIT, "can happen again")
	lava.prune(300.0)
	check_eq(lava.items.size(), 2, "only finished hazards are pruned")
	rover.distance = 0.0
	_drive_to(215.0)
	lava.prune(300.0)
	check_eq(lava.items.size(), 2, "the patch is still hot")
	_drive_to(260.0)
	lava.prune(300.0)
	check_eq(lava.items.size(), 1, "pruned")


func test_unfair_finds_a_blocked_road_and_a_blind_hazard() -> void:
	var wall := [{"type": "rock", "lanes": [2], "at": 100.0}]
	var flow := [{"type": "lava_flow", "side": "left", "reach": 2, "at": 110.0}]
	check_eq(LavaRules.unfair(flow, wall).size(), 1, "rock and flow close every lane")
	wall[0]["at"] = 200.0
	check_eq(LavaRules.unfair(flow, wall).size(), 0, "far enough apart")
	var ash := [{"type": "ash_cloud", "at": 150.0}]
	check_eq(LavaRules.unfair(ash, wall).size(), 1, "a rock inside the cloud")


func test_the_visuals_can_be_driven_without_the_rules() -> void:
	var views := LavaViews.new()
	tree.root.add_child(views)
	var item := LavaViews.spec("lava_bomb", [2] as Array[int], 50.0, 2.0)
	check_near(item["strike_at"] - item["warned_at"], 2.0, 0.001, "lands when asked")
	var node := views.make(item, lava.level)
	item["view"] = node
	views.animate(item, lava.level, Vector3(-30.0, 20.0, -80.0))
	views.strike(item)
	check(node.get_meta("targets")[0]["patch"].visible, "the patch is left")
	var sheet := views.patch(lava.level, 0, 10.0, 30.0)
	check(sheet.mesh != null, "a lane of lava")
	sheet.free()
	views.free()
