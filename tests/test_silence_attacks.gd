extends "res://tests/TestCase.gd"
## The Silence's attacks (CB-005): very hard, but always survivable under delay.

const Attacks := preload("res://bosses/silence/SilenceAttacks.gd")
const Hazards := preload("res://bosses/silence/SilenceHazards.gd")
const Pilot := preload("res://bosses/silence/SilencePilot.gd")
const DT := 1.0 / 60.0

var rover: RunRover
var hazards: Hazards
var _lost := 0


func before() -> void:
	Link.auto_step = false
	Link.reset(1.4)
	rover = RunRover.new()
	rover.hull = 99
	hazards = Hazards.new()
	_lost = 0
	Link.command_arrived.connect(_on_arrived)


func after() -> void:
	Link.command_arrived.disconnect(_on_arrived)
	Tuning.FEED_DELAY = 0.0
	Link.reset(0.0)
	Link.auto_step = true


func _on_arrived(cmd: Dictionary) -> void:
	if hazards.allows(rover, Link.now):
		rover.apply(cmd)
	else:
		_lost += 1


func _run(seconds: float, each := Callable()) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	for i in ceili(seconds / DT):
		Link.advance(DT)
		if each.is_valid():
			each.call()
		rover.step(DT)
		events.append_array(hazards.step(rover, Link.now))
	return events


func _hits(events: Array[Dictionary]) -> int:
	return events.filter(func(e: Dictionary) -> bool: return e["type"] == "hit").size()


## A perfect pilot survives any sequence of volleys, at the worst delay too.
func test_every_volley_is_survivable_under_delay() -> void:
	for case: Array in [[1.4, 0.0, 1], [3.6, 0.0, 2], [2.0, 1.4, 3]]:
		Link.reset(case[0])
		Tuning.FEED_DELAY = case[1]
		rover = RunRover.new()
		rover.hull = 99
		hazards = Hazards.new()
		var rng := RandomNumberGenerator.new()
		rng.seed = case[2]
		var pilot := Pilot.new(rover.lane)
		var state := {"next": 0.0, "made": 0, "last": "", "kinds": {}}
		var lead: float = Link.delay + Tuning.FEED_DELAY + Tuning.SILENCE_MARGIN_S
		var each := func() -> void:
			if state["made"] < 150 and Link.now >= state["next"] - lead:
				var phase: int = (state["made"] / 20) % 3
				var pattern := Attacks.pick(phase, state["last"], rng)
				var v := Attacks.make(pattern, maxf(state["next"], Link.now + lead), rng)
				hazards.add(v)
				pilot.plan(v, Link.now)
				state["made"] += 1
				state["last"] = pattern
				state["kinds"][pattern] = true
				state["next"] = Attacks.next_from(v, phase)
			pilot.tick(Link.now, Link.delay, func(c: Dictionary) -> void: Link.send(c))
		var events := _run(600.0, each)
		check_eq(state["made"], 150, "made")
		check(state["kinds"].size() >= 7, "patterns seen: %s" % [state["kinds"].keys()])
		check_eq(_hits(events), 0, "hits at d=%.1f f=%.1f: %s" % [case[0], case[1],
				events.filter(func(e: Dictionary) -> bool: return e["type"] == "hit").slice(0, 3)])
		check_eq(_lost, 0, "commands lost")


func test_driving_straight_on_is_hit() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var at := 2.0
	for i in 20:
		var v := Attacks.make("rocks", at, rng)
		hazards.add(v)
		at = Attacks.next_from(v, 0)
	check(_hits(_run(at)) > 5, "standing still is punished")


func test_a_shockwave_is_jumped_not_steered() -> void:
	var v := Attacks.make("wave", 2.0, RandomNumberGenerator.new())
	hazards.add(v)
	check_eq(_hits(_run(3.0)), 1, "on the ground")
	hazards.add(Attacks.make("wave", 5.0, RandomNumberGenerator.new()))
	check_eq(_hits(_run(3.0, func() -> void:
		if absf(Link.now - (5.0 - Tuning.RUN_JUMP_S * 0.5)) < DT * 0.5:
			rover.apply({"type": "jump"}))), 0, "in the air")


func test_a_flooded_lane_burns_once() -> void:
	var flood := {"kind": "flood", "lane": 1, "t": 1.0, "until": 4.0, "done": false}
	hazards.add({"from": 1.0, "to": 4.0, "strikes": [flood], "steps": [], "jump_at": -1.0})
	check_eq(_hits(_run(5.0)), 1, "one burn for one flood")


## The jammer's dead lane: commands arriving while the rover is in it are lost.
func test_commands_are_lost_in_a_deaf_lane() -> void:
	var deaf := {"kind": "deaf", "lane": 1, "t": 1.0, "until": 4.0, "done": false}
	hazards.add({"from": 1.0, "to": 4.0, "strikes": [deaf], "steps": [], "jump_at": -1.0})
	Link.send({"type": "lane_left"})        # arrives at 1.4, inside the window
	_run(2.0)
	check_eq(rover.lane, 1, "nothing heard")
	check_eq(_lost, 1)
	_run(3.0)
	Link.send({"type": "lane_left"})
	_run(2.0)
	check_eq(rover.lane, 0, "heard again once it lifts")


func test_a_titan_wall_needs_an_interceptor() -> void:
	var rng := RandomNumberGenerator.new()
	hazards.add(Attacks.make("titan", 3.0, rng))
	check_eq(_hits(_run(4.0)), 1, "no lane is open by itself")
	hazards.add(Attacks.make("titan", 8.0, rng))
	_run(2.0)
	check_eq(hazards.clear_lane(1, Link.now), 1, "one boulder blown")
	check_eq(_hits(_run(3.0)), 0, "through the gap")


func test_the_auto_turret_shoots_one_rock_then_cools() -> void:
	hazards.turret = true
	for at: float in [1.0, 2.0]:
		var rock := {"kind": "rock", "lane": 1, "t": at, "until": at, "done": false}
		hazards.add({"from": at, "to": at, "strikes": [rock], "steps": [], "jump_at": -1.0})
	var events := _run(3.0)
	check_eq(events.filter(func(e: Dictionary) -> bool: return e["type"] == "turret").size(), 1)
	check_eq(_hits(events), 1)
