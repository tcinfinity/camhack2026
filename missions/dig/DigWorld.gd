class_name DigWorld
extends RefCounted
## The Mars side of a deep dig (CB-002 §5, CONTRACTS §13): a side-on grid of
## Tuning.DIG_TILE_M tiles and the drill bot in it. Pure logic, no nodes, no autoloads
## beyond Tuning. Owner: C.
##
## Actions take real time: act() starts one, busy() is true until advance(dt) finishes
## it. It is also the world object blocks/Interpreter.gd drives (check / act / battery):
## act() returns false only when the bot is lost.
##
## Definition (`def` for _init):
##   width, height   tiles; row 0 is the top, depth of row y = y * DIG_TILE_M
##   shaft_x         the rig's column; the bot starts at (shaft_x, 0), heading down
##   strata          [{"kind": "regolith"|"sandstone"|"basalt"|"crust"|"magma", "to_m": m}]
##                   top down; each band runs to `to_m`
##   deposits        [{"x", "y", "res": an Economy.RESOURCES id, "n": units}]
##   gas             [[x, y], ...]: gas pockets (sensed by gas_ahead; explode if drilled)
##   echoes          [{"x", "y", "contents": "rare"|"void"|"gas"}]: dense echoes; the
##                   contents stay "unknown" until probed or dug
##   cargo_max, hull, drill_tier (1..3), battery (capacity, 1 = standard),
##   shadow_m (radio shadow depth), time_scale (demo: < 1 is quicker),
##   echo_res        the resource a "rare" echo holds (DigSites: the site's rarest)
##   consumables {id: count} (data/consumables.json; echo_probe works now)
##   sonar_s         seconds between pings
##   open            [[x, y], ...]: tunnel already dug
##   start           [x, y]: where the bot begins (default the shaft); heading
##                   "up" | "right" | "down" | "left"
##   surveys         [[x, y, radius], ...]: mapped by earlier surveys
##
## Movement: headings are up / right / down / left. turn_up and turn_down step between
## vertical and the current horizontal direction; turn_left and turn_right pick that
## direction. `forward` drives open tunnel and digs soft rock; hard rock (basalt, deep
## crust) stops it (last_blocked) and needs `drill`. Magma loses the bot.

const UP := 0
const RIGHT := 1
const DOWN := 2
const LEFT := 3
const DIRS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]

const HEADINGS: Array[String] = ["up", "right", "down", "left"]
const SOFT: Array[String] = ["regolith", "sandstone"]
const HARD: Array[String] = ["basalt", "crust"]

var width := 0
var height := 0
var shaft := Vector2i.ZERO
var pos := Vector2i.ZERO
var heading := DOWN
var horizontal := RIGHT
var charge := 1.0
var hull := 3
var cargo := {}   # resource -> units on board (unbanked)
var cargo_max := 12
var echo_res := "areite"  # what a "rare" dense echo holds: the site's rarest
var banked := {}  # resource -> units safe at the surface
var shadow_m := 0.0
var consumables := {}
var lost := false
var lost_reason := ""  # "" | "magma" | "gas" | "battery"
## The last action was blocked (the edge, the sky, hard rock for forward).
var last_blocked := false
## The run's cargo book (RunState): scoop() and bank(). May stay null in tests.
var run_state: Object = null

var _tiles: Array[Dictionary] = []
var _drill_speed := 1.0
var _capacity := 1.0
var _time_scale := 1.0
var _action := {}  # {type, t, total, target}
var _queued: Array[Dictionary] = []  # events from instant things (use), for advance()
var _ping_t := 0.0
var _sonar_s := Tuning.DIG_SONAR_PERIOD_S


