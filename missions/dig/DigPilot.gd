## The scripted player of a dig (--autoplay): the manual commands that fetch one load
## of ore and ride the lift up. It reads the true map, and keeps off gas and unstable
## rock. Owner: C.

## Stop taking on ore once the trip is reckoned to use this much battery.
const BATTERY_BUDGET := 0.6


## Ops for DigState.act, from the shaft: compass moves, "extract" and lifts.
static func plan(dig: DigState) -> Array:
	var ops: Array = []
	var layer := dig.layer
	var at := dig.rover_cell
	var room := dig.cargo_max - dig.cargo_total()
	var spent := 0.0
	for id: int in dig.layer_ids():
		if id < dig.layer or room <= 0 or spent > BATTERY_BUDGET:
			continue
		if id != layer and not (dig.can_enter(id) and LayerGate.manual_allowed(id)):
			continue
		var taken := {}
		var here: Vector2i = at if id == layer else dig.shaft
		var route: Array = []
		while room > 0 and spent <= BATTERY_BUDGET:
			var path := _path(dig, id, here, func(c: Vector2i) -> bool:
				return dig.truth(id, c).has("ore") and not taken.has(c))
			if path.is_empty():
				break
			route.append_array(_moves(path))
			route.append("extract")
			spent += path.size() * 2.0 * (Tuning.DIG_COST_PER_DIG_S * 3.0 + Tuning.DIG_COST_MOVE)
			here = path[-1]
			taken[here] = true
			room -= int(dig.truth(id, here)["ore"]["units"])
		if route.is_empty():
			continue
		if id != layer:
			if at != dig.shaft:
				ops.append_array(_moves(_path(dig, layer, at, func(c: Vector2i) -> bool: return c == dig.shaft)))
			ops.append({"op": "lift", "to": id})
			layer = id
		ops.append_array(route)
		ops.append_array(_moves(_path(dig, id, here, func(c: Vector2i) -> bool: return c == dig.shaft)))
		at = dig.shaft
	ops.append({"op": "lift", "to": 0})
	return ops


## The shortest safe way from `from` to a cell `goal` accepts: the cells from `from`
## to it, both included; [] if there is none.
static func _path(dig: DigState, layer: int, from: Vector2i, goal: Callable) -> Array:
	var came := {from: from}
	var queue: Array[Vector2i] = [from]
	while not queue.is_empty():
		var p: Vector2i = queue.pop_front()
		if goal.call(p):
			var path: Array = [p]
			while p != from:
				p = came[p]
				path.push_front(p)
			return path
		for d in DigState.DIRS:
			var n: Vector2i = p + d
			if not came.has(n) and _safe(dig, layer, n):
				came[n] = p
				queue.append(n)
	return []


static func _safe(dig: DigState, layer: int, cell: Vector2i) -> bool:
	var t := dig.truth(layer, cell)
	match str(t.get("kind", "bedrock")):
		"bedrock", "gas":
			return false
		"unstable":
			return t["braced"]
		DigState.HARD:
			return dig.drill_tier >= 2
	return true


static func _moves(path: Array) -> Array:
	var out: Array = []
	for i in range(1, path.size()):
		out.append(DigState.MOVES[DigState.DIRS.find(path[i] - path[i - 1])])
	return out
