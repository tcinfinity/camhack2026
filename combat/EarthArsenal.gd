class_name EarthArsenal
extends Node
## The Earth-built weapons in Mars orbit (CB-005 step 8): the orbital
## interceptor (a few charges, one back each orbit) and the laser array (charges
## up, sweeps a stretch of lane, then cools for a long time). Data:
## data/weapons.json "arsenal".
##
## Like the chase interceptor, a call goes from Earth to the platform, not over
## the rover's uplink: it lands a fixed lead_s after the key and the feed shows
## it FEED_DELAY later, so aim where the target will be after both. This node
## only keeps time, charges and cooldowns; the mission does the hit test (the
## lane, at ± half_m) and the damage on `landed`. ArsenalView draws it.
## One per fight: a new node is fully charged. Owner: WS-2.
##
## A strike is {id, weapon, lane, at, half_m, sweep_s, fired_at, lands_at,
## shown_at}, the times on Link.now's clock.

signal fired(strike: Dictionary)
signal landed(strike: Dictionary)   # Mars time
signal shown(strike: Dictionary)    # Earth sees it

const IDS: Array[String] = ["orbital_interceptor", "laser_array"]

static var _data := {}

## Tests set this to false and call advance() after Link.advance(dt).
var auto_step := true

var _strikes: Array[Dictionary] = []   # in the air or not yet shown
var _landed := {}                      # strike id -> true
var _ready_at := {}                    # weapon id -> Link.now it has cooled
var _charges := {}                     # weapon id -> left (only those with charges)
var _refill_at := {}                   # weapon id -> Link.now of the next charge
var _next_id := 1


## The weapon's row of data/weapons.json "arsenal", or {}.
static func data(id: String) -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string("res://data/weapons.json"))["arsenal"]
	return _data.get(id, {})


## How many Earth has put in orbit (0 or 1): what a delivery leaves in the story.
static func owned(id: String) -> int:
	return int(GameState.story.get(id, 0))


static func grant(id: String, n := 1) -> void:
	GameState.story[id] = n


func _init() -> void:
	for id in IDS:
		_ready_at[id] = 0.0
		if data(id).has("charges"):
			_charges[id] = int(data(id)["charges"])


## {ok, reason}; reason is short HUD text.
func can_fire(id: String) -> Dictionary:
	var reason := ""
	if id not in IDS:
		reason = "UNKNOWN"
	elif owned(id) <= 0:
		reason = "NOT BUILT"
	elif _strikes.any(func(s: Dictionary) -> bool: return s["weapon"] == id):
		reason = "IN FLIGHT"
	elif _charges.get(id, 1) <= 0:
		reason = "NO CHARGE"
	elif Link.now < _ready_at[id]:
		reason = "COOLING"
	return {"ok": reason == "", "reason": reason}


## {name, lead_s, half_m, damage, cooldown_left (seconds until it could fire
## again), ammo (charges left, -1 = no limit)}.
func info(id: String) -> Dictionary:
	var d := data(id)
	var ammo: int = _charges.get(id, -1)
	var ready: float = _refill_at.get(id, 0.0) if ammo == 0 else _ready_at[id]
	return {"name": d["name"], "lead_s": float(d["signal_s"]) + float(d["flight_s"]),
		"half_m": float(d["half_m"]), "damage": float(d["damage"]),
		"cooldown_left": maxf(ready - Link.now, 0.0), "ammo": ammo}


## Calls `id` down on `lane` at `at_m` metres along the road.
func fire(id: String, lane: int, at_m: float) -> bool:
	if not can_fire(id)["ok"]:
		return false
	var d := data(id)
	var lead: float = info(id)["lead_s"]
	_ready_at[id] = Link.now + float(d["cooldown"])
	if _charges.has(id):
		if _charges[id] == int(d["charges"]):
			_refill_at[id] = Link.now + float(d["orbit_s"])
		_charges[id] -= 1
	var strike := {"id": _next_id, "weapon": id, "lane": lane, "at": at_m,
		"half_m": float(d["half_m"]), "sweep_s": float(d.get("sweep_s", 0.0)), "fired_at": Link.now,
		"lands_at": Link.now + lead, "shown_at": Link.now + lead + Tuning.FEED_DELAY}
	_next_id += 1
	_strikes.append(strike)
	fired.emit(strike.duplicate())
	return true


## Strikes whose hit is not on screen yet, oldest first.
func pending() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s in _strikes:
		out.append(s.duplicate())
	return out


func advance() -> void:
	for id: String in _charges:
		var full := int(data(id)["charges"])
		while _charges[id] < full and Link.now >= _refill_at[id] - 0.000001:
			_charges[id] += 1
			_refill_at[id] += float(data(id)["orbit_s"])
	for s: Dictionary in _strikes.duplicate():
		if not _landed.has(s["id"]) and Link.now >= s["lands_at"] - 0.000001:
			_landed[s["id"]] = true
			landed.emit(s.duplicate())
		if _landed.has(s["id"]) and Link.now >= s["shown_at"] - 0.000001:
			_strikes.erase(s)
			_landed.erase(s["id"])
			shown.emit(s.duplicate())


func _physics_process(_delta: float) -> void:
	if auto_step:
		advance()