func _init(def: Dictionary) -> void:
	width = int(def.get("width", 25))
	height = int(def.get("height", 18))
	shaft = Vector2i(int(def.get("shaft_x", 3)), 0)
	cargo_max = int(def.get("cargo_max", 12))
	echo_res = str(def.get("echo_res", echo_res))
	hull = int(def.get("hull", 3))
	_capacity = maxf(float(def.get("battery", 1.0)), 0.1)
	var tier := clampi(int(def.get("drill_tier", 1)), 1, Tuning.DIG_DRILL_SPEED.size())
	_drill_speed = Tuning.DIG_DRILL_SPEED[tier - 1]
	_time_scale = float(def.get("time_scale", 1.0))
	shadow_m = float(def.get("shadow_m", Tuning.RADIO_SHADOW_M))
	_sonar_s = float(def.get("sonar_s", Tuning.DIG_SONAR_PERIOD_S))
	consumables = def.get("consumables", {}).duplicate()
	var strata: Array = def.get("strata", Tuning.DIG_STRATA)
	for y in height:
		var kind := _kind_at(strata, y * Tuning.DIG_TILE_M)
		for x in width:
			_tiles.append({"kind": kind, "res": "", "n": 0, "dug": false, "mapped": false,
				"gas": false, "echo": "", "contents": ""})
	for d: Dictionary in def.get("deposits", []):
		var t := tile(Vector2i(int(d["x"]), int(d["y"])))
		t["res"] = str(d["res"])
		t["n"] = int(d["n"])
	for g: Array in def.get("gas", []):
		tile(Vector2i(int(g[0]), int(g[1])))["gas"] = true
	for e: Dictionary in def.get("echoes", []):
		var t := tile(Vector2i(int(e["x"]), int(e["y"])))
		t["echo"] = "unknown"
		t["contents"] = str(e["contents"])
	dig_open(shaft)
	for c: Array in def.get("open", []):
		dig_open(Vector2i(int(c[0]), int(c[1])))
	var at: Array = def.get("start", [shaft.x, shaft.y])
	pos = Vector2i(int(at[0]), int(at[1]))
	heading = HEADINGS.find(str(def.get("heading", "down")))
	horizontal = LEFT if heading == LEFT else RIGHT
	for s: Array in def.get("surveys", []):
		_map_around(Vector2i(int(s[0]), int(s[1])), int(s[2]))


## The tile at `p` (a live reference). Outside the grid: bedrock.
## Keys: kind, res, n, dug, mapped, gas, echo ("" | "unknown" | contents), contents.
func tile(p: Vector2i) -> Dictionary:
	if p.x < 0 or p.y < 0 or p.x >= width or p.y >= height:
		return {"kind": "bedrock", "res": "", "n": 0, "dug": false, "mapped": false,
			"gas": false, "echo": "", "contents": ""}
	return _tiles[p.x + p.y * width]


func depth_m() -> float:
	return pos.y * Tuning.DIG_TILE_M


## Below the radio shadow no command or upload reaches the bot.
func in_shadow() -> bool:
	return depth_m() >= shadow_m


func at_shaft() -> bool:
	return pos == shaft


## 0 at the surface, 1 at the magma.
func heat() -> float:
	return clampf(float(pos.y) / maxf(height - 1, 1), 0.0, 1.0)


func cargo_total() -> int:
	var n := 0
	for res: String in cargo:
		n += cargo[res]
	return n


func busy() -> bool:
	return not _action.is_empty()


## 0..1 of the current action (the dig-progress ring).
func progress() -> float:
	if _action.is_empty():
		return 0.0
	return clampf(_action["t"] / _action["total"], 0.0, 1.0)


## "dig" | "move" | "extract" | "".
func action_type() -> String:
	return _action.get("type", "")


func ahead() -> Vector2i:
	return pos + DIRS[heading]


# --- The interpreter's interface ------------------------------------------------

func battery() -> float:
	return charge


func check(cond: String) -> bool:
	match cond:
		"ore_here":
			return tile(pos)["n"] > 0
		"gas_ahead":
			var t := tile(ahead())
			return not t["dug"] and (t["gas"] or t["echo"] == "gas")
		"hard_rock_ahead":
			var t := tile(ahead())
			return not t["dug"] and t["kind"] in HARD
		"cargo_full":
			return cargo_total() >= cargo_max
		"signal_lost":
			return in_shadow()
		"in_danger_zone":
			return false  # dig hazards come with CB2-12
		"at_base":
			return at_shaft()
		"battery_low":
			return charge < Tuning.MINING_BATTERY_LOW
	return false


## Starts one action. Returns false if the bot is (now) lost.
func act(op: String) -> bool:
	if lost:
		return false
	last_blocked = false
	match op:
		"turn_up":
			heading = horizontal if heading == DOWN else UP
		"turn_down":
			heading = horizontal if heading == UP else DOWN
		"turn_left":
			horizontal = LEFT
			heading = LEFT
		"turn_right":
			horizontal = RIGHT
			heading = RIGHT
		"forward":
			_go(ahead(), false)
		"drill":
			_go(ahead(), true)
		"extract":
			if tile(pos)["n"] > 0 and cargo_total() < cargo_max:
				_start("extract", Tuning.DIG_EXTRACT_S, pos)
			else:
				_blocked()
		"return_to_shaft":
			var next := _step_home()
			if next == pos:
				last_blocked = not at_shaft()
			else:
				heading = DIRS.find(next - pos)
				if heading == LEFT or heading == RIGHT:
					horizontal = heading
				_start("move", Tuning.DIG_MOVE_S, next)
		"wait":
			_drain(Tuning.DIG_COST_WAIT)
			_start("wait", Tuning.DIG_WAIT_S, pos)
		"brace":
			_start("brace", Tuning.DIG_BRACE_S, pos)
	return not lost


