class_name Interpreter
extends RefCounted
## Runs a block program (docs/CONTRACTS.md §5) one action per step. Pure logic: no
## scene, no autoloads. The caller owns the clock and calls step() every
## Tuning.MINING_STEP_S.
##
## The world is any object with:
##   check(cond: String) -> bool   "rock_ahead" | "ore_here" | "battery_low" | "at_base" |
##                                 "quake_warning" | "eruption_warning" | "debris_overhead" |
##                                 "in_danger_zone"; digs add "gas_ahead" |
##                                 "hard_rock_ahead" | "signal_lost" | "cargo_full"
##   act(op: String) -> bool       "forward" | "turn_left" | "turn_right" | "drill" | "wait" |
##                                 "move_to_safe_tile"; one tile / one turn / one step.
##                                 false means it crashed. Digs add "turn_up" |
##                                 "turn_down" | "extract" | "brace" | "return_to_shaft"
##   battery() -> float            the program stops when this is <= 0 (or a
##                                 `battery` property, as DigState has)
## The world drains its own battery inside act().
##
## Dig conditions and ops (CONTRACTS §13) use more of the world:
##   depth_m() -> float            for {"cond": "depth_gt", "n": metres}
##                                 {"cond": "battery_lt", "n": percent} reads battery()
##   at_shaft() -> bool            return_to_shaft repeats until it is true (or the world
##                                 sets last_blocked), no time if already there
##   use(item: String) -> bool     {"op": "use", "item": id}; false = not used
## Layered digs (CONTRACTS §15) add "go_to_shaft" (repeats like return_to_shaft, which
## stays as an alias), act({"op": "lift_to", "n": layer}) and check() of
## {"cond": "on_layer", "n": layer}. "turn_up" and "turn_down" still reach act(),
## which treats them as blocked.
## A block's "cond" may be a string, such a dictionary, or {"any": [cond, ...]}.
##
## `forward n` and `wait n` take n steps. Control blocks (repeat, repeat_until, if) take
## no time. `repeat_until` checks its condition before every pass, so it can run zero times.
## The end of the program and an empty battery are found by the step after the last action,
## so the last block stays active for its whole step.

## Control blocks evaluated in one step before the step is spent as a "wait". This is
## what stops a loop with no actions in it (e.g. an empty repeat_until) from hanging.
const MAX_CONTROL_OPS_PER_STEP := 256

const ACTIONS: Array[String] = ["forward", "turn_left", "turn_right", "drill", "wait",
	"move_to_safe_tile", "turn_up", "turn_down", "return_to_shaft", "go_to_shaft", "lift_to",
	"extract", "brace", "use"]
## Ops repeated "n" times (n defaults to 1).
const COUNTED: Array[String] = ["forward", "drill", "wait"]
## Ops repeated until the world says the bot is at the shaft.
const HOMING: Array[String] = ["return_to_shaft", "go_to_shaft"]
## return_to_shaft gives up after this many steps (no route can be longer).
const RETURN_MAX_STEPS := 200
## move_to_safe_tile repeats (one step per tile or turn) while check("in_danger_zone")
## holds, at most this many steps; it takes no time when the rover is already safe.
const SAFE_MAX_STEPS := 40

## "idle" | "running" | "done" | "crashed" (telemetry key `program_state`).
var state := "idle"
## Why it stopped: "" while idle or running, else "end" | "battery" | "crash".
var stop_reason := ""
## Path of the block whose action ran in the last step (telemetry key `active_block`).
## [] when nothing is running. After a crash it stays on the block that crashed.
var active_path: Array = []

var _world: Object
var _frames: Array[Dictionary] = []  # {list, i, path, block, left}; block is the owning loop or {}
var _pending := {}  # {op, left, path, item?, n?}: an action with steps still to run


func load_program(program: Array, world: Object) -> void:
	_world = world
	_frames = [{"list": program, "i": 0, "path": [], "block": {}, "left": 0}]
	_pending = {}
	active_path = []
	stop_reason = ""
	state = "running"


## A copy that carries on from here against another world (the dig's dry run).
## Program lists and blocks are shared (they are only read); positions are copied.
func fork(world: Object) -> Interpreter:
	var copy := Interpreter.new()
	copy._world = world
	for frame in _frames:
		copy._frames.append(frame.duplicate())
	copy._pending = _pending.duplicate()
	copy.state = state
	copy.stop_reason = stop_reason
	copy.active_path = active_path.duplicate()
	return copy


func stop() -> void:
	if state == "running":
		_finish("done", "end")


