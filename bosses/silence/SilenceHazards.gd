extends RefCounted
## The Mars side of the volleys in the air: what hits the TRUE rover, which
## commands the dead lane swallows, what the orbital interceptor and the
## auto-turret take out. Pure. Owner: final boss.
##
## step() returns events {type: "struck"|"hit"|"turret", strike}.

var volleys: Array[Dictionary] = []
var turret := false           # an auto-turret is fitted
var _turret_ready_at := 0.0


func add(v: Dictionary) -> void:
	volleys.append(v)


func clear() -> void:
	volleys.clear()


## Strikes still to come or still burning.
func strikes() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for v in volleys:
		for s: Dictionary in v["strikes"]:
			if not s["done"]:
				out.append(s)
	return out


## False while the rover is in a dead lane: the command never reaches it.
func allows(rover: RunRover, now: float) -> bool:
	return not strikes().any(func(s: Dictionary) -> bool:
		return s["kind"] == "deaf" and now >= s["t"] and now < s["until"] \
				and rover.occupied_lane() == s["lane"])


## The orbital interceptor lands on `lane`: whatever falls or rolls down it in
## the next SILENCE_CLEAR_S is gone. Returns how many.
func clear_lane(lane: int, now: float) -> int:
	var n := 0
	for s in strikes():
		if s["lane"] == lane and s["kind"] in ["rock", "bomb", "boulder"] \
				and s["t"] >= now and s["t"] <= now + Tuning.SILENCE_CLEAR_S:
			s["done"] = true
			n += 1
	return n


func step(rover: RunRover, now: float) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	for s in strikes():
		if now < s["t"]:
			continue
		var in_lane: bool = s["lane"] < 0 or rover.occupied_lane() == s["lane"]
		match s["kind"]:
			"deaf":
				s["done"] = now >= s["until"]
			"flood":
				if in_lane:
					s["done"] = true
					_hit(rover, s, events)
				else:
					s["done"] = now >= s["until"]
			_:
				s["done"] = true
				events.append({"type": "struck", "strike": s})
				if not in_lane or (s["kind"] == "wave" and rover.airborne()):
					continue
				if turret and s["kind"] in ["rock", "bomb"] and now >= _turret_ready_at:
					_turret_ready_at = now + Tuning.SILENCE_TURRET_COOL_S
					events.append({"type": "turret", "strike": s})
				else:
					_hit(rover, s, events)
	volleys = volleys.filter(func(v: Dictionary) -> bool:
		return v["strikes"].any(func(s: Dictionary) -> bool: return not s["done"]))
	return events


func _hit(rover: RunRover, s: Dictionary, events: Array[Dictionary]) -> void:
	rover.damage()
	events.append({"type": "hit", "strike": s})
