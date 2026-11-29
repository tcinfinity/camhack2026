extends RefCounted
## A site's deep dig as data (CB-005, CONTRACTS §15): the layer table
## (data/dig_layers.json) with each layer's tiles, authored in
## res://levels/digs/<site>.json or generated from a seed of the site id (the same
## every visit). A layer the file does not list is generated. Owner: C.
##
## level(): {id, title, shaft: [x, y], program, layers: [the table's entry plus
## {holds: [res], size: [w, h], rows, ore: [{at, res, units}], caves: [{name, cells}]}]}.
## The table's `ore` (what a layer may hold) is renamed `holds`.

const Sieve := preload("res://data/Sieve.gd")
const TABLE_PATH := "res://data/dig_layers.json"
const LEVEL_PATH := "res://levels/digs/%s.json"
const SHAFT := Vector2i(6, 6)
const ROCK_CHARS := {"regolith": "r", "sandstone": "s", "basalt": "B", "crust": "c", "magma_margin": "m"}
## Per layer id: gas pockets, unstable tiles, basalt intrusions, ore deposits.
const PLAN := {1: [1, 0, 1, 4], 2: [3, 3, 2, 6], 3: [3, 4, 0, 6], 4: [4, 4, 0, 5], 5: [4, 5, 0, 5]}


## The layer table, with the site's overrides applied.
static func table(site_id := "") -> Array:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TABLE_PATH))
	var overrides: Dictionary = data.get("sites", {}).get(site_id, {})
	var out: Array = []
	for entry: Dictionary in data["layers"]:
		entry["id"] = int(entry["id"])
		entry.merge(overrides.get(str(entry["id"]), {}), true)
		out.append(entry)
	return out


static func level(site_id: String) -> Dictionary:
	var file: Dictionary = {}
	if FileAccess.file_exists(LEVEL_PATH % site_id):
		file = JSON.parse_string(FileAccess.get_file_as_string(LEVEL_PATH % site_id))
	var shaft := Vector2i(int(file["shaft"][0]), int(file["shaft"][1])) if file.has("shaft") else SHAFT
	var authored := {}
	for layer: Dictionary in file.get("layers", []):
		authored[int(layer["id"])] = layer
	var layers: Array = []
	for entry: Dictionary in table(site_id):
		entry["holds"] = entry["ore"]
		var id: int = entry["id"]
		var tiles: Dictionary = authored[id].duplicate(true) if authored.has(id) else _generate(site_id, entry, shaft)
		tiles.erase("id")
		entry.merge(tiles, true)
		entry["size"] = [str(entry["rows"][0]).length(), entry["rows"].size()]
		entry["caves"] = entry.get("caves", [])
		layers.append(entry)
	return {
		"id": site_id,
		"title": str(file.get("title", "DEEP DIG · %s" % site_id.replace("_", " ").to_upper())),
		"shaft": [shaft.x, shaft.y],
		"layers": layers,
		# What --autoplay uploads: to the first ore, three tiles east, and home.
		"program": file.get("program", [
			{"op": "forward", "n": 3},
			{"op": "if", "cond": "ore_here", "then": [{"op": "extract"}], "else": []},
			{"op": "return_to_shaft"},
		]),
	}


## Rock round the shaft with caves, ore and hazards. The three tiles east of the
## shaft are left as plain rock, with the first deposit on the third.
static func _generate(site_id: String, entry: Dictionary, shaft: Vector2i) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s/%d" % [site_id, entry["id"]])
	var size := Tuning.DIG_LAYER_SIZE
	var grid: Array = []  # rows of characters
	for y in size.y:
		var row: Array = []
		row.resize(size.x)
		row.fill(ROCK_CHARS[entry["rock"]])
		grid.append(row)
	grid[shaft.y][shaft.x] = "O"
	var taken := {}  # cells nothing else may be put on
	for step in range(0, 4):
		taken[shaft + Vector2i(step, 0)] = true
	for d: Vector2i in [Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]:
		taken[shaft + d] = true
	var plan: Array = PLAN.get(entry["id"], PLAN[5])
	var caves: Array = []
	if entry.get("caves", false):
		for n in 2:
			var cells: Array = []
			var p := _free_cell(rng, taken)
			for i in 30:
				if not taken.has(p):
					taken[p] = true
					grid[p.y][p.x] = "."
					cells.append([p.x, p.y])
				var step: Vector2i = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN][rng.randi_range(0, 3)]
				p = (p + step).clamp(Vector2i.ZERO, size - Vector2i.ONE)
			caves.append({"name": "Cave %d" % (n + 1), "cells": cells})
	for i in int(plan[2]):
		var corner := _free_cell(rng, taken)
		for y in 3:
			for x in 2:
				var p := (corner + Vector2i(x, y)).min(size - Vector2i.ONE)
				if not taken.has(p):
					taken[p] = true
					grid[p.y][p.x] = "B"
	for hazard: Array in [["G", plan[0]], ["U", plan[1]]]:
		for i in int(hazard[1]):
			var p := _free_cell(rng, taken)
			taken[p] = true
			grid[p.y][p.x] = hazard[0]
	var rows: Array = grid.map(func(row: Array) -> String: return "".join(PackedStringArray(row)))
	return {"rows": rows, "caves": caves, "ore": _deposits(site_id, entry, shaft, int(plan[3]), rng, taken)}


## Ores the site yields and the layer holds, picked in proportion to the site's weights.
static func _deposits(site_id: String, entry: Dictionary, shaft: Vector2i, n: int,
		rng: RandomNumberGenerator, taken: Dictionary) -> Array:
	var weights := Sieve.yields(site_id, "dig")
	var ores: Array = (entry["holds"] as Array).filter(func(r: String) -> bool: return float(weights.get(r, 0.0)) > 0.0)
	var out: Array = []
	if ores.is_empty():
		return out
	var total := 0.0
	for res: String in ores:
		total += float(weights[res])
	for i in n:
		var at := shaft + Vector2i(3, 0) if i == 0 else _free_cell(rng, taken)
		taken[at] = true
		var roll := rng.randf() * total
		var picked: String = ores[-1]
		for res: String in ores:
			roll -= float(weights[res])
			if roll <= 0.0:
				picked = res
				break
		out.append({"at": [at.x, at.y], "res": picked, "units": rng.randi_range(2, 3)})
	return out


static func _free_cell(rng: RandomNumberGenerator, taken: Dictionary) -> Vector2i:
	var p := SHAFT
	while p == SHAFT or taken.has(p):
		p = Vector2i(rng.randi_range(0, Tuning.DIG_LAYER_SIZE.x - 1), rng.randi_range(0, Tuning.DIG_LAYER_SIZE.y - 1))
	return p