## Uses one consumable (from a program block, or by hand while the link is up).
## Only the echo probe does anything yet; others are not spent. Returns false (and
## sets last_blocked) if none is carried or there is nothing to use it on.
func use(item: String) -> bool:
	last_blocked = false
	if int(consumables.get(item, 0)) <= 0 or item != "echo_probe":
		last_blocked = true
		return false
	var found := probe_echo()
	if found == "":
		last_blocked = true
		return false
	consumables[item] = int(consumables[item]) - 1
	_queued.append({"type": "echo", "contents": found})
	return true


# --- Time -------------------------------------------------------------------------

## Advances the current action and the sonar. Returns events:
## {"type": "ping", "new": n} | "dug" {pos} | "moved" {pos} | "extracted" {res, n} |
## "banked" {cargo} | "explosion" {pos} | "echo" {contents} | "lost" {reason}.
func advance(dt: float) -> Array[Dictionary]:
	var events: Array[Dictionary] = _queued
	_queued = []
	if lost:
		return events
	_ping_t += dt
	if _ping_t >= _sonar_s - 1e-6:
		_ping_t -= _sonar_s
		events.append({"type": "ping", "new": ping()})
	if _action.is_empty():
		if charge <= 0.0:
			_lose("battery", events)
		return events
	var type: String = _action["type"]
	var used := minf(dt, _action["total"] - _action["t"])
	_action["t"] += used
	if type == "dig":
		_drain(Tuning.DIG_COST_PER_DIG_S * used)
	if charge <= 0.0:
		_lose("battery", events)
		return events
	if _action["t"] < _action["total"] - 1e-6:
		return events
	var target: Vector2i = _action["target"]
	_action = {}
	match type:
		"dig":
			_finish_dig(target, events)
		"move":
			_drain(Tuning.DIG_COST_MOVE)
			pos = target
			events.append({"type": "moved", "pos": pos})
		"extract":
			_drain(Tuning.DIG_COST_EXTRACT)
			_extract(events)
	if lost:
		return events
	if charge <= 0.0:
		_lose("battery", events)
	elif at_shaft() and cargo_total() > 0:
		_bank(events)
	return events


# --- Sonar --------------------------------------------------------------------------

## Maps every tile within `radius` tiles of the bot. Returns how many were new.
## Dense echoes keep their contents hidden.
func ping(radius := Tuning.DIG_SONAR_RADIUS) -> int:
	return _map_around(pos, radius)


## A copy of what sonar knows, safe to send to Earth: the bot, and mapped tiles only
## ({index x + y * width: tile}). Dense echoes all show (`echoes`), but what is in
## one stays out until it is probed or dug.
func survey() -> Dictionary:
	var tiles := {}
	var echoes: Array[Dictionary] = []
	for i in _tiles.size():
		var t := _tiles[i]
		var hidden: bool = t["echo"] == "unknown"
		if t["echo"] != "":
			echoes.append({"pos": Vector2i(i % width, i / width), "echo": t["echo"]})
		if t["mapped"]:
			tiles[i] = t.duplicate()
			if hidden or t["echo"] == "":
				tiles[i]["contents"] = ""
	return {
		"width": width, "height": height, "shaft": shaft, "pos": pos, "heading": heading,
		"horizontal": horizontal, "charge": charge, "hull": hull, "cargo": cargo.duplicate(),
		"cargo_max": cargo_max, "shadow_m": shadow_m, "action": _action.duplicate(),
		"drill_speed": _drill_speed, "capacity": _capacity, "time_scale": _time_scale,
		"tiles": tiles, "echoes": echoes,
	}


## Marks `p` dug (open tunnel) and maps it and its neighbours.
func dig_open(p: Vector2i) -> void:
	var t := tile(p)
	if t["kind"] == "bedrock":
		return
	t["dug"] = true
	_map(p)
	for d in DIRS:
		_map(p + d)


## What digging has changed here, in JSON-safe form for the save: tile indices dug,
## mapped and probed, and the units left in each deposit.
func memory() -> Dictionary:
	var m := {"dug": [], "mapped": [], "probed": [], "ore": {}}
	for i in _tiles.size():
		var t := _tiles[i]
		if t["dug"]:
			m["dug"].append(i)
		if t["mapped"]:
			m["mapped"].append(i)
		if t["echo"] != "" and t["echo"] != "unknown":
			m["probed"].append(i)
		if t["res"] != "":
			m["ore"][str(i)] = t["n"]
	return m


## Applies memory() from an earlier dig of the same map.
func recall(m: Dictionary) -> void:
	for key: String in ["dug", "mapped", "probed"]:
		for v: Variant in m.get(key, []):
			var t := _tiles[int(v)]
			if key != "probed":
				t[key] = true
			if key != "mapped" and t["echo"] != "":
				t["echo"] = t["contents"]
				if key == "dug" and t["contents"] == "rare":
					t["res"] = echo_res
	var ore: Dictionary = m.get("ore", {})
	for i: String in ore:
		_tiles[int(i)]["n"] = int(ore[i])


