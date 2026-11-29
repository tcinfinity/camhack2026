class_name DigDryRun
extends DigState
## A dry run over what Earth knows (CB-005 §4): Simulate, and the dashed path ahead
## of a program or the commands in flight. A DigState of the surveyed layer, so the
## rules are the real ones; it holds nothing sonar has not seen and stops (end
## "unmapped") before it would act on the dark. Owner: C.

const MAX_STEPS := 300

var left_map := false
var _path: Array[Vector2i] = []
var _seconds := 0.0
var _end := ""  # "" while running | "unmapped" | "hazard" | "lift"


## `survey` is DigState.survey(); `opts` as DigState's (the drill, cargo room, …).
static func from_survey(survey: Dictionary, opts := {}) -> DigDryRun:
	var dims: Vector2i = survey["size"]
	var chars := {}
	for c: String in CHARS:
		chars[CHARS[c]] = c
	var rows: Array = []
	var ore: Array = []
	for y in dims.y:
		var row := ""
		for x in dims.x:
			var t: Dictionary = survey["tiles"].get(Vector2i(x, y), {})
			row += chars.get(t.get("kind", "bedrock"), "#")
			if t.has("ore"):
				ore.append({"at": [x, y], "res": t["ore"]["res"], "units": t["ore"]["units"]})
		rows.append(row)
	var shaft_cell: Vector2i = survey["shaft"]
	var id: int = survey["layer"]
	var merged := opts.duplicate()
	merged["sonar_s"] = INF  # a dry run learns nothing
	var sim := DigDryRun.new({"shaft": [shaft_cell.x, shaft_cell.y],
		"layers": [{"id": id, "depth_m": [survey["depth_m"]], "rock": survey["rock"], "rows": rows,
			"ore": ore}]}, merged)
	sim.layer = id
	sim.rover_cell = survey["rover"]
	sim.heading = survey["heading"]
	for cell: Vector2i in survey["tiles"]:
		sim.mapped(id).set_bitv(cell, true)
		sim._tile(id, cell)["dug"] = survey["tiles"][cell]["dug"]
		sim._tile(id, cell)["braced"] = survey["tiles"][cell]["braced"]
	return sim


## Runs `program` from the top. Returns {path: [cell], end, seconds, cargo, battery};
## end is "end" | "unmapped" | "hazard" | "lift" | "battery" | "limit".
func run_program(program: Array) -> Dictionary:
	var interp := Interpreter.new()
	interp.load_program(program, self)
	return run(interp)


## As run_program, for an interpreter already part way (bound or forked here).
func run(interp: Interpreter) -> Dictionary:
	if interp._world != self:
		interp = interp.fork(self)
	_begin()
	for i in MAX_STEPS:
		if _end != "" or interp.state != "running":
			return _result("battery" if interp.stop_reason == "battery" else "end")
		interp.step()
		_settle()
	return _result("limit")


## Manual commands, in the order they will arrive.
func run_ops(ops: Array) -> Dictionary:
	_begin()
	for op: Variant in ops:
		if _end != "":
			break
		act(op)
		_settle()
	return _result("end")


func check(cond: Variant) -> bool:
	if str(cond) in ["gas_ahead", "hard_rock_ahead"] and _dark(ahead()):
		left_map = true
		_end = "unmapped"
	return super(cond)


func act(op: Variant) -> bool:
	var id := str(op.get("op", "")) if op is Dictionary else str(op)
	var target := rover_cell + DIRS[MOVES.find(id)] if id in MOVES else ahead()
	if left_map or ((id in MOVES or id in ["forward", "drill"]) and _dark(target)):
		left_map = true
		_end = "unmapped"
		return true
	return super(op)


## A consumable in a dry run learns nothing and spends nothing.
func use(_item: String) -> bool:
	return true


## Digging in a dry run maps nothing.
func _open_around(_cell: Vector2i) -> void:
	pass


## On the layer, and sonar has not been there.
func _dark(cell: Vector2i) -> bool:
	return _inside(layer, cell) and not mapped(layer).get_bitv(cell)


func _begin() -> void:
	_path = [rover_cell]
	_seconds = 0.0
	_end = ""


## Lets the action in progress finish and notes where it leads.
func _settle() -> void:
	while busy() and not lost:
		_seconds += _action["total"] - _action["t"]
		for event: Dictionary in advance(_action["total"]):
			if event["type"] in ["explosion", "cave_in"]:
				_end = "hazard"
			elif event["type"] == "lift" and _end == "":
				_end = "lift"  # other layers are not in this survey
	if rover_cell != _path[-1]:
		_path.append(rover_cell)


func _result(otherwise: String) -> Dictionary:
	return {"path": _path, "end": _end if _end != "" else otherwise, "seconds": _seconds,
		"cargo": cargo_total(), "battery": battery}
