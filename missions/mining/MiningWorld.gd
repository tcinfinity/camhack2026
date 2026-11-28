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
## x grows east, y grows south. Outside the grid counts as rock.

const SIZE := 12
const GROUND := "."
const ROCK := "#"
const ORE := "o"
const ICE := "i"
const BASE := "B"

const NORTH := 0
const EAST := 1
const SOUTH := 2
const WEST := 3
const DIRS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]

var pos := Vector2i.ZERO
var dir := EAST
var hull := 0
var charge := 1.0
var ore := 0
var goal := 1
var must_return := true
## Cells whose deposit has been drilled, as x + y * SIZE, in drilling order.
var drilled: Array = []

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
			return tile(ahead()) == ROCK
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
			if tile(ahead()) == ROCK:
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
