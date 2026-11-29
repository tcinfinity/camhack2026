extends "res://tests/TestCase.gd"
## CB-003 §5: the Echo Hurler, its thrown rocks and rolling boulders, trenches.

const DT := 1.0 / 60.0

var hurler: EchoHurler
var rover: RunRover
var _struck: Array = []   # [hazard, was_hit]
var _ended: Array = []
var _shards := 0
var _stock := {}


func before() -> void:
	Link.auto_step = false
	Link.reset(1.0)
	_struck = []
	_ended = []
	_shards = GameState.echo_shards
	_stock = Economy.to_dict()
	rover = RunRover.new()
	rover.hull = 99
	hurler = EchoHurler.new()
	tree.root.add_child(hurler)
	hurler.struck.connect(func(h: Dictionary, hit: bool) -> void: _struck.append([h, hit]))
	hurler.ended.connect(func(driven_off: bool) -> void: _ended.append(driven_off))


func after() -> void:
	hurler.free()
	GameState.echo_shards = _shards
	Economy.from_dict(_stock)
	Tuning.FEED_DELAY = 0.0
	Link.reset(0.0)
	Link.auto_step = true


func test_every_attack_warns_at_least_delay_plus_feed_plus_1_5_s_ahead() -> void:
	for d: float in [1.0, 2.2]:
		for f: float in [0.0, d]:
			Tuning.FEED_DELAY = f
			Link.reset(d)
			var warned: Array[Dictionary] = []
			var collect := func(h: Dictionary) -> void: warned.append(h)
			hurler.warned.connect(collect)
			hurler.start(40.0)
			_tick(40.0)
			hurler.warned.disconnect(collect)
			check(warned.size() >= 3, "d %.1f f %.1f: %d attacks" % [d, f, warned.size()])
			var kinds := {}
			for h in warned:
				kinds[h["type"]] = true
				check(h["strike_at"] - h["warned_at"] >= d + f + 1.5 - 0.001,
					"d %.1f f %.1f %s: lead %.2f" % [d, f, h["type"], h["strike_at"] - h["warned_at"]])
			check(kinds.has("boulder") and kinds.has("thrown_rock"), "both attacks: %s" % [kinds.keys()])


func test_a_boulder_hits_its_lane_even_mid_jump_and_misses_the_others() -> void:
	var h := _boulder()
	rover.apply({"type": "jump"})
	check(hurler.hits(h, rover), "too big to jump")
	rover.lane = (rover.lane + 1) % Tuning.RUN_LANES
	rover.x = RunRover.lane_x(rover.lane)
	check(not hurler.hits(h, rover), "another lane is safe")


func test_a_trench_in_the_lane_shelters_from_the_boulder_only() -> void:
	var h := _boulder()
	rover.distance = 105.0
	hurler.trenches.append({"lane": int(h["lane"]), "at": 100.0, "length": 12.0})
	check(not hurler.hits(h, rover), "ducked into the trench")
	rover.distance = 120.0
	check(hurler.hits(h, rover), "past the trench")
	var rock := {"type": "thrown_rock", "lane": rover.occupied_lane(), "at": 105.0}
	rover.distance = 105.0
	check(hurler.hits(rock, rover), "a trench is no roof")


func test_the_shovel_deploys_lasts_three_seconds_and_reloads() -> void:
	var shovel := TrenchShovel.new()
	check(shovel.dig(10.0), "ready")
	check(not shovel.is_dug(10.7), "still digging")
	check(shovel.is_dug(10.9) and shovel.is_dug(13.7), "dug for 3 s after 0.8 s")
	check(not shovel.is_dug(13.9), "filled in")
	check(not shovel.dig(21.7), "reloading for 8 s after that")
	check(shovel.dig(21.9), "ready again")


func test_dig_lands_after_the_delay_and_shelters_from_a_boulder() -> void:
	var h := _boulder()
	Link.command_arrived.connect(hurler.apply)
	Link.send({"type": "dig"})
	_advance(Link.delay - 0.1)
	check(not hurler.shovel.is_digging(Link.now), "still on its way")
	_advance(1.0)
	check(not hurler.hits(h, rover), "dug in")
	Link.command_arrived.disconnect(hurler.apply)


func test_a_thrown_rock_hits_only_where_it_lands() -> void:
	var rock := {"type": "thrown_rock", "lane": 1, "at": 50.0}
	rover.distance = 50.0 + Tuning.RUN_FALL_HIT_M - 0.1
	check(hurler.hits(rock, rover), "under it")
	rover.distance = 60.0
	check(not hurler.hits(rock, rover), "clear of it")


func test_strikes_damage_the_rover() -> void:
	hurler.start(30.0)
	_tick(30.0)
	var landed := _struck.filter(func(s: Array) -> bool: return s[1]).size()
	check(landed >= 1, "a rover that does nothing gets hit")
	check_eq(rover.hull, 99 - landed, "one hull per hit")


func test_driving_the_hurler_off_drops_echo_shards_and_a_reward() -> void:
	hurler.start(30.0)
	_tick(1.0)
	hurler.take_hit(1000.0)   # shut armour still takes a share
	check(not hurler.active, "driven off")
	check_eq(_ended, [true], "ended once")
	check_eq(GameState.echo_shards, _shards + Tuning.ECHO_SHARDS_DROPPED, "Echo shards")
	for r: String in Tuning.ECHO_REWARD:
		check_eq(Economy.amount(r), int(_stock[r]) + Tuning.ECHO_REWARD[r], r)
	var before_hits := _struck.size()
	_tick(10.0)
	check_eq(_struck.size(), before_hits, "no more attacks")


