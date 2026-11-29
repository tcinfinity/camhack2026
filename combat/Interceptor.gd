extends Node
## The interceptor of the chase (CB-004 §2): one key per lane marks a stretch of
## that lane and a missile leaves Earth for it. It lands CHASE_MISSILE_LEAD
## seconds later and the feed shows that FEED_DELAY later. It flies from Earth,
## not over the rover's uplink, so nothing on the link moves it. This node only
## keeps time and says what was inside the stretch; the mission decides what
## that does. StrikeView draws it. The mission sets missiles, half_m and lead_s
## from its Tuning (CHASE_*). Owner: WS-2.

signal fired(strike: Dictionary)   # {id, lane, at, lands_at, shown_at}
## Mars time. `hit_ids` are the targets inside the stretch.
signal landed(strike: Dictionary, hit_ids: Array)
## Earth sees it.
signal shown(strike: Dictionary, hit_ids: Array)

var missiles := 3
## Half the marked stretch of lane, metres.
var half_m := 16.0
## Seconds from the key to the impact (CB-004: Earth link + flight).
var lead_s := 6.0
var keys := true                   # keys 1, 2, 3 mark lanes 0, 1, 2
## func(lane: int) -> float: road metres to centre the mark on.
var aim: Callable
## func() -> Array of {"id": String, "lane": int, "at": float}: the truth on Mars.
var targets: Callable
## Tests set this to false and call advance() after Link.advance(dt).
var auto_step := true

var _strike := {}                  # in the air or not yet shown; {} = none
var _hits: Array = []
var _has_landed := false
var _next_id := 1


## Marks `lane` and fires. False: no missile left, or one is still on its way.
func strike(lane: int) -> bool:
	if missiles <= 0 or not _strike.is_empty() or not aim.is_valid():
		return false
	missiles -= 1
	_has_landed = false
	_strike = {"id": _next_id, "lane": lane, "at": float(aim.call(lane)),
		"lands_at": Link.now + lead_s, "shown_at": Link.now + lead_s + Tuning.FEED_DELAY}
	_next_id += 1
	fired.emit(_strike.duplicate())
	return true


## The strike whose blast is not on screen yet: [] or [strike].
func pending() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not _strike.is_empty():
		out.append(_strike.duplicate())
	return out


func advance() -> void:
	if _strike.is_empty():
		return
	if not _has_landed and Link.now >= _strike["lands_at"] - 0.000001:
		_has_landed = true
		_hits = _inside(_strike)
		landed.emit(_strike.duplicate(), _hits.duplicate())
	if _has_landed and Link.now >= _strike["shown_at"] - 0.000001:
		var seen := _strike
		_strike = {}
		shown.emit(seen, _hits.duplicate())


func _physics_process(_delta: float) -> void:
	if auto_step:
		advance()


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if keys and key != null and key.pressed and not key.echo \
			and key.physical_keycode >= KEY_1 and key.physical_keycode < KEY_1 + Tuning.RUN_LANES:
		strike(key.physical_keycode - KEY_1)


func _inside(s: Dictionary) -> Array:
	var out: Array = []
	if targets.is_valid():
		for t: Dictionary in targets.call():
			if int(t["lane"]) == s["lane"] and absf(float(t["at"]) - s["at"]) <= half_m:
				out.append(t["id"])
	return out
