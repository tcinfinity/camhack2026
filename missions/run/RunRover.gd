class_name RunRover
extends RefCounted
## The TRUE rover of the Run mission: pure simulation, no nodes.
## Commands arrive from Link (already delayed) through apply(); step() runs once
## per physics tick. Earth never sees this directly, only its snapshots.

var lane := Tuning.RUN_PAD_LANE
var speed_step := Tuning.RUN_START_STEP
var speed := Tuning.RUN_SPEEDS[Tuning.RUN_START_STEP]
var distance := 0.0          # metres along the road
var x := 0.0                 # sideways offset; the middle lane is 0
var jump_height := 0.0
var hull := Tuning.HULL_MAX
## The rover stops here (the mine entrance).
var end_distance := INF
## Road profile for height and slope speed. null = flat road.
var level: RunLevel = null
## Hull at 0: the rover rolls to a stop and waits for the checkpoint restart.
var wrecked := false
## The one power-up slot: "" | "shield" | "booster" | "predictor" | "signal_boost".
var powerup := ""
var shield := false           # absorbs the next hit
var boost_left := 0.0         # seconds of booster left
## Prospecting: Loadout "battery" units. battery_max 0 = no battery (story run).
var battery_max := 0.0
var battery := 0.0
## BANK has arrived: the hold goes up at the next uplink pad, in any lane.
var bank_armed := false
## RETURN drives this far to extraction; return_at is that distance, -1 before.
var return_m := Tuning.RUN_RETURN_M
var return_at := -1

## Obstacles passed in a row without a hit (endless runs, RunDifficulty.streak_bonus).
var streak := 0

var _air_time := -1.0        # seconds since take-off; negative on the ground


func apply(cmd: Dictionary) -> void:
	match cmd.get("type", ""):
		"lane_left":
			lane = maxi(lane - 1, 0)
		"lane_right":
			lane = mini(lane + 1, Tuning.RUN_LANES - 1)
		"speed_up":
			var top := Tuning.RUN_SPEEDS.size() - 1 if level == null else level.top_step
			speed_step = mini(speed_step + 1, top)
		"slow_down":
			speed_step = maxi(speed_step - 1, 0)
		"jump":
			if _air_time < 0.0:
				_air_time = 0.0
		"use_powerup":
			use_powerup(str(cmd.get("kind", "")))
		"bank":
			bank_armed = true
		"return":
			if return_at < 0 and not dead():
				return_at = ceili(distance + return_m)
				end_distance = return_at


## Fills the slot if it is empty. Returns true if it was taken.
func pick_powerup(kind: String) -> bool:
	if powerup != "" or kind == "":
		return false
	powerup = kind
	return true


## Uses the slot if it holds `kind`, the power-up Earth saw there when it sent
## the command; returns what was used ("" if nothing). A command for a slot that
## has changed since (or was empty, kind "") does nothing, so an E pressed on an
## empty slot cannot spend a pickup made while it was in flight.
## Shield and booster act on the rover; the mission handles the other two.
func use_powerup(kind: String) -> String:
	if kind == "" or kind != powerup:
		return ""
	var used := powerup
	powerup = ""
	match used:
		"shield":
			shield = true
		"booster":
			boost_left = Tuning.RUN_BOOST_S
	return used


func step(dt: float) -> void:
	boost_left = maxf(boost_left - dt, 0.0)
	if battery_max > 0.0 and not arrived() and not wrecked:
		battery = maxf(battery - Tuning.RUN_BATTERY_PER_S * dt, 0.0)
	if arrived():
		speed = 0.0
	elif dead():
		speed = move_toward(speed, 0.0, Tuning.RUN_WRECK_DECEL * dt)
		distance = minf(distance + speed * dt, end_distance)
	else:
		speed = move_toward(speed, target_speed(), Tuning.RUN_ACCEL * dt)
		distance = minf(distance + speed * dt, end_distance)
	var lateral := Tuning.RUN_LANE_WIDTH / Tuning.RUN_LANE_CHANGE_S
	x = move_toward(x, lane_x(lane), lateral * dt)
	if _air_time >= 0.0:
		_air_time += dt
		var k := _air_time / Tuning.RUN_JUMP_S
		jump_height = 4.0 * Tuning.RUN_JUMP_HEIGHT * k * (1.0 - k)
		if k >= 1.0:
			_air_time = -1.0
			jump_height = 0.0


