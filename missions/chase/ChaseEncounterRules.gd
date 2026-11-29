extends "res://missions/chase/ChaseRules.gd"
## The "encounter" chase on Mars. The rover drives up the road and the Echo walks
## towards it from ahead; the rover stops; the Echo charges; the rover turns
## round and flees, the Echo behind it and gaining, and from there the rules are
## ChaseRules'. Phases: "approach" | "stop" | "look" | "charge" | "chase".
## step() also returns {type: <new phase>}.
##
## rover.distance is metres travelled; the turn is hidden by Earth's fade, so it
## simply carries on.

const HELD: Array[String] = ["stop", "look", "charge"]   # the drive takes no commands

var phase := "approach"
var phase_time := 0.0
var intro_time := 0.0
var ahead := Tuning.CHASE_ENC_APPEAR_M   # the Echo's metres up the road, until the chase
var pivot := 0.0                         # metres driven when it turned round

var _road: Array[Dictionary] = []        # hazards, metres from where it stopped


func _init(road_hazards: Array[Dictionary] = []) -> void:
	super([])
	_road = road_hazards
	limit = Tuning.CHASE_ENC_SECONDS
	floor_gap = Tuning.CHASE_ENC_FLOOR_M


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
			ahead = maxf(ahead - Tuning.CHASE_ENC_RUN_MPS * dt, Tuning.CHASE_ENC_CLOSE_M)
			if ahead <= Tuning.CHASE_ENC_CLOSE_M:
				_turn_round(events)
	return events


## It closes the whole time: staging, never a catch while missiles remain.
func usual_gap() -> float:
	return lerpf(Tuning.CHASE_ENC_GAP_M, Tuning.CHASE_ENC_END_GAP_M, clampf(time / limit, 0.0, 1.0))


func state() -> Dictionary:
	var s := super()
	s.merge({"phase": phase, "ahead": ahead})
	return s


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


## Turned round: the Echo is behind, and the road's hazards are ahead.
func _turn_round(events: Array[Dictionary]) -> void:
	pivot = rover.distance
	gap = Tuning.CHASE_ENC_GAP_M
	hazards = []
	for h in _road:
		hazards.append(h.merged({"at": float(h["at"]) + pivot}, true))
	_tracks = [Vector2(0.0, rover.occupied_lane())]
	_enter("chase", events)
