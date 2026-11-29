extends "res://missions/chase/ChaseRules.gd"
## The "encounter" chase on Mars. The rover drives up the road and the Echo walks
## towards it from ahead; the rover stops; the Echo charges; the rover reverses,
## and from there the rules are ChaseRules'. Phases: "approach" | "stop" |
## "look" | "charge" | "chase". step() also returns {type: <new phase>}.
##
## rover.distance is metres TRAVELLED, so it still rises in reverse: the road
## distance is then 2 * pivot - travelled (see road_m()).

const HELD: Array[String] = ["stop", "look", "charge"]   # the drive takes no commands
const WARN_LEAD_S := 1.5       # CB-003 fairness: d + f + this

var phase := "approach"
var phase_time := 0.0
var intro_time := 0.0
var ahead := Tuning.CHASE_ENC_APPEAR_M   # the Echo's metres up the road, until the chase
var pivot := 0.0                         # road distance where it stopped

var _road: Array[Dictionary] = []        # hazards, metres from where it stopped


func _init(road_hazards: Array[Dictionary] = []) -> void:
	super([])
	_road = road_hazards
	limit = Tuning.CHASE_ENC_SECONDS
	rover.distance = Tuning.CHASE_ENC_START_M


func apply(cmd: Dictionary) -> void:
	if not HELD.has(phase):
		super(cmd)


func step(dt: float) -> Array[Dictionary]:
	if phase == "chase":
		return super(dt)
	intro_time += dt
	phase_time += dt
	var events: Array[Dictionary] = []
	var from := rover.distance
	match phase:
		"approach":
			rover.step(dt)
			ahead -= rover.distance - from + Tuning.CHASE_ENC_WALK_MPS * dt
			if phase_time >= Tuning.CHASE_ENC_APPROACH_S:
				_enter("stop", events)
		"stop":
			_brake(dt)
			ahead -= rover.distance - from + Tuning.CHASE_ENC_WALK_MPS * dt
			if rover.speed <= 0.0:
				_enter("look", events)
		"look":
			_brake(dt)
			ahead -= Tuning.CHASE_ENC_WALK_MPS * dt
			if phase_time >= Tuning.CHASE_ENC_LOOK_S:
				pursuer_lane = rover.occupied_lane()
				_enter("charge", events)
		"charge":
			_brake(dt)
			ahead = maxf(ahead - Tuning.CHASE_ENC_RUN_MPS * dt, Tuning.CHASE_GAP_M)
			if ahead <= Tuning.CHASE_GAP_M:
				_reverse(events)
	return events


## Road distance of a point `travelled` metres along the rover's own path.
static func road_m(travelled: float, turned_at: float) -> float:
	return travelled if turned_at <= 0.0 else 2.0 * turned_at - travelled


func state() -> Dictionary:
	var s := super()
	s.merge({"phase": phase, "pivot": pivot, "ahead": ahead})
	return s


## Earth side: the hazards to warn of on telemetry `shown`, nearest first, one a
## lane: {lane, type, seconds}. They come from behind the camera, so each warning
## leads its hazard by at least d + f + 1.5 s.
static func warnings(road_hazards: Array[Dictionary], shown: Dictionary, delay: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if shown.get("phase", "") != "chase" or shown.get("outcome", "") != "":
		return out
	var lead := delay + Tuning.FEED_DELAY + WARN_LEAD_S + Tuning.CHASE_ENC_WARN_EXTRA_S
	var cruise: float = Tuning.RUN_SPEEDS[int(shown["speed_step"])]
	var lanes := {}
	for h in road_hazards:
		var seconds: float = (float(h["at"]) - float(shown["distance"])) / cruise
		if seconds > 0.0 and seconds <= lead and not lanes.has(h["lane"]):
			lanes[h["lane"]] = true
			out.append({"lane": h["lane"], "type": h["type"], "seconds": seconds})
	return out


## Slows to a stop on the scripted brake; lane changes and jumps already under
## way still finish.
func _brake(dt: float) -> void:
	var from := rover.distance
	var speed := move_toward(rover.speed, 0.0,
		Tuning.RUN_SPEEDS[Tuning.RUN_START_STEP] / Tuning.CHASE_ENC_STOP_S * dt)
	rover.step(dt)
	rover.speed = speed
	rover.distance = from + speed * dt


func _enter(next: String, events: Array[Dictionary]) -> void:
	phase = next
	phase_time = 0.0
	events.append({"type": next})


## The Echo is CHASE_GAP_M up the road: from here it is behind the rover's travel.
func _reverse(events: Array[Dictionary]) -> void:
	pivot = rover.distance
	gap = Tuning.CHASE_GAP_M
	hazards = []
	for h in _road:
		hazards.append(h.merged({"at": float(h["at"]) + pivot}, true))
	_tracks = [Vector2(0.0, rover.occupied_lane())]
	_enter("chase", events)