## Runs one action. Returns its op, or "" if no action ran (not running, or the program
## just ended).
func step() -> String:
	if state != "running":
		return ""
	if _battery() <= 0.0:
		_finish("done", "battery")
		return ""
	var ops := 0
	while _pending.is_empty():
		if _frames.is_empty():
			_finish("done", "end")
			return ""
		var frame: Dictionary = _frames.back()
		ops += 1
		if ops > MAX_CONTROL_OPS_PER_STEP:
			var loop_path: Array = frame["path"]
			_pending = {"op": "wait", "left": 1, "path": loop_path.slice(0, -1)}
			break
		_advance(frame)
	return _act()


func _finish(new_state: String, reason: String) -> void:
	state = new_state
	stop_reason = reason
	_frames = []
	_pending = {}
	if new_state != "crashed":
		active_path = []


func _act() -> String:
	var op: String = _pending["op"]
	var item: String = _pending.get("item", "")
	var n: int = _pending.get("n", 0)
	active_path = _pending["path"]
	_pending["left"] -= 1
	if _pending["left"] <= 0:
		_pending = {}
	if op == "use":
		if _world.has_method("use"):
			_world.use(item)
	elif not _world.act({"op": op, "n": n} if op == "lift_to" else op):
		_finish("crashed", "crash")
	elif op == "move_to_safe_tile" and _safe_done():
		_pending = {}
	elif op in HOMING and (_world.at_shaft() or _world.get("last_blocked") == true):
		_pending = {}
	return op


func _battery() -> float:
	return _world.battery() if _world.has_method("battery") else _world.battery


## Takes one control-flow step in the innermost list: starts the next block, or closes
## the list when it is finished.
func _advance(frame: Dictionary) -> void:
	var list: Array = frame["list"]
	var i: int = frame["i"]
	if i >= list.size():
		var owner: Dictionary = frame["block"]
		var again := false
		match owner.get("op", ""):
			"repeat":
				frame["left"] -= 1
				again = frame["left"] > 0
			"repeat_until":
				again = not _cond(owner)
		if again:
			frame["i"] = 0
		else:
			_frames.pop_back()
		return
	frame["i"] = i + 1
	var block: Dictionary = list[i]
	var base: Array = frame["path"]
	var path: Array = base + [i]
	var op: String = block.get("op", "")
	match op:
		"forward", "drill", "wait":
			var n := int(block.get("n", 1))
			if n >= 1:
				_pending = {"op": op, "left": n, "path": path}
		"move_to_safe_tile":
			if _world.check("in_danger_zone"):
				_pending = {"op": op, "left": SAFE_MAX_STEPS, "path": path}
		"return_to_shaft", "go_to_shaft":
			if _world.has_method("at_shaft") and not _world.at_shaft():
				_pending = {"op": op, "left": RETURN_MAX_STEPS, "path": path}
		"use":
			_pending = {"op": op, "left": 1, "path": path, "item": str(block.get("item", ""))}
		"lift_to":
			_pending = {"op": op, "left": 1, "path": path, "n": int(block.get("n", 0))}
		"repeat":
			var n := int(block.get("n", 1))
			if n >= 1:
				_push(block, "body", path, n)
		"repeat_until":
			if not _cond(block):
				_push(block, "body", path, 0)
		"if":
			_push(block, "then" if _cond(block) else "else", path, 0)
		_:
			if op in ACTIONS:
				_pending = {"op": op, "left": 1, "path": path}


## move_to_safe_tile is done when the world says so (it may also restore the heading),
## or, for a world without safe_move_done(), once it is out of the danger zone.
func _safe_done() -> bool:
	if _world.has_method("safe_move_done"):
		return _world.safe_move_done()
	return not _world.check("in_danger_zone")


func _push(block: Dictionary, child: String, path: Array, left: int) -> void:
	var list: Array = block.get(child, [])
	_frames.append({"list": list, "i": 0, "path": path + [child], "block": block, "left": left})


func _cond(block: Dictionary) -> bool:
	return _eval(block.get("cond", "")) != bool(block.get("not", false))


func _eval(cond: Variant) -> bool:
	if not cond is Dictionary:
		return _world.check(str(cond))
	var value := false
	if cond.has("any"):
		value = (cond["any"] as Array).any(func(c: Variant) -> bool: return _eval(c))
	else:
		var n := float(cond.get("n", 0))
		match str(cond.get("cond", "")):
			"depth_gt":
				value = _world.has_method("depth_m") and _world.depth_m() > n
			"battery_lt":
				value = _battery() * 100.0 < n
			"on_layer":
				value = _world.check(cond)  # the world reads "n"
			var name:
				value = _world.check(name)
	return value != bool(cond.get("not", false))
