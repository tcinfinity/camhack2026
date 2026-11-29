class_name WaterPlant
extends RefCounted
## CB-003 §2.3: ice -> water -> propellant. Recipes in data/water_recipes.json.

const DATA := "res://data/water_recipes.json"


static func recipes() -> Dictionary:
	var all: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	all.erase("_comment")
	return all


## `batches` of a recipe on a stock {resource: int}, with the Water Plant at
## `tier`. Returns {ok, reason, stock}; the given stock is not changed.
static func exchange(stock: Dictionary, recipe_id: String, tier: int, batches := 1) -> Dictionary:
	var recipe: Dictionary = recipes().get(recipe_id, {})
	var out := stock.duplicate()
	if recipe.is_empty() or batches < 1:
		return {"ok": false, "reason": "Unknown recipe", "stock": out}
	if tier < int(recipe["tier"]):
		return {"ok": false, "reason": "Needs Water Plant tier %d" % int(recipe["tier"]), "stock": out}
	for res: String in recipe["in"]:
		if int(out.get(res, 0)) < int(recipe["in"][res]) * batches:
			return {"ok": false, "reason": "Not enough %s" % res, "stock": stock.duplicate()}
	for res: String in recipe["in"]:
		out[res] = int(out[res]) - int(recipe["in"][res]) * batches
	for res: String in recipe["out"]:
		out[res] = int(out.get(res, 0)) + int(recipe["out"][res]) * batches
	return {"ok": true, "reason": "", "stock": out}


## The base's Water Plant does `batches`: ice from the Economy, water and
## propellant in GameState. Returns {ok, reason}.
static func run(recipe_id: String, batches := 1) -> Dictionary:
	var stock := {"ice": Economy.amount("ice"), "water": GameState.water,
		"propellant": GameState.propellant}
	var made := exchange(stock, recipe_id, Buildings.tier("water_plant"), batches)
	if made["ok"]:
		var out: Dictionary = made["stock"]
		Economy.spend({"ice": int(stock["ice"]) - int(out["ice"])})
		GameState.water = int(out["water"])
		GameState.propellant = int(out["propellant"])
	return {"ok": made["ok"], "reason": made["reason"]}


## After each run or dig: with electrolysis and a Return Launcher to feed, the
## plant works towards one launch's propellant, using only the ice that takes.
static func after_run() -> void:
	if Buildings.tier("return_launcher") < 1 \
			or Buildings.tier("water_plant") < int(recipes()["electrolysis"]["tier"]):
		return
	while GameState.propellant < int(Shipments.data()["propellant"]):
		if not run("electrolysis")["ok"] and not run("melt")["ok"]:
			return
