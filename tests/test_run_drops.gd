extends "res://tests/TestCase.gd"
## CB-005: an impact sometimes leaves a meteor chunk (a rarer mineral) or a
## power-up crate further down its lane, scooped by driving through it.

const Sieve = preload("res://data/Sieve.gd")

var _drops: RunDrops
var _story: Dictionary


func before() -> void:
	_story = GameState.story
	GameState.story = {}
	GameState.demo_mode = false
	Link.auto_step = false
	Link.reset(1.4)
	RunState.begin("prospect", "plains_of_dust", 8)
	var level := RunLevel.endless("plains_of_dust")
	level.append_chunk({"slope": 0.0, "length": 900.0})
	_drops = RunDrops.new()
	_drops.setup(level, "plains_of_dust", 3)
	_drops.chance = 1.0
	tree.root.add_child(_drops)


func after() -> void:
	_drops.free()
	GameState.story = _story
	GameState.demo_mode = false
	GameState.flags.erase("powerups")
	RunState.active = false
	Link.reset(0.0)
	Link.auto_step = true


func test_the_drop_lands_far_enough_on_to_steer_for_it() -> void:
	var rover := _rover(100.0)
	_drops.impact(100.0, 2, rover)
	check_eq(_drops.items.size(), 1, "left behind")
	var item: Dictionary = _drops.items[0]
	check_eq(item["lane"], 2, "on its lane")
	var lead: float = (item["at"] - rover.distance) / rover.speed
	check(lead >= Link.delay + Tuning.FEED_DELAY + 1.5, "%.1f s to steer" % lead)


func test_only_sometimes_and_never_in_the_demo() -> void:
	_drops.chance = Tuning.RUN_DROP_CHANCE
	for i in 100:
		_drops.impact(100.0, 1, _rover(100.0))
	check(_drops.items.size() > 15 and _drops.items.size() < 70, "%d of 100" % _drops.items.size())
	var before_n := _drops.items.size()
	_drops.chance = 1.0
	GameState.demo_mode = true
	_drops.impact(100.0, 1, _rover(100.0))
	check_eq(_drops.items.size(), before_n, "--demo")


func test_a_chunk_rides_in_the_hold_until_banked() -> void:
	_drops.impact(100.0, 1, _rover(100.0))
	var item: Dictionary = _drops.items[0]
	item["power"] = ""
	var rover := _rover(item["at"] + 1.0)
	rover.lane = 0
	rover.x = RunRover.lane_x(0)
	_drops.collide(rover, item["at"] - 1.0)
	check(RunState.specimens.is_empty(), "another lane misses it")
	rover = _rover(item["at"] + 1.0)
	_drops.collide(rover, item["at"] - 1.0)
	var res: String = item["mineral"]
	check_eq(res, "vantrium", "the site's rarest surface mineral")
	check_eq(RunState.specimens.get(res, 0), Tuning.RUN_DROP_UNITS, "aboard")
	check_eq(RunState.load, 0, "takes no hold space")
	RunState.bank()
	check(RunState.specimens.is_empty(), "sent up")
	RunState.add_specimen(res, 4)
	var result := RunState.finish("destroyed")
	check_eq(result["specimens"], {res: Tuning.RUN_DROP_UNITS}, "the unbanked ones are lost")
	var paid: Dictionary = Sieve.earnings(result)
	check_eq(paid[res], Tuning.RUN_DROP_UNITS, "and the banked ones pay out")


func test_a_return_salvages_a_share_of_the_chunks() -> void:
	RunState.add_specimen("vantrium", 4)
	var result := RunState.finish("returned", 0.5)
	check_eq(result["specimens"], {"vantrium": 2}, "half")


func test_a_crate_fills_the_power_up_slot() -> void:
	GameState.flags["powerups"] = true
	_drops.impact(100.0, 1, _rover(100.0))
	var item: Dictionary = _drops.items[0]
	item["power"] = "shield"
	var rover := _rover(item["at"] + 1.0)
	_drops.collide(rover, item["at"] - 1.0)
	check_eq(rover.powerup, "shield", "in the slot")


func _rover(distance: float) -> RunRover:
	var rover := RunRover.new()
	rover.distance = distance
	rover.speed = 12.0
	return rover
