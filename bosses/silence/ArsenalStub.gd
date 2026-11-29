extends Node
## Stand-in for combat/EarthArsenal.gd (the earth-arsenal worker) until it is on
## main: the same names, timings and numbers, without the looks. Swap the
## preload in SilenceFight when it lands, then delete this.

signal fired(strike: Dictionary)
signal landed(strike: Dictionary)
signal shown(strike: Dictionary)

const IDS: Array[String] = ["orbital_interceptor", "laser_array"]
const DATA := {
	"orbital_interceptor": {"name": "Orbital interceptor", "lead_s": 3.5, "half_m": 10.0,
		"damage": 220.0, "cooldown": 5.0, "charges": 3, "orbit_s": 45.0},
	"laser_array": {"name": "Laser array", "lead_s": 4.5, "half_m": 30.0, "damage": 400.0,
		"cooldown": 40.0},
}

var auto_step := true

var _strikes: Array[Dictionary] = []
var _landed := {}
var _ready_at := {"orbital_interceptor": 0.0, "laser_array": 0.0}
var _charges: int = DATA["orbital_interceptor"]["charges"]
var _refill_at := 0.0
var _next_id := 1


static func owned(id: String) -> int:
	return int(GameState.story.get(id, 0))


static func grant(id: String, n := 1) -> void:
	GameState.story[id] = n


func can_fire(id: String) -> Dictionary:
	var reason := ""
	if owned(id) <= 0:
		reason = "NOT BUILT"
	elif _strikes.any(func(s: Dictionary) -> bool: return s["weapon"] == id):
		reason = "IN FLIGHT"
	elif id == "orbital_interceptor" and _charges <= 0:
		reason = "NO CHARGE"
	elif Link.now < _ready_at[id]:
		reason = "COOLING"
	return {"ok": reason == "", "reason": reason}


func info(id: String) -> Dictionary:
	var d: Dictionary = DATA[id]
	var ammo: int = _charges if d.has("charges") else -1
	var ready: float = _refill_at if ammo == 0 else _ready_at[id]
	return {"name": d["name"], "lead_s": d["lead_s"], "half_m": d["half_m"],
		"damage": d["damage"], "cooldown_left": maxf(ready - Link.now, 0.0), "ammo": ammo}


func fire(id: String, lane: int, at_m: float) -> bool:
	if not can_fire(id)["ok"]:
		return false
	var d: Dictionary = DATA[id]
	_ready_at[id] = Link.now + float(d["cooldown"])
	if d.has("charges"):
		if _charges == int(d["charges"]):
			_refill_at = Link.now + float(d["orbit_s"])
		_charges -= 1
	var lead: float = d["lead_s"]
	var strike := {"id": _next_id, "weapon": id, "lane": lane, "at": at_m, "half_m": d["half_m"],
		"sweep_s": 0.0, "fired_at": Link.now, "lands_at": Link.now + lead,
		"shown_at": Link.now + lead + Tuning.FEED_DELAY}
	_next_id += 1
	_strikes.append(strike)
	fired.emit(strike.duplicate())
	return true


func pending() -> Array[Dictionary]:
	return _strikes.duplicate(true)


func advance() -> void:
	var full: int = DATA["orbital_interceptor"]["charges"]
	while _charges < full and Link.now >= _refill_at:
		_charges += 1
		_refill_at += float(DATA["orbital_interceptor"]["orbit_s"])
	for s: Dictionary in _strikes.duplicate():
		if not _landed.has(s["id"]) and Link.now >= s["lands_at"]:
			_landed[s["id"]] = true
			landed.emit(s.duplicate())
		if _landed.has(s["id"]) and Link.now >= s["shown_at"]:
			_strikes.erase(s)
			shown.emit(s.duplicate())


func _physics_process(_delta: float) -> void:
	if auto_step:
		advance()
