extends RefCounted
## The scripted driver for The Silence (--autoplay and the fairness test). It
## uses only what the warnings say: each volley's way through, sent early enough
## to arrive just after the last volley has passed. Owner: final boss.

const AFTER_S := 0.1          # a command arrives this long after the last strike

var lane := 1                 # the lane the commands sent so far lead to
var _free_at := 0.0           # until then the rover must stay as it is
var _queue: Array[Dictionary] = []   # {arrive, type}, in arrival order


func _init(start_lane := 1) -> void:
	lane = start_lane


func plan(v: Dictionary, now: float) -> void:
	for step: Dictionary in v["steps"]:
		var arrive := maxf(_free_at + AFTER_S, now)
		while lane != step["lane"]:
			var d := signi(int(step["lane"]) - lane)
			_queue.append({"arrive": arrive, "type": "lane_right" if d > 0 else "lane_left"})
			lane += d
		_free_at = step["to"]
	if v["jump_at"] >= 0.0:
		_queue.append({"arrive": float(v["jump_at"]) - Tuning.RUN_JUMP_S * 0.5, "type": "jump"})
		_free_at = v["jump_at"]


## Forgets what has not been sent; `at_lane` is where the rover then heads.
func reset(at_lane: int) -> void:
	lane = at_lane
	_queue.clear()
	_free_at = 0.0


## Sends every command that is due, given the delay now.
func tick(now: float, delay: float, send: Callable) -> void:
	while not _queue.is_empty() and now + delay >= _queue[0]["arrive"]:
		send.call({"type": _queue.pop_front()["type"]})
