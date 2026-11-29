class_name DigState
extends RefCounted
## The Mars side of a layered deep dig (CB-005, CONTRACTS §15): a stack of top-down
## layers under one shaft, and the rover in them. Pure logic: no nodes, no autoloads
## beyond Tuning. Owner: C.
##
## `site` (DigSite data): {shaft: [x, y], layers: [{id, depth_m: [top, bottom], rock,
## rows, ore: [{at, res, units}]}]}. `rows` hold one character per tile (CHARS).
## `opts`: cargo_max, hull, drill_tier, battery (capacity, 1 = standard),
## consumables {id: n}, shadow_m, sonar_s, time_scale,
## can_enter: Callable(layer) -> {ok, reason} (LayerGate; default: open).
##
## Actions take real time: act() starts one, busy() is true until advance(dt) finishes
## it. It is also the world blocks/Interpreter.gd drives (check / act / battery).

const NORTH := 0
const EAST := 1
const SOUTH := 2
const WEST := 3
const DIRS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
const MOVES: Array[String] = ["north", "east", "south", "west"]  # index = heading
const CHARS := {".": "open", "r": "regolith", "s": "sandstone", "B": "basalt", "c": "crust",
	"m": "magma_margin", "#": "bedrock", "G": "gas", "U": "unstable", "O": "shaft"}
const HARD := "basalt"  # needs drill tier 2

var layer := 1            # 0 = at the surface
var rover_cell := Vector2i.ZERO
var heading := EAST
var cargo := {}           # res -> units on board (unbanked; lost with the rover)
var battery := 1.0        # 0..1
var drill_wear := 0.0     # 0..1
var hull := 3
var cargo_max := 12
var drill_tier := 1
var consumables := {}
var banked := {}          # res -> units safe at the surface
var shaft := Vector2i.ZERO
var lost := false
var lost_reason := ""     # "" | "gas" | "cave_in" | "battery"
## The last action was refused (an edge, rock the drill cannot cut, a locked layer).
var last_blocked := false
## The run's cargo book (RunState): scoop() and bank(). May stay null in tests.
var run_state: Object = null
var sonar: Sonar

var _layers := {}  # id -> {size, rock, depth, tiles, deposits: [tile index], mapped: BitMap}
var _shadow_m := 0.0
var _capacity := 1.0
var _time_scale := 1.0
var _sonar_s := 0.0
var _ping_t := 0.0
var _can_enter := Callable()
var _action := {}  # {type, t, total, target}
var _queued: Array[Dictionary] = []  # events from instant things, for advance()


func _init(site: Dictionary, opts := {}) -> void:
	shaft = Vector2i(int(site["shaft"][0]), int(site["shaft"][1]))
	rover_cell = shaft
	cargo_max = int(opts.get("cargo_max", cargo_max))
	hull = int(opts.get("hull", hull))
	drill_tier = clampi(int(opts.get("drill_tier", 1)), 1, Tuning.DIG_DRILL_SPEED.size())
	consumables = opts.get("consumables", {}).duplicate()
	_capacity = maxf(float(opts.get("battery", 1.0)), 0.1)
	_shadow_m = float(opts.get("shadow_m", Tuning.RADIO_SHADOW_DEPTH))
	_sonar_s = float(opts.get("sonar_s", Tuning.SONAR_PING_INTERVAL))
	_time_scale = float(opts.get("time_scale", 1.0))
	_can_enter = opts.get("can_enter", Callable())
	for data: Dictionary in site["layers"]:
		_add_layer(data)
	sonar = Sonar.new(self)
	_open_around(shaft)


# --- What is known ------------------------------------------------------------

## The sonar's mapped tiles of a layer (a live reference); empty for no such layer.
func mapped(layer_id: int) -> BitMap:
	return _layers[layer_id]["mapped"] if _layers.has(layer_id) else BitMap.new()


