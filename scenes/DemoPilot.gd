class_name DemoPilot
extends Node
## Attract / soak mode (--autoplay): plays Launch and Run like a good player so
## `--demo --autoplay` runs the whole flow by itself. Mining has its own
## --autoplay. Owner: A.
##
## Adapted from Worker B's test bots (tests/test_launch.gd, tests/test_run.gd).
## Input goes through Link.send / Launch.send_axis only, like a player's.
## It READS some mission internals (_rocket, _field, _launch_t, _rover,
## _course, _sky); public read-only hooks for those are requested in the PR.
## Every read is guarded, so a rename makes the pilot idle, not crash.

var mission: Node
var kind := ""          # "launch" | "run"

# launch
var _phase := "wait"    # wait -> hold -> released -> flying
var _phase_t := 0.0
# run
var _lane := 1
var _handled := {}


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
	var rocket: Variant = mission.get("_rocket")
	if rocket == null:
		return
	_phase_t += delta
	if float(mission.get("_launch_t")) >= 0.0:
		_phase = "flying"
	match _phase:
		"wait":
			if _phase_t >= 0.6:  # let the player see the gauge first
				Link.send({"type": "throttle", "on": true})
				_set_phase("hold")
		"hold":
			var middle := (Tuning.LAUNCH_GREEN_MIN + Tuning.LAUNCH_GREEN_MAX) * 0.5
			if float(rocket.throttle) >= middle:
				Link.send({"type": "throttle", "on": false})
				_set_phase("released")
		"released":
			if _phase_t >= 2.0:  # a miss: try again
				_set_phase("wait")
		"flying":
			_launch_steer(rocket)


func _set_phase(p: String) -> void:
	_phase = p
	_phase_t = 0.0


## Steers to the nearby spot clearest of rocks arriving in the next 3 s.
func _launch_steer(rocket: Variant) -> void:
	var field: Variant = mission.get("_field")
	if field == null:
		return
	var box := Tuning.LAUNCH_BOX
	var pos: Vector2 = rocket.pos
	var best := pos
	var best_score := INF
	for ix in 7:
		for iy in 5:
			var c := Vector2(lerpf(-box.x, box.x, ix / 6.0), lerpf(-box.y, box.y, iy / 4.0))
			var score := 0.08 * c.distance_to(pos)
			for rock: Dictionary in field.rocks:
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
	var rover: Variant = mission.get("_rover")
	var course: Variant = mission.get("_course")
	var sky: Variant = mission.get("_sky")
	if rover == null or course == null or sky == null:
		return
	var ghost := RunRover.from_state(rover.get_true_state(), rover.level, rover.end_distance)
	for i in roundi(Link.delay / 0.05):
		ghost.step(0.05)
	var hazards: Array[Dictionary] = []
	for item: Dictionary in course.items + sky.items:
		if item["kind"] != "hazard" or _handled.has(item):
			continue
		if item.has("state") and item["state"] != RunSky.FALLING:
			continue
		hazards.append(item)
	hazards.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["at"] < b["at"])
	for item in hazards:
		if item["at"] < rover.distance:
			_handled[item] = true
			continue
		if item["type"] == "lava":
			if ghost.distance + ghost.speed * Tuning.RUN_JUMP_S * 0.5 >= item["at"]:
				Link.send({"type": "jump"})
				_handled[item] = true
		else:
			var margin := 12.0 if item.has("hit") else Tuning.RUN_BOMB_HIT_M + 12.0
			if ghost.distance + margin >= item["at"]:
				_handled[item] = true
				if _lane in item["lanes"]:
					var target := _free_lane(item, course.items + sky.items)
					while _lane != target:
						var left := target < _lane
						Link.send({"type": "lane_left" if left else "lane_right"})
						_lane += -1 if left else 1
		return


func _free_lane(item: Dictionary, items: Array) -> int:
	var blocked: Array[int] = []
	for other: Dictionary in items:
		if other["kind"] == "hazard" and absf(other["at"] - item["at"]) < 8.0:
			blocked.append_array(other["lanes"])
	var best := _lane
	for lane in Tuning.RUN_LANES:
		if lane in blocked:
			continue
		if best in blocked or absi(lane - _lane) < absi(best - _lane):
			best = lane
	return best
