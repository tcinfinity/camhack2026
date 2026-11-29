extends RefCounted
## The chase finale (CB-004): the Mars side, pure and deterministic. An unarmed
## rover, the Echo on its tracks, hazards in the road. The Echo takes the rover's
## lane CHASE_FOLLOW_LAG_S late, `gap` metres behind, so: drive in the marked
## lane, then leave it just before the interceptor arrives.
##
## The interceptor (combat/) owns the missiles and the hit test. Feed it
## targets(), call missile_fired() when one leaves and resolve() when it lands.
## Rover commands ("lane_left", "lane_right", "jump", "speed_up", "slow_down")
## arrive through apply(). Speed decides who gains: see _creep().
## step() returns events: {type: "rock"|"crack"|"ram"|"over"}.

var rover := RunRover.new()
var time := 0.0
var gap := Tuning.CHASE_GAP_M
var pursuer_lane := 1
var pursuer_hits := 0          # real missile hits taken
var rover_hits := 0
## "" while it runs, then "destroyed" (the Echo) | "escaped" | "caught".
var outcome := ""
var limit := Tuning.CHASE_SECONDS   # seconds of chase before it has escaped
var floor_gap := 0.0           # while missiles remain it gets no closer than this
var far_gap := Tuning.CHASE_GAP_M   # where it starts, and the furthest it is left
var closing := 0.0             # m/s it is gaining (negative: dropping back)
## {type: "rock"|"crack", lane, at}, sorted by distance. A crack can be jumped.
var hazards: Array[Dictionary] = []

var _held := -1.0              # the distance it keeps for now; speed moves it
var _in_air := false           # a missile is on its way
var _charging := false         # no missiles left: nothing holds it off
var _destroyed_at := 0.0       # road distance where it fell
var _tracks: Array[Vector2] = []   # (time, rover lane) at each change
var _next_hazard := 0


func _init(road_hazards: Array[Dictionary] = []) -> void:
	hazards = road_hazards
	_tracks.append(Vector2(0.0, rover.occupied_lane()))


func apply(cmd: Dictionary) -> void:
	if cmd.get("type", "") in ["lane_left", "lane_right", "jump", "speed_up", "slow_down"]:
		rover.apply(cmd)


func step(dt: float) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if outcome != "":
		rover.step(dt)   # it drives on while the outcome is on screen
		return events
	time += dt
	var from := rover.distance
	rover.step(dt)
	_follow()
	var was := gap
	var at_held := gap >= usual_gap() - 0.05
	_creep(dt)
	if at_held and not _charging:
		gap = usual_gap()   # with nothing to make up, it is where it keeps
	_hit_hazards(from, events)
	if _charging:
		gap -= Tuning.CHASE_CHARGE_MPS * dt
	else:
		if not at_held:   # making up what a hit or a miss cost
			gap = minf(gap + Tuning.CHASE_GAP_RECOVER_MPS * dt, usual_gap())
		gap = maxf(gap, floor_gap)
	closing = clampf((was - gap) / dt, -3.0, 3.0)
	if gap <= Tuning.CHASE_RAM_GAP_M:
		_damage()
		events.append({"type": "ram"})
		if _charging:
			_end("caught", events)
		else:
			gap = usual_gap()
	if outcome == "" and time >= limit and not _in_air and not _charging:
		_end("escaped", events)
	return events


## The distance it drops back to after closing.
func usual_gap() -> float:
	return far_gap if _held < 0.0 else _held


## The speed the player holds moves the distance it keeps: it gains at cruise,
## faster when slowed, and drops back at top speed.
func _creep(dt: float) -> void:
	var rate := -Tuning.CHASE_GAIN_MPS
	if rover.speed_step > Tuning.RUN_START_STEP:
		rate = Tuning.CHASE_DROP_MPS
	elif rover.speed_step < Tuning.RUN_START_STEP:
		rate *= 2.0
	_held = clampf(usual_gap() + rate * dt, Tuning.CHASE_MIN_GAP_M, far_gap)


## The targets as the interceptor sees them: it steers along its lane onto the
## stretch the Echo has reached, so a change of speed after the call does not
## spoil it. `at` is the strike's mark.
func guided_targets(at: float) -> Array:
	var echo := pursuer_distance()
	return targets().map(func(t: Dictionary) -> Dictionary:
		return t.merged({"at": at + float(t["at"]) - echo}, true))