## A copy of a mapped tile: {kind, dug, braced, ore?: {res, units}}. {} if it is not
## mapped, so nothing unseen leaks out.
func tile(layer_id: int, cell: Vector2i) -> Dictionary:
	if not _inside(layer_id, cell) or not mapped(layer_id).get_bitv(cell):
		return {}
	return _tile(layer_id, cell).duplicate(true)


## A copy of what sonar knows of the rover's layer, safe to send to Earth: {layer,
## size, shaft, rover, heading, depth_m, rock, tiles: {cell: tile()} mapped only, fog: Image}.
func survey() -> Dictionary:
	var tiles := {}
	var dims := size(layer)
	for y in dims.y:
		for x in dims.x:
			var t := tile(layer, Vector2i(x, y))
			if not t.is_empty():
				tiles[Vector2i(x, y)] = t
	return {"layer": layer, "size": dims, "shaft": shaft, "rover": rover_cell, "heading": heading,
		"depth_m": depth_m(), "rock": _layers[layer]["rock"] if _layers.has(layer) else "", "tiles": tiles, "fog": sonar.distance_to_unmapped(layer) if _layers.has(layer) else null}


## The true tile, mapped or not: for the scripted player (DigPilot) only.
func truth(layer_id: int, cell: Vector2i) -> Dictionary:
	return _tile(layer_id, cell).duplicate(true) if _inside(layer_id, cell) else {}


func layer_ids() -> Array:
	return _layers.keys()


## Whether the base can take the lift to a layer (opts.can_enter).
func can_enter(layer_id: int) -> bool:
	return layer_id == 0 or (_layers.has(layer_id) and (not _can_enter.is_valid() or _can_enter.call(layer_id)["ok"]))


func size(layer_id: int) -> Vector2i:
	return _layers[layer_id]["size"] if _layers.has(layer_id) else Vector2i.ZERO


func depth_m() -> float:
	return _layers[layer]["depth"] if _layers.has(layer) else 0.0


## Below the radio shadow no command or upload reaches the rover.
func in_shadow() -> bool:
	return layer > 0 and depth_m() >= _shadow_m


func at_shaft() -> bool:
	return rover_cell == shaft


func ahead() -> Vector2i:
	return rover_cell + DIRS[heading]


func cargo_total() -> int:
	var n := 0
	for res: String in cargo:
		n += cargo[res]
	return n


func busy() -> bool:
	return not _action.is_empty()


## 0..1 of the current action.
func progress() -> float:
	return 0.0 if _action.is_empty() else clampf(_action["t"] / _action["total"], 0.0, 1.0)


## "dig" | "move" | "extract" | "lift" | "brace" | "wait" | "".
func action_type() -> String:
	return _action.get("type", "")


# --- The interpreter's interface ------------------------------------------------

## A condition name, or {"cond": name, "n": number}.
func check(cond: Variant) -> bool:
	var id := str(cond.get("cond", "")) if cond is Dictionary else str(cond)
	var next := _tile(layer, ahead())
	match id:
		"ore_here":
			return _tile(layer, rover_cell).has("ore")
		"gas_ahead":
			return next.get("kind") == "gas"
		"hard_rock_ahead":
			return next.get("kind") == HARD
		"wall_unmapped_ahead":  # not pinged yet; the layer's edge is no tile at all
			return _inside(layer, ahead()) and not mapped(layer).get_bitv(ahead())
		"on_layer":
			return cond is Dictionary and layer == int(cond.get("n", -1))
		"cargo_full":
			return cargo_total() >= cargo_max
		"signal_lost":
			return in_shadow()
		"at_base":
			return at_shaft()
		"battery_low":
			return battery < Tuning.MINING_BATTERY_LOW
	return false


