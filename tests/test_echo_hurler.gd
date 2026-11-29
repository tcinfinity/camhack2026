extends "res://tests/TestCase.gd"
## CB-003 §5: the Echo Hurler, its thrown rocks and rolling boulders, trenches.

const DT := 1.0 / 60.0

var hurler: EchoHurler
var rover: RunRover
var _struck: Array = []   # [hazard, was_hit]
var _ended: Array = []
var _shards := 0
var _ore := 0


func before() -> void:
	Link.auto_step = false
	Link.reset(1.0)
	_struck = []
	_ended = []
	_shards = GameState.echo_shards
	_ore = GameState.ore
	rover = RunRover.new()
	rover.hull = 99
	hurler = EchoHurler.new()
	tree.root.add_child(hurler)
	hurler.struck.connect(func(h: Dictionary, hit: bool) -> void: _struck.append([h, hit]))
	hurler.ended.connect(func(driven_off: bool) -> void: _ended.append(driven_off))


func after() -> void:
	hurler.free()
	GameState.echo_shards = _shards
	GameState.ore = _ore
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


func test_driving_the_hurler_off_pays_an_echo_shard_and_ore() -> void:
	hurler.start(30.0)
	_tick(1.0)
	hurler.take_hit(Tuning.ECHO_HURLER_HP - 1.0)
	check(hurler.active, "still there")
	hurler.take_hit(5.0)
	check(not hurler.active, "driven off")
	check_eq(_ended, [true], "ended once")
	check_eq(GameState.echo_shards, _shards + 1, "an Echo shard")
	check_eq(GameState.ore, _ore + Tuning.ECHO_BONUS_ORE, "bonus ore")
	var before_hits := _struck.size()
	_tick(10.0)
	check_eq(_struck.size(), before_hits, "no more attacks")


func test_an_unarmed_rover_outlasts_it() -> void:
	hurler.start(30.0)
	_tick(31.0)
	check_eq(_ended, [false], "retreated")
	check_eq(GameState.echo_shards, _shards, "no shard")


func test_encounters_need_chapter_3_and_grow_likelier_with_distance() -> void:
	check_eq(EchoHurler.chance(2, "deep_canyon", 2000.0), 0.0, "not before chapter 3")
	check_eq(EchoHurler.chance(3, "ash_ridge", 100.0), 0.0, "not near the start")
	check_eq(EchoHurler.chance(3, "deep_canyon", Tuning.ECHO_CANYON_SURE_M), 1.0,
		"Deep Canyon always has one")
	var near := EchoHurler.chance(3, "ash_ridge", 600.0)
	var far := EchoHurler.chance(3, "ash_ridge", 1500.0)
	check(near > 0.0 and far > near and far < 1.0, "%.2f then %.2f" % [near, far])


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
