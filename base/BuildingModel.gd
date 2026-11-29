class_name BuildingModel
extends RefCounted
## Base buildings (CB-003 §1.2–1.3): what is built, what is under construction
## and what each tier needs. Pure: the data (data/buildings.json), the stores it
## spends from and the build time are handed in. Owner: WS-1.
##
## Data, by building id: {"name", "start_tier", "tiers": [tier 1, 2, 3]}. A tier:
##   cost       {resource: n}
##   unlocks    text for the card
##   unlock_ids weapons, modules… this tier opens (unlocked())
##   requires   {building: built tier}
##   flag, flag_text   a story or shipment gate, asked of flag_check
##   plots      (Command Hab) how many other buildings may stand

## Construction started (`tier` is still the old one) or finished.
signal building_changed(id: String, tier: int)

const HAB := "command_hab"

## (flag: String) -> bool, for story and Earth-shipment gates.
var flag_check := func(_flag: String) -> bool: return false

var _data: Dictionary
var _stores: Object  # Economy, or anything with can_afford(cost) and spend(cost)
var _runs: int       # runs or digs a build takes; 0 = instant
var _tiers := {}     # id -> built tier
var _pending := {}   # id -> {tier, runs_left}


func _init(data: Dictionary, stores: Object, runs_to_complete: int) -> void:
	_data = data
	_stores = stores
	_runs = runs_to_complete


func tier(id: String) -> int:
	return int(_tiers.get(id, _data.get(id, {}).get("start_tier", 0)))


## {"ok": bool, "reason": the first thing in the way, "" if nothing is}.
func can_build(id: String) -> Dictionary:
	var reason := _refusal(id)
	return {"ok": reason == "", "reason": reason}


## "" when every {building: tier} is built, else "Needs Armoury tier 1 and …".
func requirement(requires: Dictionary) -> String:
	var missing: PackedStringArray = []
	for id: String in requires:
		if tier(id) < int(requires[id]):
			missing.append("%s tier %d" % [_data.get(id, {}).get("name", id), int(requires[id])])
	return "" if missing.is_empty() else "Needs " + " and ".join(missing)


## True if a built tier of any building opens `unlock_id`.
func unlocked(unlock_id: String) -> bool:
	for id: String in _data:
		for i in tier(id):
			if unlock_id in _data[id]["tiers"][i].get("unlock_ids", []):
				return true
	return false


## Pays for the next tier and starts it. False (nothing taken) if it cannot.
func build(id: String) -> bool:
	if not can_build(id)["ok"]:
		return false
	var next := tier(id) + 1
	if not _stores.spend(_data[id]["tiers"][next - 1].get("cost", {})):
		return false
	if _runs <= 0:
		_finish(id, next)
	else:
		_pending[id] = {"tier": next, "runs_left": _runs}
		building_changed.emit(id, tier(id))
	return true


## Under construction: id -> {tier, runs_left}.
func pending() -> Dictionary:
	return _pending.duplicate(true)


## Call after each run or dig. Returns the ids that finished, for Houston.
func complete_pending() -> Array[String]:
	var done: Array[String] = []
	for id: String in _pending.keys():
		_pending[id]["runs_left"] -= 1
		if _pending[id]["runs_left"] <= 0:
			var built: int = _pending[id]["tier"]
			_pending.erase(id)
			_finish(id, built)
			done.append(id)
	return done


## {"tiers": built, "pending": under construction}, for the save.
func to_dict() -> Dictionary:
	return {"tiers": _tiers.duplicate(), "pending": _pending.duplicate(true)}


## {} is a new game. JSON gives numbers back as floats.
func from_dict(d: Dictionary) -> void:
	_tiers = {}
	_pending = {}
	for id: String in d.get("tiers", {}):
		_tiers[id] = int(d["tiers"][id])
	for id: String in d.get("pending", {}):
		var p: Dictionary = d["pending"][id]
		_pending[id] = {"tier": int(p["tier"]), "runs_left": int(p["runs_left"])}


func _refusal(id: String) -> String:
	if not _data.has(id):
		return "Unknown building"
	if _pending.has(id):
		return "Under construction"
	var tiers: Array = _data[id]["tiers"]
	if tier(id) >= tiers.size():
		return "Fully built"
	var spec: Dictionary = tiers[tier(id)]
	var needs := requirement(spec.get("requires", {}))
	if needs != "":
		return needs
	if spec.has("flag") and not flag_check.call(spec["flag"]):
		return "Needs " + str(spec.get("flag_text", spec["flag"]))
	if tier(id) == 0 and id != HAB and _plots_used() >= _plots():
		return "No free plot: upgrade the Command Hab"
	if not _stores.can_afford(spec.get("cost", {})):
		return "Not enough resources"
	return ""


## How many buildings besides the hab may stand: unlimited without a hab.
func _plots() -> int:
	if not _data.has(HAB) or tier(HAB) == 0:
		return _data.size()
	return int(_data[HAB]["tiers"][tier(HAB) - 1].get("plots", _data.size()))


func _plots_used() -> int:
	var used := 0
	for id: String in _data:
		if id != HAB and (tier(id) > 0 or _pending.has(id)):
			used += 1
	return used


func _finish(id: String, built: int) -> void:
	_tiers[id] = built
	building_changed.emit(id, built)
