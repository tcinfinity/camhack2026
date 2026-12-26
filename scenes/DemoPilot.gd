class_name DemoPilot
extends Node
## Attract / soak mode (--autoplay): plays Launch and Run like a good player so
## `--demo --autoplay` runs the whole flow by itself. Mining has its own
## --autoplay. Owner: A.
##
## Adapted from Worker B's test bots (tests/test_launch.gd, tests/test_run.gd).
## Input goes through Link.send / Launch.send_axis only, like a player's. It
## reads the missions only through their public accessors (#33): Launch
## throttle / is_flying / incoming_rocks / true_rocket_pos, Run true_rover /
## hazards. A mission without them leaves the pilot idle.

const LAUNCH_API: Array[String] = ["throttle", "is_flying", "incoming_rocks", "true_rocket_pos", "send_axis"]
const RUN_API: Array[String] = ["true_rover", "hazards"]

var mission: Node
var kind := ""          # "launch" | "run"

# launch
var _phase := "wait"    # wait -> hold -> released -> flying
var _phase_t := 0.0
# run
var _lane := 1   # set to the rover's as a run starts
var _handled := {}


func _ready() -> void:
	var api := LAUNCH_API if kind == "launch" else RUN_API
	for m in api:
		if not mission.has_method(m):
			push_warning("DemoPilot: %s has no %s(); pilot idle" % [kind, m])
			set_physics_process(false)
			return


func _physics_process(delta: float) -> void:
	if not is_instance_valid(mission):
		return
	match kind:
		"launch":
			_launch_step(delta)
		"run":
			_run_step()


# --- Launch: hold the throttle, release in the green, then dodge rocks --------

func _launch_step(delta: float) -> void:
	_phase_t += delta
	if mission.is_flying():
		_phase = "flying"
	match _phase:
		"wait":
			if _phase_t >= 0.6:  # let the player see the gauge first
				Link.send({"type": "throttle", "on": true})
				_set_phase("hold")
		"hold":
			var middle := (Tuning.LAUNCH_GREEN_MIN + Tuning.LAUNCH_GREEN_MAX) * 0.5
			if mission.throttle() >= middle:
				Link.send({"type": "throttle", "on": false})
				_set_phase("released")
		"released":
			if _phase_t >= 2.0:  # a miss: try again
				_set_phase("wait")
		"flying":
			_launch_steer()


func _set_phase(p: String) -> void:
	_phase = p
	_phase_t = 0.0


## Steers to the nearby spot clearest of rocks arriving in the next 3 s.
func _launch_steer() -> void:
	var box := Tuning.LAUNCH_BOX
	var pos: Vector2 = mission.true_rocket_pos()
	var rocks: Array[Dictionary] = mission.incoming_rocks()
	var best := pos
	var best_score := INF
	for ix in 7:
		for iy in 5:
			var c := Vector2(lerpf(-box.x, box.x, ix / 6.0), lerpf(-box.y, box.y, iy / 4.0))
			var score := 0.08 * c.distance_to(pos)
			for rock: Dictionary in rocks:
				var t: float = -rock["pos"].z / Tuning.LAUNCH_ROCK_SPEED
				if rock["crossed"] or t > 3.0:
					continue
				var clear: float = rock["radius"] + Tuning.LAUNCH_ROCKET_RADIUS + 1.2
				score += maxf(clear - c.distance_to(Vector2(rock["pos"].x, rock["pos"].y)), 0.0) * 10.0
			if score < best_score:
				best_score = score
				best = c
	var diff := best - pos
	mission.send_axis(Vector2(signf(diff.x) if absf(diff.x) > 0.4 else 0.0,
			signf(diff.y) if absf(diff.y) > 0.4 else 0.0))


# --- Run: predict where a command sent now lands, dodge each hazard once ------

func _run_step() -> void:
	var rover: RunRover = mission.true_rover()
	if _handled.is_empty():
		_lane = rover.lane
	var all: Array[Dictionary] = mission.hazards()
	var ghost := RunRover.from_state(rover.get_true_state(), rover.level, rover.end_distance)
	for i in roundi(Link.delay / 0.05):
		ghost.step(0.05)
	var hazards: Array[Dictionary] = []
	for item: Dictionary in all:
		if _handled.has(item):
			continue
		if item.has("state") and item["state"] != RunSky.FALLING:
			continue
		hazards.append(item)
	hazards.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["at"] < b["at"])
	for item in hazards:
		if item["at"] < rover.distance:
			_handled[item] = true
			continue
		if item["type"] in ["lava", "crater"]:
			if ghost.distance + ghost.speed * Tuning.RUN_JUMP_S * 0.5 >= item["at"]:
				Link.send({"type": "jump"})
				_handled[item] = true
		else:
			var margin := 12.0 if item.has("hit") else Tuning.RUN_BOMB_HIT_M + 12.0
			if ghost.distance + margin >= item["at"]:
				_handled[item] = true
				if _lane in item["lanes"]:
					var target := _free_lane(item, all)
					while _lane != target:
						var left := target < _lane
						Link.send({"type": "lane_left" if left else "lane_right"})
						_lane += -1 if left else 1
		return


func _free_lane(item: Dictionary, items: Array) -> int:
	var blocked: Array[int] = []
	for other: Dictionary in items:
		if absf(other["at"] - item["at"]) < 8.0:
			blocked.append_array(other["lanes"])
	var best := _lane
	for lane in Tuning.RUN_LANES:
		if lane in blocked:
			continue
		if best in blocked or absi(lane - _lane) < absi(best - _lane):
			best = lane
	return best