## Speed of the current step times the slope multiplier under the rover.
func target_speed() -> float:
	var mult := 1.0 if level == null else level.speed_mult_at(distance)
	if boost_left > 0.0:
		mult *= Tuning.RUN_BOOST_MULT
	return Tuning.RUN_SPEEDS[speed_step] * mult


func road_height() -> float:
	return 0.0 if level == null else level.height_at(distance)


## One hit on the hull.
func damage() -> void:
	streak = 0
	if shield:
		shield = false
		return
	hull = maxi(hull - 1, 0)
	if hull == 0:
		wrecked = true


## Out of battery (only a craft that has one).
func flat() -> bool:
	return battery_max > 0.0 and battery <= 0.0


## Metres the HUD promises on the battery in `state` (a telemetry snapshot) at
## its speed step. Slopes and the endless speed-up are left to the safety margin.
static func reach_m(state: Dictionary, capacity: float) -> float:
	var seconds := float(state.get("battery", 0.0)) * capacity / Tuning.RUN_BATTERY_PER_S
	return seconds * Tuning.RUN_SPEEDS[int(state.get("speed_step", Tuning.RUN_START_STEP))] \
		* Tuning.RUN_REACH_SAFETY


## Lost: no hull or no battery. It rolls to a stop and does no more work.
func dead() -> bool:
	return wrecked or flat()


## The lane the rover is mostly in (it is between lanes while changing).
func occupied_lane() -> int:
	var lane_f := x / Tuning.RUN_LANE_WIDTH + (Tuning.RUN_LANES - 1) * 0.5
	return clampi(roundi(lane_f), 0, Tuning.RUN_LANES - 1)


func arrived() -> bool:
	return distance >= end_distance


func airborne() -> bool:
	return _air_time >= 0.0


## Snapshot for Link. The road runs along -Z, so position.z is -distance.
func get_true_state() -> Dictionary:
	var state := {
		"position": Vector3(x, road_height() + jump_height, -distance),
		"lane": lane, "speed": speed, "speed_step": speed_step,
		"distance": distance, "hull": hull, "powerup": powerup, "shield": shield,
		"boost_left": boost_left, "return_at": return_at, "bank_armed": bank_armed,
		"streak": streak,
	}
	if battery_max > 0.0:
		state["battery"] = battery / battery_max
	return state


## A rover in the state Earth last saw, for predicting ahead (command markers).
## Only the keys of a telemetry snapshot are used; a jump in progress is ignored.
static func from_state(state: Dictionary, road: RunLevel, end: float) -> RunRover:
	var r := RunRover.new()
	r.level = road
	r.end_distance = end
	r.lane = int(state.get("lane", r.lane))
	r.speed_step = int(state.get("speed_step", r.speed_step))
	r.speed = float(state.get("speed", r.speed))
	r.distance = float(state.get("distance", r.distance))
	var pos: Vector3 = state.get("position", Vector3.ZERO)
	r.x = pos.x
	r.hull = int(state.get("hull", r.hull))
	r.powerup = str(state.get("powerup", ""))
	r.shield = bool(state.get("shield", false))
	r.boost_left = float(state.get("boost_left", 0.0))
	r.return_at = int(state.get("return_at", -1))
	if r.return_at >= 0:
		r.end_distance = r.return_at
	return r


static func lane_x(lane_index: int) -> float:
	return (lane_index - (Tuning.RUN_LANES - 1) * 0.5) * Tuning.RUN_LANE_WIDTH
