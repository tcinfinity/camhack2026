extends Node
## STAND-IN for res://combat/Interceptor.gd (ws2-combat) with the agreed members,
## until theirs merges: the Earth interceptor's count, timing and hit test. It
## is fired from Earth, so it does not go through Link.send.
## Strike s = {id, lane, at, lands_at, shown_at} (Link.now times).

signal fired(s: Dictionary)
signal landed(s: Dictionary, hit_ids: Array)   # Mars time
signal shown(s: Dictionary, hit_ids: Array)    # when the feed shows it

var missiles := Tuning.CHASE_MISSILES
var half_m := Tuning.CHASE_BLAST_HALF_M
var aim: Callable          # func(lane: int) -> float: road metres to centre the mark on
var targets: Callable      # func() -> Array of {id, lane, at}, Mars truth at impact
var keys := true           # 1/2/3 call strike()
var auto_step := true

var _flying := {}          # the strike in the air, or {}
var _unseen: Array = []    # [strike, hit_ids] not on the feed yet
var _next_id := 1


## False: none left, or one is already in the air.
func strike(lane: int) -> bool:
	if missiles <= 0 or pending():
		return false
	missiles -= 1
	var lands := Link.now + Tuning.CHASE_MISSILE_LEAD
	_flying = {"id": _next_id, "lane": lane, "at": float(aim.call(lane)), "lands_at": lands,
		"shown_at": lands + Tuning.FEED_DELAY}
	_next_id += 1
	fired.emit(_flying)
	return true


func pending() -> bool:
	return not _flying.is_empty()


func advance() -> void:
	if pending() and Link.now >= _flying["lands_at"]:
		var s := _flying
		_flying = {}
		var hit_ids := []
		for t: Dictionary in targets.call():
			if int(t["lane"]) == s["lane"] and absf(float(t["at"]) - s["at"]) <= half_m:
				hit_ids.append(t["id"])
		_unseen.append([s, hit_ids])
		landed.emit(s, hit_ids)
	while not _unseen.is_empty() and Link.now >= _unseen[0][0]["shown_at"]:
		var seen: Array = _unseen.pop_front()
		shown.emit(seen[0], seen[1])


func _physics_process(_delta: float) -> void:
	if auto_step:
		advance()


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if keys and key != null and key.pressed and not key.echo \
			and key.physical_keycode >= KEY_1 and key.physical_keycode < KEY_1 + Tuning.RUN_LANES:
		strike(key.physical_keycode - KEY_1)