## Starts one action: an op name, or {"op": "lift" | "lift_to", "to" | "n": layer}.
## Returns false if the rover is (now) lost.
func act(op: Variant) -> bool:
	if lost:
		return false
	last_blocked = false
	var id := str(op.get("op", "")) if op is Dictionary else str(op)
	if id in MOVES:
		heading = MOVES.find(id)
		id = "forward"
	match id:
		"forward", "drill":
			_go()
		"turn_left":
			heading = posmod(heading - 1, 4)
		"turn_right":
			heading = posmod(heading + 1, 4)
		"extract":
			if check("ore_here") and cargo_total() < cargo_max:
				_start("extract", Tuning.DIG_EXTRACT_S, rover_cell)
			else:
				_blocked()
		"go_to_shaft", "return_to_shaft":
			var next := _step_home()
			if next == rover_cell:
				last_blocked = not at_shaft()
			else:
				heading = DIRS.find(next - rover_cell)
				_start("move", Tuning.DIG_MOVE_S, next)
		"lift", "lift_to":
			_lift(int(op.get("to", op.get("n", -1))) if op is Dictionary else -1)
		"brace":
			_start("brace", Tuning.DIG_BRACE_S, ahead())
		"turn_up", "turn_down":  # the side-on dig's; old programs may hold them
			_blocked()
		"wait":
			_drain(Tuning.DIG_COST_WAIT)
			_start("wait", Tuning.DIG_WAIT_S, rover_cell)
	return not lost


## Uses one consumable. False (and nothing spent) if none is carried or it does
## nothing here.
func use(item: String) -> bool:
	last_blocked = false
	var done := false
	if int(consumables.get(item, 0)) > 0 and layer > 0:
		match item:
			"deep_sonar":
				_queued.append({"type": "ping", "new": sonar.ping(rover_cell, int(Tuning.DIG_PROBE_RADIUS)).size()})
				done = true
			"brace_kit":
				done = _brace(ahead())
	if done:
		consumables[item] = int(consumables[item]) - 1
	last_blocked = not done
	return done


# --- Time -------------------------------------------------------------------------

## Advances the current action and the sonar. Returns events:
## {"type": "ping", "new": n} | "moved" {pos} | "dug" {pos} | "extracted" {res, n} |
## "banked" {cargo} | "lift" {layer} | "explosion" {pos} | "cave_in" {pos} |
## "lost" {reason}.
func advance(dt: float) -> Array[Dictionary]:
	var events: Array[Dictionary] = _queued
	_queued = []
	if lost:
		return events
	_ping_t += dt
	if _ping_t >= _sonar_s - 1e-6:
		_ping_t -= _sonar_s
		if layer > 0:
			events.append({"type": "ping", "new": sonar.ping(rover_cell, Tuning.DIG_SONAR_RADIUS).size()})
	if _action.is_empty():
		if battery <= 0.0:
			_lose("battery", events)
		return events
	var type: String = _action["type"]
	var used := minf(dt, _action["total"] - _action["t"])
	_action["t"] += used
	if type == "dig":
		_drain(Tuning.DIG_COST_PER_DIG_S * used)
		drill_wear = minf(drill_wear + Tuning.DIG_WEAR_PER_DIG_S * used, 1.0)
	if battery <= 0.0:
		_lose("battery", events)
		return events
	if _action["t"] < _action["total"] - 1e-6:
		return events
	var target: Variant = _action["target"]
	_action = {}
	match type:
		"dig":
			_finish_dig(target, events)
		"move":
			_drain(Tuning.DIG_COST_MOVE)
			rover_cell = target
			events.append({"type": "moved", "pos": rover_cell})
		"extract":
			_drain(Tuning.DIG_COST_EXTRACT)
			_extract(events)
		"brace":
			_brace(target)
		"lift":
			layer = target
			if layer > 0:
				_open_around(shaft)
			events.append({"type": "lift", "layer": layer})
	if lost:
		return events
	if battery <= 0.0:
		_lose("battery", events)
	elif at_shaft() and not cargo.is_empty():
		_bank(events)
	return events


# --- Saving ------------------------------------------------------------------------

