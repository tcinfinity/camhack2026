class_name MiningWorld
extends RefCounted
## The TRUE state of one mining level: the 12x12 grid and the rover on it. Pure rules,
## no nodes. It is the world object blocks/Interpreter.gd drives (check / act / battery).
##
## Level file format (levels/mining_<id>.json):
##   id, title, hint   strings for the HUD
##   rows              12 strings of 12 characters, north row first:
##                       '.' ground   '#' rock   'o' ore   'i' ice   'B' base pad (exactly one;
##                       the rover starts on it)
##   facing            "N" | "E" | "S" | "W": the rover's start heading
##   goal              deposits (ore or ice) to drill before returning to the base pad
##   return_to_base    optional, default true; false wins as soon as the goal is drilled
##   battery           start charge, 0..1
##   rockfall          optional [[x, y], ...]: tiles that turn to rock during the blackout;
##                     its presence schedules the solar conjunction (see Mining.gd)
##   rockfall_ahead    optional: also plant a rock this many tiles ahead of the rover
##   starter           optional program loaded into an empty block editor
##   solution          a program (docs/CONTRACTS.md §5) that wins the level; used by the
##                     tests and by --autoplay
##   hazards           optional [{"type": "quake"|"eruption"|"debris", "at": s, "tiles": [[x, y], ...],
##                     "lead": s, "rocks": [[x, y], ...]}]: live hazards (CB-001 §5.3), warned
##                     `at` seconds into the level; HazardDirector raises a short lead. A quake
##                     drops rocks on `rocks` (default: about a third of its tiles).
## x grows east, y grows south. Outside the grid counts as rock.
## Lava ('L', from an eruption) is impassable like rock and hurts; rock_ahead is true for it.

const SIZE := 12
const GROUND := "."
const ROCK := "#"
const ORE := "o"
const ICE := "i"
const BASE := "B"
const LAVA := "L"

const NORTH := 0
const EAST := 1
const SOUTH := 2
const WEST := 3
const DIRS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]

var pos := Vector2i.ZERO
## The base pad (where the rover starts and where `retreat` drives to).
var base := Vector2i.ZERO
var dir := EAST
var hull := 0
var charge := 1.0
var ore := 0
var goal := 1
var must_return := true
## Cells whose deposit has been drilled, as x + y * SIZE, in drilling order.
var drilled: Array = []
## Steps the rover still loses after a quake caught it.
var stunned := 0

var _tiles: Array[String] = []


## Reads levels/mining_<id>.json. Returns {} if it is missing or not valid JSON.
static func load_level(id: String) -> Dictionary:
	var text := FileAccess.get_file_as_string("res://levels/mining_%s.json" % id)
	var data: Variant = JSON.parse_string(text) if text != "" else null
	return data if data is Dictionary else {}


func _init(level: Dictionary) -> void:
	var rows: Array = level.get("rows", [])
	for y in SIZE:
		var row: String = rows[y] if y < rows.size() else ""
		for x in SIZE:
			var ch := row[x] if x < row.length() else GROUND
			_tiles.append(ch)
			if ch == BASE:
				pos = Vector2i(x, y)
				base = pos
	dir = maxi("NESW".find(str(level.get("facing", "E"))), 0)
	goal = int(level.get("goal", 1))
	must_return = bool(level.get("return_to_base", true))
	charge = float(level.get("battery", 1.0))
	hull = Tuning.HULL_MAX


func tile(p: Vector2i) -> String:
	if p.x < 0 or p.y < 0 or p.x >= SIZE or p.y >= SIZE:
		return ROCK
	return _tiles[p.x + p.y * SIZE]


## A rockfall lands on `p`. Any deposit there is buried.
func set_rock(p: Vector2i) -> void:
	if p.x >= 0 and p.y >= 0 and p.x < SIZE and p.y < SIZE:
		_tiles[p.x + p.y * SIZE] = ROCK


func set_tile(p: Vector2i, ch: String) -> void:
	if p.x >= 0 and p.y >= 0 and p.x < SIZE and p.y < SIZE:
		_tiles[p.x + p.y * SIZE] = ch