func missile_fired() -> void:
	_in_air = true


## The missile landed and caught `hit_ids` (of targets()). Returns
## {pursuer_hit, rover_hit, fake_hit, destroyed}.
func resolve(hit_ids: Array, missiles_left: int) -> Dictionary:
	_in_air = false
	var result := {"pursuer_hit": hit_ids.has("pursuer"), "rover_hit": hit_ids.has("rover"),
		"fake_hit": false, "destroyed": false}
	if result["rover_hit"]:
		_damage()
		rover.speed = Tuning.CHASE_HAZARD_SPEED
	if result["pursuer_hit"]:
		pursuer_hits += 1
		if pursuer_hits >= Tuning.CHASE_HITS_TO_DESTROY:
			_destroyed_at = pursuer_distance()
			outcome = "destroyed"
			result["destroyed"] = true
	else:
		result["fake_hit"] = hit_ids.any(func(id: String) -> bool: return id.begins_with("fake"))
		gap = maxf(gap - Tuning.CHASE_MISS_CLOSE_M, Tuning.CHASE_RAM_GAP_M + 0.1)
	if missiles_left <= 0 and outcome == "":
		_charging = true
	return result


func pursuer_distance() -> float:
	return _destroyed_at if outcome == "destroyed" else rover.distance - gap


## The Echo is down: nothing is left on the road beyond it.
func clear_road() -> void:
	var from := pursuer_distance()
	hazards = hazards.filter(func(h: Dictionary) -> bool: return float(h["at"]) <= from)


## Lanes of the copies it projects once hurt (the second beat).
func fake_lanes() -> Array[int]:
	var lanes: Array[int] = []
	if pursuer_hits > 0 and outcome == "":
		for lane in Tuning.RUN_LANES:
			if lane != pursuer_lane:
				lanes.append(lane)
	return lanes


## What a blast can catch, now: {id, lane, at}.
func targets() -> Array:
	var out := [
		{"id": "pursuer", "lane": pursuer_lane, "at": pursuer_distance()},
		{"id": "rover", "lane": rover.occupied_lane(), "at": rover.distance},
	]
	var fakes := fake_lanes()
	for i in fakes.size():
		out.append({"id": "fake_%d" % (i + 1), "lane": fakes[i], "at": pursuer_distance()})
	return out


## Earth side: where the Echo in the telemetry `shown` will be in `seconds`. The
## cruising speed, not the momentary one: the rover is back up to it in under a
## second after a hit.
static func aim(shown: Dictionary, seconds: float) -> float:
	var speed: float = Tuning.RUN_SPEEDS[int(shown["speed_step"])]
	return float(shown["distance"]) + speed * seconds - float(shown["gap"])


## Telemetry snapshot.
func state() -> Dictionary:
	var s := rover.get_true_state()
	s.merge({"gap": rover.distance - pursuer_distance(), "pursuer_lane": pursuer_lane,
		"pursuer_x": RunRover.lane_x(pursuer_lane), "pursuer_hits": pursuer_hits,
		"outcome": outcome, "fakes": fake_lanes(), "closing": closing})
	return s


func _follow() -> void:
	var lane := rover.occupied_lane()
	if lane != int(_tracks[-1].y):
		_tracks.append(Vector2(time, lane))
	while _tracks.size() > 1 and _tracks[1].x <= time - Tuning.CHASE_FOLLOW_LAG_S:
		_tracks.pop_front()
	pursuer_lane = int(_tracks[0].y)


func _hit_hazards(from: float, events: Array[Dictionary]) -> void:
	while _next_hazard < hazards.size() and float(hazards[_next_hazard]["at"]) <= rover.distance:
		var h := hazards[_next_hazard]
		_next_hazard += 1
		if float(h["at"]) <= from or int(h["lane"]) != rover.occupied_lane() \
				or (h["type"] == "crack" and rover.airborne()):
			continue
		_damage()
		rover.speed = Tuning.CHASE_HAZARD_SPEED
		gap -= Tuning.CHASE_HAZARD_CLOSE_M
		events.append({"type": h["type"]})


## Hurt, never destroyed: being caught does not wreck the rover.
func _damage() -> void:
	rover_hits += 1
	rover.hull = maxi(rover.hull - 1, 1)


func _end(how: String, events: Array[Dictionary]) -> void:
	outcome = how
	events.append({"type": "over"})
