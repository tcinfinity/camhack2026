class_name DigSim
extends DigWorld
## A dry run of a dig program over what Earth knows (CB-002 §5.2): "Simulate on
## mapped area" and the dashed preview path. Built from DigWorld.survey(), so it holds
## nothing that sonar has not seen, and it stops (end "unmapped") as soon as the
## program would look or dig into the dark. Pure logic. Owner: C.

const MAX_STEPS := 300

var left_map := false
var _known := {}  # tile index -> true; digging in the sim never adds to it


static func from_survey(s: Dictionary) -> DigSim:
	var sim := DigSim.new({
		"width": s["width"], "height": s["height"], "shaft_x": s["shaft"].x,
		"cargo_max": s["cargo_max"], "hull": s["hull"], "shadow_m": s["shadow_m"],
	})
	sim._load(s)
	return sim


## Runs `program` from the top, from where the survey has the bot. See run().
func run_program(program: Array) -> Dictionary:
	var interp := Interpreter.new()
	interp.load_program(program, self)
	return run(interp)


## Finishes the action in progress, then runs `interp` (already bound to this world, or
## forked from one that is). Returns {path: [{pos, t}], end, seconds, cargo, charge}:
## end is "end" | "unmapped" | "lost" | "battery" | "limit"; t is seconds from now.
func run(interp: Interpreter) -> Dictionary:
	if interp._world != self:
		interp = interp.fork(self)
	var path: Array[Dictionary] = [{"pos": pos, "t": 0.0}]
	var t := _settle(path, 0.0)
	var end := "limit"
	for i in MAX_STEPS:
		if lost:
			end = "lost"
			break
		if interp.state != "running":
			end = "battery" if interp.stop_reason == "battery" else "end"
			break
		interp.step()
		if left_map:
			end = "unmapped"
			break
		t = _settle(path, t)
	return {"path": path, "end": end, "seconds": t, "cargo": cargo_total(), "charge": charge}


## Where the bot is `t` seconds into a dry run's path: a tile is reached when its
## action finishes.
static func pos_at(path: Array, t: float) -> Vector2i:
	var at: Vector2i = path[0]["pos"]
	for step: Dictionary in path:
		if step["t"] > t + 1e-6:
			break
		at = step["pos"]
	return at


func known(p: Vector2i) -> bool:
	return tile(p)["kind"] == "bedrock" or _known.has(p.x + p.y * width)


func check(cond: String) -> bool:
	if cond in ["gas_ahead", "hard_rock_ahead"] and not known(ahead()):
		left_map = true
	return super(cond)


func act(op: String) -> bool:
	if op in ["forward", "drill"] and not known(ahead()):
		left_map = true
	return true if left_map else super(op)


## A probe in a dry run learns nothing and spends nothing.
func use(_item: String) -> bool:
	return true


func _load(s: Dictionary) -> void:
	for i in _tiles.size():
		if s["tiles"].has(i):
			_tiles[i] = s["tiles"][i].duplicate()
			_known[i] = true
		else:
			_tiles[i] = {"kind": "unknown", "res": "", "n": 0, "dug": false, "mapped": false,
				"gas": false, "echo": "", "contents": ""}
	pos = s["pos"]
	heading = s["heading"]
	horizontal = s["horizontal"]
	charge = s["charge"]
	cargo = s["cargo"].duplicate()
	_action = s["action"].duplicate()
	_drill_speed = s["drill_speed"]
	_capacity = s["capacity"]
	_time_scale = s["time_scale"]


## Lets the action in progress finish; adds the tile it reaches to the path.
func _settle(path: Array[Dictionary], t: float) -> float:
	if not busy():
		return t
	var left: float = _action["total"] - _action["t"]
	advance(left)
	t += left
	if pos != path[-1]["pos"]:
		path.append({"pos": pos, "t": t})
	return t
