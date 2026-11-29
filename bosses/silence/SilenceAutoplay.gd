extends RefCounted
## The scripted win (--autoplay): drives through every volley, calls the
## interceptor on titan walls, and fires each phase's weapon at what it can see.
## Owner: final boss. Call tick() after fight.step() with its events.

const Pilot := preload("res://bosses/silence/SilencePilot.gd")
const Fight := preload("res://bosses/silence/SilenceFight.gd")
const LOOK_S := 0.9           # live driving looks this far ahead
const AIM_MARGIN_S := 0.35    # a shot lands at least this far inside a beat

var fight: Fight
var _pilot: Pilot
var _titan := {}              # a wall still waiting for its interceptor


func _init(the_fight: Fight) -> void:
	fight = the_fight
	_pilot = Pilot.new(fight.rover.lane)


func tick(events: Array[Dictionary]) -> void:
	for e in events:
		if e["type"] == "warn":
			_plan(e["volley"])
		elif e["type"] == "phase" or e["type"] == "lost":
			_pilot.reset(_heading())
	if not fight.outcome.is_empty():
		return
	if fight.phase == Fight.SYNC:
		_drive_live()
		_lance()
		return
	_pilot.tick(Link.now, Link.delay, func(c: Dictionary) -> void: Link.send(c))
	if not _titan.is_empty() and fight.fire_interceptor(_titan["lane"]) == "":
		_titan = {}
	if fight.phase == Fight.BOMBARDMENT:
		_missile()
	elif fight.phase == Fight.STATIC:
		_laser()


## The lane the rover ends up in once the commands still in flight arrive.
func _heading() -> int:
	var lane := fight.rover.lane
	for c in Link.in_flight_commands():
		var step: int = {"lane_left": -1, "lane_right": 1}.get(c["cmd"]["type"], 0)
		lane = clampi(lane + step, 0, Tuning.RUN_LANES - 1)
	return lane


func _plan(v: Dictionary) -> void:
	if fight.phase == Fight.SYNC:
		return
	if v["pattern"] == "titan":
		_titan = {"lane": _pilot.lane}
		v = v.merged({"steps": [{"lane": _pilot.lane, "from": v["from"], "to": v["to"]}]}, true)
	_pilot.plan(v, Link.now)


## One missile per node still standing, each on a beat of its own.
func _missile() -> void:
	if fight.flying.size() >= fight.nodes:
		return
	var lands: float = Link.now + fight.missile_lead()
	var into := fposmod(lands, Tuning.SILENCE_NODE_BEAT_S)
	if into < Tuning.SILENCE_NODE_SLIDE_S + AIM_MARGIN_S \
			or into > Tuning.SILENCE_NODE_BEAT_S - AIM_MARGIN_S:
		return
	for m in fight.flying:
		if absf(m["lands_at"] - lands) < Tuning.SILENCE_NODE_BEAT_S:
			return
	fight.fire_missile(fight.node_lane(lands))


func _laser() -> void:
	var seen := Link.now - Tuning.FEED_DELAY
	var lane := fight.marked_lane(seen)
	var lands: float = Link.now + float(fight.arsenal.info(Fight.LASER)["lead_s"])
	if lane >= 0 and fight.static_cycle(lands) == fight.static_cycle(seen):
		fight.fire_laser(lane)


## IN SYNC: the link is live, so steer by what is about to strike.
func _drive_live() -> void:
	for c in Link.in_flight_commands():
		if c["cmd"]["type"] != "fire":
			return
	var at := fight.rover.occupied_lane()
	if absf(fight.rover.x - RunRover.lane_x(fight.rover.lane)) > 0.05:
		return
	for s in fight.hazards.strikes():
		if s["kind"] == "wave" and s["t"] - Link.now <= Tuning.RUN_JUMP_S * 0.5 \
				and not fight.rover.airborne():
			Link.send({"type": "jump"})
			return
	var core := fight.core_lane(Link.now + 0.2)
	var want := -1
	for lane: int in [core, at, 0, 1, 2]:
		if _clear(at, lane):
			want = lane
			break
	if want >= 0 and want != at:
		Link.send({"type": "lane_right" if want > at else "lane_left"})


## Nothing strikes `to`, or the lanes crossed on the way, soon.
func _clear(from: int, to: int) -> bool:
	for s in fight.hazards.strikes():
		if s["kind"] == "wave" or s["lane"] < mini(from, to) or s["lane"] > maxi(from, to):
			continue
		var reach := LOOK_S if s["lane"] == to else Tuning.RUN_LANE_CHANGE_S * 2.0
		if s["lane"] == from and s["lane"] != to:
			continue
		if s["t"] - Link.now <= reach and s["until"] >= Link.now:
			return false
	return true


func _lance() -> void:
	var t: float = Link.now + Tuning.TACHYON_DELAY
	if fight.core_open(t) and fight.core_lane(t) == fight.rover.occupied_lane():
		fight.fire_lance()
