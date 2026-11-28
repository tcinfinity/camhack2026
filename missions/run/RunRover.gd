class_name RunRover
extends RefCounted
## The TRUE rover of the Run mission: pure simulation, no nodes.
## Commands arrive from Link (already delayed) through apply(); step() runs once
## per physics tick. Earth never sees this directly, only its snapshots.

var lane := 1
var speed_step := Tuning.RUN_START_STEP
var speed := Tuning.RUN_SPEEDS[Tuning.RUN_START_STEP]
var distance := 0.0          # metres along the road
var x := 0.0                 # sideways offset; lane 1 is 0
var jump_height := 0.0
var hull := Tuning.HULL_MAX
## The rover stops here (the mine entrance).
var end_distance := INF

var _air_time := -1.0        # seconds since take-off; negative on the ground


func apply(cmd: Dictionary) -> void:
	match cmd.get("type", ""):
		"lane_left":
			lane = maxi(lane - 1, 0)
		"lane_right":
			lane = mini(lane + 1, Tuning.RUN_LANES - 1)
		"speed_up":
			speed_step = mini(speed_step + 1, Tuning.RUN_SPEEDS.size() - 1)
		"slow_down":
			speed_step = maxi(speed_step - 1, 0)
		"jump":
			if _air_time < 0.0:
				_air_time = 0.0


func step(dt: float) -> void:
	if arrived():
		speed = 0.0
	else:
		speed = move_toward(speed, Tuning.RUN_SPEEDS[speed_step], Tuning.RUN_ACCEL * dt)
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


func arrived() -> bool:
	return distance >= end_distance


func airborne() -> bool:
	return _air_time >= 0.0


## Snapshot for Link. The road runs along -Z, so position.z is -distance.
func get_true_state() -> Dictionary:
	return {
		"position": Vector3(x, jump_height, -distance),
		"lane": lane, "speed": speed, "speed_step": speed_step,
		"distance": distance, "hull": hull,
	}


static func lane_x(lane_index: int) -> float:
	return (lane_index - (Tuning.RUN_LANES - 1) * 0.5) * Tuning.RUN_LANE_WIDTH
