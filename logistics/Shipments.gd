extends Node
## Shipments to and from Earth (CB-003 §3). Owner: WS-6.
## Data: data/earth_recipes.json. Transit is counted in runs: advance() once
## after each. SaveGame keeps to_dict().
##
## The Echoes destroy the first canister ever sent: its telemetry reads like any
## other until it should have reached Earth, then StoryDirector gets
## "canister_destroyed". It also gets "shipment_sent" and "shipment_arrived".

signal shipment_arrived(items: Dictionary)

const PATH := "res://data/earth_recipes.json"
const LEGS: Array[String] = ["out", "processing", "back"]
const MISSILES := "earth_missiles"  # item id, and the count's key in GameState.story
## Set by the first missiles to arrive; it stays when they are all fired.
const MISSILES_DELIVERED := "earth_missiles_delivered"

var _list: Array[Dictionary] = []  # {id, recipe, batches, runs: [per leg], done, doomed}
var _data := {}


## The whole table: transit_runs, propellant, recipes…
func data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	return _data


## The payload that orders `batches` of a recipe.
func payload_for(recipe_id: String, batches := 1) -> Dictionary:
	return _times(data()["recipes"][recipe_id]["cost"], batches)


## What Earth would make from `payload`, or "".
func recipe_for(cargo: Dictionary) -> String:
	return _match(cargo).get("recipe", "")


## {"ok": bool, "reason": the first thing in the way, "" if nothing is}.
func can_send(cargo: Dictionary) -> Dictionary:
	var reason := _refusal(cargo)
	return {"ok": reason == "", "reason": reason}


## Launches a payload (resource id -> amount) to Earth and burns propellant;
## does nothing if can_send() says no.
func send(payload: Dictionary) -> void:
	var match_ := _match(payload)
	if not can_send(payload)["ok"] or not Economy.spend(payload):
		return
	GameState.propellant -= int(data()["propellant"])
	var times: Dictionary = data()["fast_transit_runs" if Buildings.unlocked("fast_transfer") else "transit_runs"]
	_list.append({"id": 1 if _list.is_empty() else int(_list.back()["id"]) + 1,
			"recipe": match_["recipe"], "batches": match_["batches"], "done": 0,
			"runs": LEGS.map(func(leg: String) -> int: return int(times[leg])),
			"doomed": not StoryDirector.flag("shipment_sent")})
	StoryDirector.on_event("shipment_sent")


## Oldest first: {id, recipe, name, payload, leg, runs_left and leg_runs (of this leg),
## total_left (runs until it arrives)}.
func in_transit() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s in _list:
		var left := -int(s["done"])
		var leg := 0
		for i in LEGS.size():
			left += int(s["runs"][i])
			leg = i
			if left > 0:
				break
		var recipe: Dictionary = data()["recipes"][s["recipe"]]
		out.append({"id": s["id"], "recipe": s["recipe"], "name": recipe["name"],
				"payload": _times(recipe["cost"], s["batches"]), "leg": LEGS[leg], "runs_left": left,
				"leg_runs": int(s["runs"][leg]), "total_left": _total(s) - int(s["done"])})
	return out


## Call once per run: shipments move on, and arrivals emit shipment_arrived.
func advance() -> void:
	for s in _list.duplicate():
		s["done"] = int(s["done"]) + 1
		if s["doomed"] and s["done"] >= int(s["runs"][0]):
			_list.erase(s)
			StoryDirector.on_event("canister_destroyed")
		elif s["done"] >= _total(s):
			_list.erase(s)
			_deliver(s)


## Earth missiles delivered and not yet fired.
func missiles() -> int:
	return int(GameState.story.get(MISSILES, 0))


## Resources go into the stores and missiles are counted; anything else (optics,
## the relay satellite) becomes the story flag Buildings asks for.
func _deliver(s: Dictionary) -> void:
	var items := _times(data()["recipes"][s["recipe"]]["items"], s["batches"])
	Economy.earn(items)  # ignores what is not a resource
	for item: String in items:
		if item == MISSILES:
			GameState.story[MISSILES] = missiles() + int(items[item])
			StoryDirector.set_flag(MISSILES_DELIVERED)
		elif item not in Economy.RESOURCES:
			StoryDirector.set_flag(item)
	StoryDirector.on_event("shipment_arrived")
	shipment_arrived.emit(items)


func to_dict() -> Dictionary:
	return {"in_transit": _list.duplicate(true)}


## {} (an older save, or a new game) means nothing is on its way.
## JSON gives numbers back as floats; a recipe that no longer exists is dropped.
func from_dict(d: Dictionary) -> void:
	_list.clear()
	for s: Dictionary in d.get("in_transit", []):
		if not data()["recipes"].has(s.get("recipe", "")):
			continue
		_list.append({"id": int(s["id"]), "recipe": s["recipe"], "batches": int(s["batches"]),
				"done": int(s["done"]), "doomed": bool(s["doomed"]),
				"runs": (s["runs"] as Array).map(func(n: Variant) -> int: return int(n))})


func _refusal(cargo: Dictionary) -> String:
	var needs := Buildings.requirement({"return_launcher": 1})
	if needs != "":
		return needs
	var found := _match(cargo)
	if found.is_empty():
		return "Not a payload Earth can use"
	var recipe: Dictionary = data()["recipes"][found["recipe"]]
	if recipe.has("requires_flag") and not StoryDirector.flag(recipe["requires_flag"]):
		return recipe["locked"]
	if recipe.get("once", false):
		if recipe["items"].keys().all(func(item: String) -> bool: return StoryDirector.flag(item)):
			return "Already received"
		if _list.any(func(s: Dictionary) -> bool: return s["recipe"] == found["recipe"]):
			return "Already on its way"
	if found["batches"] > (1 if recipe.get("once", false) else int(data()["big_batches"])):
		return "Too big for the canister"
	if found["batches"] > int(data()["big_batches" if Buildings.unlocked("big_canisters") else "batches"]):
		return "Needs bigger canisters (Return Launcher tier 2)"
	if GameState.propellant < int(data()["propellant"]):
		return "Needs %d propellant" % int(data()["propellant"])
	return "" if Economy.can_afford(cargo) else "Not enough resources"


func _total(s: Dictionary) -> int:
	return int(s["runs"][0]) + int(s["runs"][1]) + int(s["runs"][2])


func _times(amounts: Dictionary, n: int) -> Dictionary:
	var out := {}
	for key: String in amounts:
		out[key] = int(amounts[key]) * n
	return out


## {recipe, batches} whose cost times `batches` is exactly `payload`, or {}.
func _match(payload: Dictionary) -> Dictionary:
	for id: String in data()["recipes"]:
		var cost: Dictionary = data()["recipes"][id]["cost"]
		var first: String = cost.keys()[0]
		var batches := int(payload.get(first, 0)) / int(cost[first])
		var want := _times(cost, batches)
		if batches > 0 and payload.size() == want.size() \
				and want.keys().all(func(r: String) -> bool: return int(payload.get(r, -1)) == want[r]):
			return {"recipe": id, "batches": batches}
	return {}