## What persists between visits, JSON-safe: per layer, tile indices mapped, dug,
## caved in and braced, and the units left in each deposit.
func to_save() -> Dictionary:
	var out := {}
	for id: int in _layers:
		var m := {"mapped": [], "dug": [], "rubble": [], "braced": [], "ore": {}}
		var tiles: Array = _layers[id]["tiles"]
		var width: int = _layers[id]["size"].x
		for i in tiles.size():
			var t: Dictionary = tiles[i]
			if _layers[id]["mapped"].get_bit(i % width, i / width):
				m["mapped"].append(i)
			for key: String in ["dug", "rubble", "braced"]:
				if t.get(key, false):
					m[key].append(i)
		for i: int in _layers[id]["deposits"]:
			m["ore"][str(i)] = tiles[i].get("ore", {}).get("units", 0)
		out[str(id)] = m
	return {"layers": out}


## Applies to_save() from an earlier dig of the same site. The rover, cargo and
## battery are not part of it.
func from_save(d: Dictionary) -> void:
	var saved: Dictionary = d.get("layers", {})
	for key: String in saved:
		var id := int(key)
		if not _layers.has(id):
			continue
		var tiles: Array = _layers[id]["tiles"]
		var width: int = _layers[id]["size"].x
		var m: Dictionary = saved[key]
		for v: Variant in m.get("mapped", []):
			if int(v) < tiles.size():
				_layers[id]["mapped"].set_bit(int(v) % width, int(v) / width, true)
		for flag: String in ["dug", "rubble", "braced"]:
			for v: Variant in m.get(flag, []):
				if int(v) >= tiles.size():
					continue
				tiles[int(v)][flag] = true
				if flag == "dug":
					tiles[int(v)]["kind"] = "open"
				elif flag == "rubble" and not tiles[int(v)]["dug"]:
					tiles[int(v)]["kind"] = _layers[id]["rock"]
		var ore: Dictionary = m.get("ore", {})
		for i: String in ore:
			if int(i) < tiles.size() and tiles[int(i)].has("ore"):
				_set_units(tiles[int(i)], int(ore[i]))


# --- Internals ---------------------------------------------------------------------

func _add_layer(data: Dictionary) -> void:
	var rows: Array = data["rows"]
	var dims := Vector2i(str(rows[0]).length(), rows.size())
	var tiles: Array[Dictionary] = []
	for y in dims.y:
		for x in dims.x:
			tiles.append({"kind": CHARS.get(str(rows[y])[x], "bedrock"), "dug": false, "braced": false})
	var deposits: Array[int] = []
	for deposit: Dictionary in data.get("ore", []):
		var i := int(deposit["at"][0]) + int(deposit["at"][1]) * dims.x
		tiles[i]["ore"] = {"res": str(deposit["res"]), "units": int(deposit["units"])}
		deposits.append(i)
	var bitmap := BitMap.new()
	bitmap.create(dims)
	_layers[int(data["id"])] = {"size": dims, "rock": str(data.get("rock", "regolith")),
		"depth": float(data["depth_m"][0]), "tiles": tiles, "deposits": deposits, "mapped": bitmap}


func _inside(layer_id: int, cell: Vector2i) -> bool:
	return _layers.has(layer_id) and Rect2i(Vector2i.ZERO, _layers[layer_id]["size"]).has_point(cell)


## The true tile (a live reference). Off the grid or at the surface: bedrock.
func _tile(layer_id: int, cell: Vector2i) -> Dictionary:
	if not _inside(layer_id, cell):
		return {"kind": "bedrock", "dug": false, "braced": false}
	return _layers[layer_id]["tiles"][cell.x + cell.y * _layers[layer_id]["size"].x]


## Maps a tile and its neighbours: what the rover has beside it, sonar or not.
func _open_around(cell: Vector2i) -> void:
	var bitmap := mapped(layer)
	for d: Vector2i in [Vector2i.ZERO] + DIRS:
		if _inside(layer, cell + d):
			bitmap.set_bitv(cell + d, true)


