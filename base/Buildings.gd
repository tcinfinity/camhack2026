extends Node
## Base buildings (CB-003 §1): what is built, what is under construction and what
## each tier needs. Owner: WS-1. Data: data/buildings.json. Built tiers live in
## GameState.buildings and construction in GameState.story, so both are saved.
##
## Data, by building id: {"name", "about", "start_tier", "tiers": [1, 2, 3]}.
## A tier:
##   cost       {resource: n}; Economy resources and "echo_shards"
##   unlocks    text for the card
##   unlock_ids weapons, modules… this tier opens (unlocked())
##   requires   {building: built tier}
##   flag, flag_text   a story or Earth-shipment gate (a StoryDirector flag)
##   plots      (Command Hab) how many other buildings may stand

## Construction started (`tier` is still the old one) or finished.
signal building_changed(id: String, tier: int)

const HAB := "command_hab"
const PATH := "res://data/buildings.json"
const PENDING := "building_pending"    # GameState.story: id -> {tier, runs_left}
const FINISHED := "buildings_finished" # GameState.story: ids Houston has not announced

## The table, loaded on first use. Tests assign their own; {} reloads.
var data: Dictionary = {}:
	get:
		if data.is_empty():
			data = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		return data


func ids() -> Array:
	return data.keys()


func info(id: String) -> Dictionary:
	return data.get(id, {})


## Built tier of a building; 0 = empty plot.
func tier(id: String) -> int:
	return int(GameState.buildings.get(id, info(id).get("start_tier", 0)))


## {"ok": bool, "reason": the first thing in the way, "" if nothing is}.
func can_build(id: String) -> Dictionary:
	var reason := _refusal(id)
	return {"ok": reason == "", "reason": reason}


## Pays for the next tier and starts it; does nothing if can_build() says no.
## Demo mode builds at once.
func build(id: String) -> void:
	if not can_build(id)["ok"]:
		return
	var next := tier(id) + 1
	var cost: Dictionary = info(id)["tiers"][next - 1].get("cost", {}).duplicate()
	var shards := int(cost.get("echo_shards", 0))
	cost.erase("echo_shards")
	if not Economy.spend(cost):
		return
	GameState.echo_shards -= shards
	var runs: int = Tuning.pick(Tuning.BUILD_COMPLETES_AFTER_RUNS, 0)
	if runs <= 0:
		_finish(id, next)
		return
	var queue: Dictionary = GameState.story.get(PENDING, {})
	queue[id] = {"tier": next, "runs_left": runs}
	GameState.story[PENDING] = queue
	building_changed.emit(id, tier(id))


## Builds under construction (scaffolds): [{id, tier, runs_left}].
func pending() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var queue: Dictionary = GameState.story.get(PENDING, {})
	for id: String in queue:
		out.append({"id": id, "tier": int(queue[id]["tier"]), "runs_left": int(queue[id]["runs_left"])})
	return out


## Call after each run or dig.
func complete_pending() -> void:
	var queue: Dictionary = GameState.story.get(PENDING, {})
	for job in pending():
		if job["runs_left"] > 1:
			queue[job["id"]]["runs_left"] = job["runs_left"] - 1
		else:
			queue.erase(job["id"])
			_finish(job["id"], job["tier"])


## Buildings finished since the last call, for the hub's Houston line.
func take_finished() -> Array:
	var done: Array = GameState.story.get(FINISHED, [])
	GameState.story.erase(FINISHED)
	return done


## "" when every {building: tier} is built, else "Needs Armoury tier 1 and …".
func requirement(requires: Dictionary) -> String:
	var missing: PackedStringArray = []
	for id: String in requires:
		if tier(id) < int(requires[id]):
			missing.append("%s tier %d" % [info(id).get("name", id), int(requires[id])])
	return "" if missing.is_empty() else "Needs " + " and ".join(missing)


## True if a built tier of any building opens `unlock_id` (e.g. "rover_cannon").
func unlocked(unlock_id: String) -> bool:
	for id: String in data:
		for i in tier(id):
			if unlock_id in data[id]["tiers"][i].get("unlock_ids", []):
				return true
	return false


## The chassis and modules that need building `id`: [{name, locked}], where
## locked is the exact requirement, "" once it is met (CB-003 §1.2).
func upgrades(id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for table: String in ["chassis", "modules"]:
		for entry: Dictionary in Loadout.table(table).values():
			if entry.get("requires", {}).has(id):
				out.append({"name": entry["name"], "locked": requirement(entry["requires"])})
	return out


func _finish(id: String, built: int) -> void:
	GameState.buildings[id] = built
	var done: Array = GameState.story.get(FINISHED, [])
	done.append(id)
	GameState.story[FINISHED] = done
	building_changed.emit(id, built)
	StoryDirector.on_event("building_built")


func _refusal(id: String) -> String:
	if not data.has(id):
		return "Unknown building"
	if GameState.story.get(PENDING, {}).has(id):
		return "Under construction"
	var tiers: Array = data[id]["tiers"]
	if tier(id) >= tiers.size():
		return "Fully built"
	var spec: Dictionary = tiers[tier(id)]
	var needs := requirement(spec.get("requires", {}))
	if needs != "":
		return needs
	if spec.has("flag") and not StoryDirector.flag(spec["flag"]):
		return "Needs " + str(spec.get("flag_text", spec["flag"]))
	if tier(id) == 0 and id != HAB and _plots_used() >= _plots():
		return "No free plot: upgrade the Command Hab"
	var cost: Dictionary = spec.get("cost", {}).duplicate()
	var shards := int(cost.get("echo_shards", 0))
	cost.erase("echo_shards")
	if shards > GameState.echo_shards or not Economy.can_afford(cost):
		return "Not enough resources"
	return ""


## How many buildings besides the hab may stand: unlimited without a hab.
func _plots() -> int:
	if not data.has(HAB) or tier(HAB) == 0:
		return data.size()
	return int(data[HAB]["tiers"][tier(HAB) - 1].get("plots", data.size()))


func _plots_used() -> int:
	var used := 0
	for id: String in data:
		if id != HAB and (tier(id) > 0 or GameState.story.get(PENDING, {}).has(id)):
			used += 1
	return used
