extends "res://tests/TestCase.gd"
## CB-005: asteroids aimed at where the rover will be, a little ahead of or
## behind it and as wide as the road, so the dodge is W or S.

const DT := 1.0 / 60.0
const LAST_CHANCE_S := 1.5   # the order lands this long before impact (d + f + 1.5 s)

var _sky: RunSky


func before() -> void:
	Link.auto_step = false
	Link.reset(0.0)


func after() -> void:
	if _sky != null:
		_sky.free()
		_sky = null
	Link.reset(0.0)
	Link.auto_step = true


func test_it_aims_at_where_the_rover_will_be_and_covers_the_road() -> void:
	for offset: float in [-Tuning.RUN_AIM_OFFSET_M, 0.0, Tuning.RUN_AIM_OFFSET_M]:
		var run := _launch(offset)
		var rover: RunRover = run["rover"]
		var item: Dictionary = run["item"]
		check_eq(item["lanes"].size(), Tuning.RUN_LANES, "no lane to change into")
		_drive(rover, item["impact_at"] - Link.now)
		check_near(rover.distance - (item["at"] - offset), 0.0, 0.5, "aimed from where it will be")
		_drive(rover, 0.1)
		check_eq(rover.hull, Tuning.HULL_MAX - 1, "offset %.0f: holding speed is hit" % offset)
		check_near(_sky.impact_log[-1], item["at"], 0.01, "lands on the marker")
		_sky.free()
		_sky = null


func test_a_change_of_speed_away_from_it_escapes_even_late() -> void:
	# lands behind: speed up; lands ahead: brake; dead on: either
	var cases := [[-1.0, "speed_up"], [1.0, "slow_down"], [0.0, "speed_up"], [0.0, "slow_down"]]
	for c: Array in cases:
		var run := _launch(c[0] * Tuning.RUN_AIM_OFFSET_M)
		var rover: RunRover = run["rover"]
		var item: Dictionary = run["item"]
		_drive(rover, item["impact_at"] - Link.now - LAST_CHANCE_S)
		rover.apply({"type": c[1]})
		_drive(rover, LAST_CHANCE_S + 0.1)
		check_eq(rover.hull, Tuning.HULL_MAX, "offset %+.0f, %s: dodged" % [c[0], c[1]])
		_sky.free()
		_sky = null
	check(Tuning.RUN_FALL_S >= Tuning.RUN_RELAY_DELAY_MAX + Tuning.FEED_DELAY + LAST_CHANCE_S,
		"warned in time at the longest delay")


func test_it_is_a_later_kind_on_clear_road() -> void:
	var seen := 0
	for run_seed in 20:
		var gen := RunGenerator.new("plains_of_dust", run_seed, 3)
		var events := []
		var hazards := []
		while gen.distance < 600.0:
			var chunk := gen.next_chunk()
			events.append_array(chunk["events"])
			hazards.append_array(chunk["hazards"])
		for e: Dictionary in events:
			if not e.get("aim", false):
				continue
			seen += 1
			for other: Dictionary in events + hazards:
				if other != e and other["type"] != "dust_storm":
					check(absf(other["at"] - e["at"]) >= 80.0, "seed %d: room to change speed" % run_seed)
	check(seen > 0, "they appear from level 3")
	var low := RunGenerator.new("plains_of_dust", 1, 1)
	while low.distance < 600.0:
		for e: Dictionary in low.next_chunk()["events"]:
			check(not e.get("aim", false), "not before")


## A rover at speed step 1 and an aimed rock that has just been launched at it.
func _launch(offset: float) -> Dictionary:
	Link.reset(0.0)
	var level := RunLevel.endless("deep_canyon")
	level.append_chunk({"slope": 0.0, "length": 600.0,
		"events": [{"type": "falling_rock", "aim": true, "at": 200.0}]})
	_sky = RunSky.new()
	tree.root.add_child(_sky)
	_sky.build(level, INF)
	_sky.impacted.connect(func(at: Vector3) -> void: _sky.impact_log.append(-at.z))
	var item: Dictionary = _sky.items[0]
	item["offset"] = offset
	var rover := RunRover.new()
	rover.level = level
	rover.distance = 100.0
	while item["state"] == RunSky.WAIT:
		_drive(rover, DT)
	return {"rover": rover, "item": item}


func _drive(rover: RunRover, seconds: float) -> void:
	for i in maxi(roundi(seconds / DT), 1):
		Link.advance(DT)
		rover.step(DT)
		_sky.tick(rover)
