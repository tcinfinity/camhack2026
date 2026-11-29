extends "res://tests/TestCase.gd"
## The Silence's phases and weapons (CB-005): the scripted player wins, and each
## way of losing is real.

const Fight := preload("res://bosses/silence/SilenceFight.gd")
const Autoplay := preload("res://bosses/silence/SilenceAutoplay.gd")
const DT := 1.0 / 60.0
const LIMIT_S := 400.0
const FULL := {"hull": 3, "shield": true, "turret": true, "lance": true}

var fight: Fight
var auto: Autoplay
var events: Array[Dictionary] = []


func before() -> void:
	Link.auto_step = false
	GameState.story["orbital_interceptor"] = 1
	GameState.story["laser_array"] = 1


func after() -> void:
	_close()
	Tuning.FEED_DELAY = 0.0
	GameState.story.erase("orbital_interceptor")
	GameState.story.erase("laser_array")
	Link.reset(0.0)
	Link.auto_step = true


func _close() -> void:
	if fight != null:
		Link.command_arrived.disconnect(fight.apply)
		fight.dispose()
		fight = null


func _open(loadout := FULL, missiles := 8, seed_value := 1) -> void:
	_close()
	Link.reset(1.0)
	fight = Fight.new(loadout, missiles, 3, 0, seed_value)
	Link.command_arrived.connect(fight.apply)
	Link.set_craft(self)
	auto = Autoplay.new(fight)
	events = []


func get_true_state() -> Dictionary:
	return fight.state()


func _play(seconds: float, scripted := true) -> float:
	var t := 0.0
	while t < seconds and fight.outcome.is_empty():
		Link.advance(DT)
		var now := fight.step(DT)
		events.append_array(now)
		if scripted:
			auto.tick(now)
		t += DT
	return t


func _of(type: String) -> Array:
	return events.filter(func(e: Dictionary) -> bool: return e["type"] == type)


func test_the_scripted_player_wins() -> void:
	for case: Array in [[0.0, 1], [0.0, 7], [0.0, 23], [0.0, 41], [0.5, 9], [1.4, 5], [1.4, 12]]:
		Tuning.FEED_DELAY = case[0]
		_open(FULL, 8, case[1])
		var took := _play(LIMIT_S)
		var hits := _of("hit").map(func(e: Dictionary) -> String: return e["strike"]["kind"])
		check_eq(fight.outcome, {"won": true, "reason": "core_destroyed"},
				"f=%.1f seed %d after %.0f s in phase %d, hits %s" % [case[0], case[1], took,
				fight.phase, hits])
		check(hits.is_empty(), "f=%.1f seed %d: untouched, but %s" % [case[0], case[1], hits])
		check(took > 75.0 and took < 240.0, "a real fight: %.0f s" % took)


## A dead lane, a pulse or a phase change must never leave a seed unwinnable.
func test_many_fights_are_winnable_untouched() -> void:
	var bad: Array = []
	for seed_value in range(100, 116):
		_open(FULL, 8, seed_value)
		_play(LIMIT_S)
		if not fight.outcome.get("won", false) or not _of("hit").is_empty():
			bad.append([seed_value, fight.outcome, _of("hit").map(func(e: Dictionary) -> Array:
				return [e["strike"]["kind"], snappedf(e["strike"]["t"], 0.1)])])
	check(bad.is_empty(), "seeds: %s" % [bad])


func test_doing_nothing_gets_the_rover_wrecked() -> void:
	_open()
	_play(LIMIT_S, false)
	check_eq(fight.outcome, {"won": false, "reason": "wrecked"})


func test_every_volley_is_warned_in_time() -> void:
	Tuning.FEED_DELAY = 0.5
	_open()
	var short := 0
	var t := 0.0
	while t < LIMIT_S and fight.outcome.is_empty():
		Link.advance(DT)
		var now := fight.step(DT)
		for e in now:
			if e["type"] == "warn" and fight.phase != Fight.SYNC \
					and e["volley"]["from"] - Link.now < Link.delay + Tuning.FEED_DELAY + 1.5:
				short += 1
		auto.tick(now)
		t += DT
	check_eq(short, 0, "warnings shorter than d + f + 1.5")


func test_a_missed_missile_raises_the_delay_and_running_out_loses() -> void:
	_open(FULL, 2)
	_play(1.0, false)
	var before_d := Link.delay
	var lands: float = Link.now + fight.missile_lead()
	check_eq(fight.fire_missile((fight.node_lane(lands) + 1) % 3), "")
	fight.rover.hull = 99
	_play(12.0, false)
	check_eq(_of("node")[0]["hit"], false)
	check(Link.delay > before_d + 0.1, "the miss cost delay: %.2f" % Link.delay)
	check_eq(fight.fire_missile(0), "")
	check_eq(fight.fire_missile(0), "NO MISSILES")
	_play(30.0, false)
	check_eq(fight.outcome, {"won": false, "reason": "out_of_missiles"})


## Timothy: the final level's one-way delay is 0.5 s, in every phase it is driven.
func test_the_delay_is_half_a_second_in_every_driven_phase() -> void:
	_open()
	fight.rover.hull = 99
	check_near(Link.delay, 0.5, 0.001, "at the start")
	for phase: int in [Fight.STATIC, Fight.SURGE]:
		fight.skip_to(phase)
		_play(2.0, false)
		check_near(Link.delay, 0.5, 0.05, Fight.NAMES[phase])


func test_the_jammer_pulses_the_delay_after_warning() -> void:
	_open()
	fight.rover.hull = 99
	_play(Tuning.SILENCE_PULSE_EVERY_S - 0.5, false)
	var calm := Link.delay
	check_eq(_of("pulse").size(), 1, "warned before it starts")
	_play(3.0, false)
	check_near(Link.delay, calm + Tuning.SILENCE_PULSE_DELAY, 0.05, "delay up")
	_play(6.0, false)
	check_near(Link.delay, calm, 0.05, "and back")


func test_in_sync_the_delay_is_zero_and_a_missed_window_loses() -> void:
	_open({"hull": 3, "shield": true, "turret": true, "lance": false})
	fight.rover.hull = 99
	while fight.phase != Fight.SYNC and fight.outcome.is_empty():
		_play(DT)
	check_eq(fight.phase, Fight.SYNC)
	check_near(Link.delay, 0.0, 0.001, "0.0 s IN SYNC")
	check_eq(fight.fire_lance(), "NOT FITTED")
	_play(Tuning.SILENCE_SYNC_S + 1.0)
	check_eq(fight.outcome, {"won": false, "reason": "sync_lost"})
