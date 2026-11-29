class_name IceRover
extends RunRover
## The Run rover on icy ground: commands that would take effect on ice wait and
## fire at the patch exit, ice tyres change lanes slowly, the cold drains the battery.

var ice: IceTrack = null
## Battery drain multiplier for the site (cold).
var drain_mult := 1.0

var _waiting: Array[Dictionary] = []   # {type, exit, cmd}, in arrival order
var _lane_mult := 1.0   # duration multiplier of the lane change under way


func apply(cmd: Dictionary) -> void:
	var type := str(cmd.get("type", ""))
	var exit := -1.0 if ice == null else ice.defer_to(type, occupied_lane(), distance)
	if exit < 0.0:
		_take_effect(cmd)
	else:
		_waiting.append({"type": type, "exit": exit, "cmd": cmd})


func step(dt: float) -> void:
	var from_x := x
	var flat_battery := battery
	super.step(dt)
	battery = maxf(flat_battery - (flat_battery - battery) * drain_mult, 0.0)
	if _lane_mult > 1.0:
		var lateral := Tuning.RUN_LANE_WIDTH / (Tuning.RUN_LANE_CHANGE_S * _lane_mult)
		x = move_toward(from_x, lane_x(lane), lateral * dt)
		if is_equal_approx(x, lane_x(lane)):
			_lane_mult = 1.0
	while not _waiting.is_empty() and distance >= _waiting[0]["exit"]:
		var held: Dictionary = _waiting.pop_front()
		_take_effect(held["cmd"])


## A lane change keeps the pace of the surface it starts on.
func _take_effect(cmd: Dictionary) -> void:
	var from_lane := lane
	var mult := 1.0 if ice == null else ice.lane_change_mult(occupied_lane(), distance)
	super.apply(cmd)
	if lane != from_lane:
		_lane_mult = mult


## Telemetry also carries what is waiting for grip, so markers can show it.
func get_true_state() -> Dictionary:
	var state := super.get_true_state()
	state["waiting"] = _waiting.duplicate(true)
	state["lane_mult"] = _lane_mult
	return state


## A copy of what Earth last saw, for predicting where commands land.
static func predictor(state: Dictionary, road: RunLevel, end: float, track: IceTrack) -> IceRover:
	var base := RunRover.from_state(state, road, end)
	var r := IceRover.new()
	for key: String in ["level", "end_distance", "lane", "speed_step", "speed", "distance", "x",
			"hull", "powerup", "shield", "boost_left", "return_at"]:
		r.set(key, base.get(key))
	r.ice = track
	r._lane_mult = float(state.get("lane_mult", 1.0))
	r._waiting.assign(state.get("waiting", []).duplicate(true))
	return r