func test_its_armour_opens_on_a_steady_beat_and_shuts_in_between() -> void:
	hurler.hp_max = 100.0
	hurler.start(30.0)
	var t0 := Link.now
	var armour := hurler.damageable
	check(not armour.is_open(t0), "shut when it arrives")
	for beat in 3:
		var open := t0 + Tuning.ECHO_OPEN_FIRST_S + beat * Tuning.ECHO_OPEN_EVERY_S
		check(armour.is_open(open + 0.05), "open on beat %d" % beat)
		check(not armour.is_open(open + Tuning.ECHO_OPEN_S + 0.05), "shut after beat %d" % beat)
	hurler.take_hit(20.0)
	check_near(armour.hp, 100.0 - 20.0 * Tuning.ECHO_ARMOUR_MULT, 0.001, "glances off")
	_tick(Tuning.ECHO_OPEN_FIRST_S + 0.1)
	hurler.take_hit(20.0)
	check_near(armour.hp, 80.0 - 20.0 * Tuning.ECHO_ARMOUR_MULT, 0.001, "full damage")


func test_an_escape_lane_must_be_free_of_rocks_near_the_strike() -> void:
	var rock := func(lanes: Array, at: float) -> Dictionary:
		return {"type": "rock", "kind": "hazard", "lanes": lanes, "at": at}
	check(EchoHurler.escape_exists(1, 100.0, [rock.call([0], 100.0)]), "lane 3 is free")
	check(not EchoHurler.escape_exists(1, 100.0,
		[rock.call([0], 90.0), rock.call([2], 110.0)]), "both neighbours blocked")
	check(not EchoHurler.escape_exists(0, 100.0, [rock.call([1], 100.0)]),
		"from an edge lane only the next one counts")
	check(EchoHurler.escape_exists(0, 100.0,
		[rock.call([1], 100.0 - Tuning.ECHO_CLEAR_BEFORE_M - 1.0)]), "passed in time")
	check(EchoHurler.escape_exists(0, 100.0,
		[{"type": "lava", "lanes": [0, 1, 2], "at": 100.0}]), "a crack can be jumped")
	check(not EchoHurler.escape_exists(1, 100.0,
		[{"type": "falling_rock", "lanes": [], "at": 105.0, "state": RunSky.WAIT}]),
		"a falling rock has not picked its lane yet")


func test_it_holds_its_throw_until_there_is_a_way_out() -> void:
	var road: Array[Dictionary] = [{"type": "rock", "lanes": [0, 2], "at": 50.0}]
	var warned: Array[Dictionary] = []
	hurler.warned.connect(func(h: Dictionary) -> void: warned.append(h))
	hurler.hazards = func() -> Array[Dictionary]: return road
	rover.speed = 0.0
	rover.distance = 50.0
	hurler.start(30.0)
	for i in roundi(6.0 / DT):
		Link.advance(DT)
		hurler.tick(rover)
	check(warned.is_empty(), "nowhere to go: no throw")
	road.clear()
	Link.advance(DT)
	hurler.tick(rover)
	check_eq(warned.size(), 1, "thrown once the road is clear")


func test_an_unarmed_rover_outlasts_it() -> void:
	hurler.start(30.0)
	_tick(31.0)
	check_eq(_ended, [false], "retreated")
	check_eq(GameState.echo_shards, _shards, "no shard")


# Review #173, latent: the view drops its rocks and brackets on `ended`
func test_a_rover_lost_mid_attack_ends_the_encounter() -> void:
	hurler.start(30.0)
	_tick(Tuning.ECHO_FIRST_ATTACK_S + 0.5)
	check(not hurler.director.pending().is_empty(), "an attack is in the air")
	rover.hull = 1
	rover.damage()
	_tick(0.5)
	check_eq(_ended, [false], "ended once, not driven off")
	check_eq(GameState.echo_shards, _shards, "no shard")


# Review #173, latent: on ice a lane change waits for the patch exit
func test_a_boulder_seen_just_on_ice_can_still_be_dodged_by_lane() -> void:
	for d: float in [1.0, 2.2]:
		for f: float in [0.0, d]:
			Tuning.FEED_DELAY = f
			Link.reset(d)
			var icy := IceRover.new()
			icy.ice = IceTrack.new()
			var warned: Array[Dictionary] = []
			var collect := func(h: Dictionary) -> void: warned.append(h)
			hurler.warned.connect(collect)
			hurler.start(40.0)
			while warned.is_empty():
				Link.advance(DT)
				hurler.tick(icy)
			hurler.warned.disconnect(collect)
			# the command lands 1.5 s after the soonest it could, as the longest patch starts
			_drive(icy, f + d + 1.5)
			icy.ice.add([{"lane": icy.lane, "at": icy.distance,
				"length": icy.speed * Tuning.ICE_PATCH_MAX_SECONDS, "surface": "ice"}])
			icy.apply({"type": "lane_left"})
			_drive(icy, float(warned[0]["strike_at"]) - Link.now - DT)
			check(not hurler.hits(warned[0], icy), "d %.1f f %.1f: out of the lane" % [d, f])


func _drive(r: RunRover, seconds: float) -> void:
	for i in roundi(seconds / DT):
		Link.advance(DT)
		r.step(DT)


func _boulder() -> Dictionary:
	return {"type": "boulder", "lane": rover.occupied_lane()}


func _advance(seconds: float) -> void:
	for i in roundi(seconds / DT):
		Link.advance(DT)


func _tick(seconds: float) -> void:
	for i in roundi(seconds / DT):
		Link.advance(DT)
		rover.step(DT)
		hurler.tick(rover)