## True where the rover cannot drive: rock, lava, or off the map.
func blocked(p: Vector2i) -> bool:
	var ch := tile(p)
	return ch == ROCK or ch == LAVA


## A hazard strikes on Mars (CB-001 §5.3). Returns the tiles it changed, as
## [[cell, tile], ...] with cell = x + y * SIZE. Never puts rock on the rover or the base.
func strike(h: Dictionary) -> Array:
	var changes: Array = []
	var area: Array = h.get("tiles", [])
	var inside := pos in area
	match str(h.get("type", "")):
		"quake":
			var rocks: Array = h.get("rocks", _default_rocks(area, int(h.get("id", 0))))
			for p: Vector2i in rocks:
				if p != pos and tile(p) != BASE and not blocked(p):
					_change(p, ROCK, changes)
			if inside:
				stunned = Tuning.MINING_QUAKE_STUN_STEPS
		"debris":
			for p: Vector2i in area:
				if p == pos:
					hull = maxi(hull - 1, 0)
				elif tile(p) != BASE and not blocked(p):
					_change(p, ROCK, changes)
		"eruption":
			for p: Vector2i in area:
				if tile(p) != BASE and not blocked(p):
					_change(p, LAVA, changes)
			if inside:
				hull = maxi(hull - 1, 0)
	return changes


func _change(p: Vector2i, ch: String, changes: Array) -> void:
	set_tile(p, ch)
	changes.append([p.x + p.y * SIZE, ch])


## About a third of the area, picked by a fixed pattern so a level replays the same.
func _default_rocks(area: Array, salt: int) -> Array:
	var out: Array = []
	for p: Vector2i in area:
		if (p.x * 7 + p.y * 13 + salt) % 3 == 0:
			out.append(p)
	return out


## The next op that takes the rover towards `target` along the shortest open route
## (breadth-first over tiles that are not blocked): "forward", "turn_left" or
## "turn_right". "" when it is already there or no route exists. Call it every step,
## so a route through new rocks or lava is replanned.
func route_step(target: Vector2i) -> String:
	if pos == target or blocked(target):
		return ""
	var came := {pos: pos}
	var queue: Array[Vector2i] = [pos]
	while not queue.is_empty() and not came.has(target):
		var p: Vector2i = queue.pop_front()
		for d in DIRS:
			var n: Vector2i = p + d
			if not came.has(n) and not blocked(n):
				came[n] = p
				queue.append(n)
	if not came.has(target):
		return ""
	var step := target
	while came[step] != pos:
		step = came[step]
	var want := DIRS.find(step - pos)
	if want == dir:
		return "forward"
	return "turn_right" if want == (dir + 1) % 4 else "turn_left"


func ahead() -> Vector2i:
	return pos + DIRS[dir]


func is_won() -> bool:
	return ore >= goal and (tile(pos) == BASE or not must_return)


# --- The interface the interpreter uses --------------------------------------

func battery() -> float:
	return charge


func check(cond: String) -> bool:
	match cond:
		"rock_ahead":
			return blocked(ahead())
		"ore_here":
			return tile(pos) == ORE or tile(pos) == ICE
		"battery_low":
			return charge < Tuning.MINING_BATTERY_LOW
		"at_base":
			return tile(pos) == BASE
	return false


## Performs one action. Returns false if the rover crashed (drove into rock).
func act(op: String) -> bool:
	match op:
		"forward":
			_drain(Tuning.MINING_COST_MOVE)
			if blocked(ahead()):
				hull = maxi(hull - 1, 0)
				return false
			pos = ahead()
		"turn_left":
			_drain(Tuning.MINING_COST_TURN)
			dir = (dir + 3) % 4
		"turn_right":
			_drain(Tuning.MINING_COST_TURN)
			dir = (dir + 1) % 4
		"drill":
			_drain(Tuning.MINING_COST_DRILL)
			if check("ore_here"):
				_tiles[pos.x + pos.y * SIZE] = GROUND
				drilled.append(pos.x + pos.y * SIZE)
				ore += 1
		"wait":
			_drain(Tuning.MINING_COST_WAIT)
	return true


func _drain(cost: float) -> void:
	charge = maxf(charge - cost, 0.0)
