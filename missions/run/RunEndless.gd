class_name RunEndless
extends Node
## Endless prospecting (CB-002 §2.2): keeps the generated road RUN_AHEAD_M ahead
## of the TRUE rover, hands each new chunk to the course, sky, road stream and
## dressing, frees what the DISPLAYED rover has left behind, and lets the delay
## grow with distance from the relay.

## A chunk was appended (Run adds its slope changes and dust storms).
signal chunk_added(chunk: Dictionary)

var gen: RunGenerator
var level: RunLevel
## < 1 with the Relay upgrade (the delay grows more slowly).
var relay_factor := 1.0

var _road: RunRoadStream
var _course: RunCourse
var _sky: RunSky
var _dressing: RunDressing
var _road_to := 0.0
var _delay_in := 0.0
var _scout: RunGenerator             # same seed, run ahead only to find pads
var _pads: Array[float] = []


## Generates the road far enough ahead of `start` to build the world.
func setup(site: String, run_seed: int, start: float, difficulty := 0,
		chunks: Array = []) -> RunLevel:
	gen = RunGenerator.new(site, run_seed, difficulty)
	_scout = RunGenerator.new(site, run_seed, difficulty)
	gen.script_ids = chunks.duplicate()
	_scout.script_ids = chunks.duplicate()
	_pads.clear()
	level = RunLevel.endless(gen.site_id)
	level.difficulty = difficulty
	_generate_to(start + Tuning.RUN_AHEAD_M)
	return level


## Builds the first stretch of the world into the mission's nodes.
func attach(road: RunRoadStream, course: RunCourse, sky: RunSky, dressing: RunDressing,
		from: float, start: float) -> void:
	_road = road
	_course = course
	_sky = sky
	_dressing = dressing
	_course.build(level, INF)
	_sky.build(level, INF)
	var whole := floori((level.length - 2.0 - from) / Tuning.RUN_ROAD_CHUNK_M)
	_road_to = from + whole * Tuning.RUN_ROAD_CHUNK_M
	_road.start(level.road_snapshot(), from, _road_to, start - 45.0, start + Tuning.RUN_ROAD_NEAR_M,
		false)
	var d := from
	while d < _road_to - 0.001:
		_dressing.add_range(level, d, d + Tuning.RUN_ROAD_CHUNK_M)
		d += Tuning.RUN_ROAD_CHUNK_M


## Every frame: grow ahead of the TRUE rover, free behind the displayed one.
func update(delta: float, true_distance: float, shown: float) -> void:
	for chunk in _generate_to(true_distance + Tuning.RUN_AHEAD_M):
		_course.add_entries(chunk["hazards"])
		_sky.add_events(chunk["events"])
	while _road_to + Tuning.RUN_ROAD_CHUNK_M + 2.0 <= level.length:
		var to := _road_to + Tuning.RUN_ROAD_CHUNK_M
		_road.add_range(level.road_snapshot(), _road_to, to, false)
		_dressing.add_range(level, _road_to, to)
		_road_to = to
	var behind := shown - Tuning.RUN_BEHIND_M
	_course.prune(behind)
	_sky.prune(behind)
	_road.prune(behind)
	_dressing.prune(behind)
	_delay_in -= delta
	if _delay_in <= 0.0:
		_delay_in = Tuning.RUN_DELAY_UPDATE_S
		Link.ramp_delay(RunDifficulty.delay_at(true_distance, gen.difficulty, relay_factor),
			Tuning.RUN_DELAY_UPDATE_S)


## Distance along the road of the first uplink pad at or past `d`, however far
## beyond the road built so far.
func next_pad(d: float) -> float:
	while _pads.is_empty() or _pads[-1] < d:
		_pads.append_array(_scout.next_chunk()["pads"])
	for pad in _pads:
		if pad >= d:
			return pad
	return _pads[-1]


## Appends chunks until the road reaches `distance`; returns the new ones.
func _generate_to(distance: float) -> Array[Dictionary]:
	var added: Array[Dictionary] = []
	while level.length < distance:
		var chunk := gen.next_chunk()
		level.append_chunk(chunk)
		added.append(chunk)
		chunk_added.emit(chunk)
	return added