## One tile ahead: drive if it is open, else drill it if the drill can cut it.
func _go() -> void:
	var t := _tile(layer, ahead())
	var kind: String = t["kind"]
	if kind == "open" or kind == "shaft":
		_start("move", Tuning.DIG_MOVE_S, ahead())
	elif kind == "bedrock" or (kind == HARD and drill_tier < 2):
		_blocked()
	else:
		# Gas and unstable tiles cut like the layer's rock.
		var rock: String = kind if Tuning.DIG_TIME_S.has(kind) else _layers[layer]["rock"]
		_start("dig", Tuning.DIG_TIME_S[rock] * Tuning.DIG_DRILL_SPEED[drill_tier - 1], ahead())


func _lift(to: int) -> void:
	if not at_shaft() or to == layer or not can_enter(to):
		_blocked()
		return
	_start("lift", Tuning.DIG_LIFT_S * absi(to - layer), to)


func _finish_dig(target: Vector2i, events: Array[Dictionary]) -> void:
	var t := _tile(layer, target)
	var kind: String = t["kind"]
	if kind == "unstable" and not t["braced"]:
		t["kind"] = _layers[layer]["rock"]
		t["rubble"] = true
		mapped(layer).set_bitv(target, true)
		events.append({"type": "cave_in", "pos": target})
		_damage("cave_in", events)
		return
	t["kind"] = "open"
	t["dug"] = true
	rover_cell = target
	_open_around(target)
	events.append({"type": "dug", "pos": target})
	if kind == "gas":
		events.append({"type": "explosion", "pos": target})
		_damage("gas", events)


func _damage(reason: String, events: Array[Dictionary]) -> void:
	hull = maxi(hull - 1, 0)
	if hull == 0:
		_lose(reason, events)


## True if there was rock there to brace.
func _brace(cell: Vector2i) -> bool:
	var t := _tile(layer, cell)
	if t["kind"] != "unstable" or t["braced"]:
		return false
	t["braced"] = true
	mapped(layer).set_bitv(cell, true)
	return true


func _extract(events: Array[Dictionary]) -> void:
	var t := _tile(layer, rover_cell)
	var take := mini(int(t["ore"]["units"]), cargo_max - cargo_total())
	if run_state != null:
		take = run_state.scoop(take)
	if take <= 0:
		return
	var res: String = t["ore"]["res"]
	cargo[res] = int(cargo.get(res, 0)) + take
	_set_units(t, int(t["ore"]["units"]) - take)
	events.append({"type": "extracted", "res": res, "n": take})


func _set_units(t: Dictionary, units: int) -> void:
	if units > 0:
		t["ore"]["units"] = units
	else:
		t.erase("ore")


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


## A refused action: a little battery, so a program that keeps trying ends.
func _blocked() -> void:
	last_blocked = true
	_drain(Tuning.DIG_COST_BLOCKED)


func _start(type: String, seconds: float, target: Variant) -> void:
	_action = {"type": type, "t": 0.0, "total": maxf(seconds * _time_scale, 0.05), "target": target}


## The next tile towards the shaft over mapped open ground (breadth-first); the
## rover's own if there is no way or it is already there.
func _step_home() -> Vector2i:
	if at_shaft() or layer == 0:
		return rover_cell
	var came := {shaft: shaft}  # cell -> the next cell towards the shaft
	var queue: Array[Vector2i] = [shaft]
	while not queue.is_empty() and not came.has(rover_cell):
		var p: Vector2i = queue.pop_front()
		for d in DIRS:
			var n: Vector2i = p + d
			if not came.has(n) and (n == rover_cell or tile(layer, n).get("kind") in ["open", "shaft"]):
				came[n] = p
				queue.append(n)
	return came.get(rover_cell, rover_cell)


func _drain(cost: float) -> void:
	battery = maxf(battery - cost / _capacity, 0.0)
