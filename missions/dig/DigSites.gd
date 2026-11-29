extends RefCounted
## The dig level for a site: its missions/dig/dig_<site>.json if there is one, else a
## map generated from a seed of the site id (the same every visit). Owner: C.

const LEVEL_PATH := "res://missions/dig/dig_%s.json"
const Sieve := preload("res://data/Sieve.gd")
const SHAFT_X := 3


static func level(site_id: String) -> Dictionary:
	var out: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LEVEL_PATH % site_id)) \
			if FileAccess.file_exists(LEVEL_PATH % site_id) else _generate(site_id)
	if Sieve.rarest(site_id) != "":
		out["world"]["echo_res"] = Sieve.rarest(site_id)
	return out


## A shaft, a drift to the east where the bot waits, ore straight ahead of it, and
## the rest scattered below and beyond.
static func _generate(site_id: String) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(site_id)
	var yields := Sieve.yields(site_id, "dig")
	var depth := rng.randi_range(3, 7)
	var end_x := rng.randi_range(8, 13)
	var open: Array = []
	for y in range(1, depth + 1):
		open.append([SHAFT_X, y])
	for x in range(SHAFT_X + 1, end_x + 1):
		open.append([x, depth])
	var used := {}  # Vector2i -> true
	var deposits: Array = [_deposit(Vector2i(end_x + 2, depth), yields, rng, used)]
	if Sieve.rarest(site_id) != "":
		deposits[0]["res"] = Sieve.rarest(site_id)  # the site's prize is the first in reach
	while deposits.size() < 6:
		var p := _free_tile(depth, rng, used)
		deposits.append(_deposit(p, yields, rng, used))
	var echoes: Array = []
	for contents: String in ["rare", "rare", "gas", "void"]:
		var p := _free_tile(depth, rng, used)
		used[p] = true
		echoes.append({"x": p.x, "y": p.y, "contents": contents})
	var gas: Array = []
	for i in 3:
		var p := _free_tile(depth, rng, used)
		used[p] = true
		gas.append([p.x, p.y])
	return {
		"id": site_id,
		"title": "DEEP DIG · %s · SHAFT 1" % site_id.replace("_", " ").to_upper(),
		"world": {
			"width": 25, "height": 18, "shaft_x": SHAFT_X,
			"open": open, "start": [end_x, depth], "heading": "right",
			"surveys": [[SHAFT_X, 2, 3], [end_x - 3, depth, 3], [end_x, depth, 3]],
			"deposits": deposits, "gas": gas, "echoes": echoes,
			"consumables": {"echo_probe": 1},
		},
		"program": [
			{"op": "repeat", "n": 3, "body": [
				{"op": "drill", "n": 1},
				{"op": "if", "cond": "ore_here", "then": [{"op": "extract"}], "else": []},
			]},
			{"op": "return_to_shaft"},
		],
	}


## A tile below the drift's top, clear of the shaft, of the row the program drills
## and of anything placed already.
static func _free_tile(depth: int, rng: RandomNumberGenerator, used: Dictionary) -> Vector2i:
	var p := Vector2i.ZERO
	while true:
		p = Vector2i(rng.randi_range(SHAFT_X + 3, 22), rng.randi_range(2, 14))
		if p.y != depth and not used.has(p):
			break
	return p


## Resource picked in proportion to what the site yields.
static func _deposit(p: Vector2i, yields: Dictionary, rng: RandomNumberGenerator, used: Dictionary) -> Dictionary:
	used[p] = true
	var total := 0.0
	for res: String in yields:
		total += float(yields[res])
	var roll := rng.randf() * total
	var picked := "iron"
	for res: String in yields:
		roll -= float(yields[res])
		if float(yields[res]) > 0.0 and roll <= 0.0:
			picked = res
			break
	return {"x": p.x, "y": p.y, "res": picked, "n": rng.randi_range(2, 3)}