## Echo probe: reveals the nearest dense echo within the probe's reach (the tile ahead
## first). Returns its contents, or "" if there is none.
func probe_echo() -> String:
	var best := Vector2i(-1, -1)
	var best_d := Tuning.DIG_PROBE_RADIUS + 0.01
	if tile(ahead())["echo"] == "unknown":
		best = ahead()
	else:
		for y in height:
			for x in width:
				var p := Vector2i(x, y)
				var d := Vector2(p - pos).length()
				if tile(p)["echo"] == "unknown" and d <= best_d:
					best = p
					best_d = d
	if best == Vector2i(-1, -1):
		return ""
	var t := tile(best)
	t["echo"] = t["contents"]
	t["mapped"] = true
	return t["contents"]


# --- Internals ---------------------------------------------------------------------

func _kind_at(strata: Array, depth: float) -> String:
	for band: Dictionary in strata:
		if depth < float(band["to_m"]):
			return str(band["kind"])
	return str(strata[-1]["kind"])


func _map_around(centre: Vector2i, radius: int) -> int:
	var n := 0
	for y in range(centre.y - radius, centre.y + radius + 1):
		for x in range(centre.x - radius, centre.x + radius + 1):
			var p := Vector2i(x, y)
			if Vector2(p - centre).length() <= radius + 0.01:
				n += _map(p)
	return n


func _map(p: Vector2i) -> int:
	var t := tile(p)
	if t["kind"] == "bedrock" or t["mapped"]:
		return 0
	t["mapped"] = true
	return 1


func _go(target: Vector2i, drill: bool) -> void:
	var t := tile(target)
	if t["kind"] == "bedrock":
		_blocked()
		return
	if t["dug"]:
		_start("move", Tuning.DIG_MOVE_S, target)
		return
	if t["kind"] == "magma":
		_lose("magma", [] as Array[Dictionary])
		return
	if t["kind"] in HARD and not drill:
		_blocked()
		return
	var seconds: float = Tuning.DIG_TIME_S.get(t["kind"], 4.0) * _drill_speed
	_start("dig", seconds, target)


## A refused move or extract: a little battery, so a program that keeps trying ends.
func _blocked() -> void:
	last_blocked = true
	_drain(Tuning.DIG_COST_BLOCKED)


func _start(type: String, seconds: float, target: Vector2i) -> void:
	_action = {"type": type, "t": 0.0, "total": maxf(seconds * _time_scale, 0.05), "target": target}


func _finish_dig(target: Vector2i, events: Array[Dictionary]) -> void:
	var t := tile(target)
	var gas: bool = t["gas"] or t["contents"] == "gas"
	if t["echo"] != "":
		t["echo"] = t["contents"]
		if t["contents"] == "rare":
			t["res"] = echo_res
			t["n"] = Tuning.DIG_ECHO_RARE_UNITS
	dig_open(target)
	pos = target
	events.append({"type": "dug", "pos": pos})
	if gas:
		t["gas"] = false
		hull = maxi(hull - 1, 0)
		events.append({"type": "explosion", "pos": pos})
		if hull == 0:
			_lose("gas", events)


func _extract(events: Array[Dictionary]) -> void:
	var t := tile(pos)
	var take := mini(int(t["n"]), cargo_max - cargo_total())
	if run_state != null:
		take = run_state.scoop(take)
	if take <= 0:
		return
	var res: String = t["res"]
	cargo[res] = int(cargo.get(res, 0)) + take
	t["n"] -= take
	events.append({"type": "extracted", "res": res, "n": take})


func _bank(events: Array[Dictionary]) -> void:
	if run_state != null:
		run_state.bank()
	var load := cargo.duplicate()
	for res: String in load:
		banked[res] = int(banked.get(res, 0)) + load[res]
	cargo.clear()
	events.append({"type": "banked", "cargo": load})


func _lose(reason: String, events: Array[Dictionary]) -> void:
	lost = true
	lost_reason = reason
	_action = {}
	events.append({"type": "lost", "reason": reason})


## The next tile towards the shaft along open tunnel (breadth-first); pos if there
## is no way or the bot is already there.
func _step_home() -> Vector2i:
	if at_shaft():
		return pos
	var came := {pos: pos}
	var queue: Array[Vector2i] = [pos]
	while not queue.is_empty() and not came.has(shaft):
		var p: Vector2i = queue.pop_front()
		for d in DIRS:
			var n: Vector2i = p + d
			if not came.has(n) and tile(n)["dug"]:
				came[n] = p
				queue.append(n)
	if not came.has(shaft):
		return pos
	var step := shaft
	while came[step] != pos:
		step = came[step]
	return step


func _drain(cost: float) -> void:
	charge = maxf(charge - cost / _capacity, 0.0)
