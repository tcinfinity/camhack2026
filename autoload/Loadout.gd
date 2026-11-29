extends Node
## What the player takes on the next run or dig (CB-002 §3). See docs/CONTRACTS.md §11.
## Owner: A. Tables: data/chassis.json, data/modules.json, data/consumables.json.

signal changed

const FREE_CHASSIS := "scrap_bot"

var chassis := FREE_CHASSIS
var modules: Array[String] = []
## consumable id -> count carried (deep digs).
var consumables := {}

## Paid for and not lost (CB-002 §3: only a destroyed craft is lost), whether or
## not it is fitted now. Kept apart from the selection: from_dict() never empties it.
var _owned_chassis: Array[String] = []
var _owned_modules: Array[String] = []
var _owned_consumables := {}  # id -> count
var _tables := {}


func table(table_name: String) -> Dictionary:
	if not _tables.has(table_name):
		var text := FileAccess.get_file_as_string("res://data/%s.json" % table_name)
		var parsed: Variant = JSON.parse_string(text) if text != "" else null
		_tables[table_name] = parsed if parsed is Dictionary else {}
	return _tables[table_name]


func set_chassis(id: String) -> void:
	if table("chassis").has(id):
		chassis = id
		changed.emit()


func toggle_module(id: String) -> void:
	if not table("modules").has(id):
		return
	if id in modules:
		modules.erase(id)
	else:
		modules.append(id)
	changed.emit()


func set_consumable(id: String, count: int) -> void:
	if not table("consumables").has(id):
		return
	if count <= 0:
		consumables.erase(id)
	else:
		consumables[id] = count
	changed.emit()


## The fitted modules that are weapons, in data/weapons.json's ids.
func fitted_weapons() -> Array[String]:
	var out: Array[String] = []
	for m in modules:
		if table("modules").get(m, {}).get("weapon", false):
			out.append(m)
	return out


## What launching the current loadout still costs, as a cost Dictionary (see
## Economy). Anything already owned is free.
func cost() -> Dictionary:
	var total := {}
	if chassis not in _owned_chassis:
		_add_cost(total, table("chassis").get(chassis, {}).get("cost", {}), 1)
	for m in modules:
		if m not in _owned_modules:
			_add_cost(total, table("modules").get(m, {}).get("cost", {}), 1)
	for c: String in consumables:
		var short := int(consumables[c]) - int(_owned_consumables.get(c, 0))
		if short > 0:
			_add_cost(total, table("consumables").get(c, {}).get("cost", {}), short)
	return total


## True for a chassis or module already paid for and not lost (the free chassis always).
func owns(id: String) -> bool:
	return id == FREE_CHASSIS or id in _owned_chassis or id in _owned_modules


## The craft's numbers after modules: hull, cargo, battery, speed_steps, camera_tier, …
func stats() -> Dictionary:
	var s: Dictionary = table("chassis").get(chassis, {}).get("stats", {}).duplicate()
	for m in modules:
		var add: Dictionary = table("modules").get(m, {}).get("stats", {})
		for key: String in add:
			if key == "camera_tier":
				s[key] = maxi(int(s.get(key, 1)), int(add[key]))
			else:
				s[key] = s.get(key, 0) + add[key]
	return s


## Pays for what is not yet owned. False (nothing taken) if the player cannot
## afford it.
func buy() -> bool:
	if not Economy.spend(cost()):
		return false
	if chassis != FREE_CHASSIS and chassis not in _owned_chassis:
		_owned_chassis.append(chassis)
	for m in modules:
		if m not in _owned_modules:
			_owned_modules.append(m)
	for c: String in consumables:
		_owned_consumables[c] = maxi(int(consumables[c]), int(_owned_consumables.get(c, 0)))
	return true


## Call when the craft is destroyed or runs out of battery: its chassis (unless
## free), fitted modules and carried consumables are gone. What stayed at base
## is still owned.
func on_craft_lost() -> void:
	_owned_chassis.erase(chassis)
	for m in modules:
		_owned_modules.erase(m)
	use_up(consumables.duplicate())
	modules.clear()
	consumables.clear()
	chassis = FREE_CHASSIS
	changed.emit()


## Consumables spent on a dig the craft survived: id -> count used.
func use_up(used: Dictionary) -> void:
	for c: String in used:
		var n := int(used[c])
		if n <= 0:
			continue
		_drop(_owned_consumables, c, n)
		_drop(consumables, c, n)
	changed.emit()


## What is owned, for the save. from_dict()/to_dict() are the selection only.
func garage_dict() -> Dictionary:
	return {"chassis": _owned_chassis.duplicate(), "modules": _owned_modules.duplicate(),
			"consumables": _owned_consumables.duplicate()}


## {} empties the garage (a new game).
func restore_garage(d: Dictionary) -> void:
	_owned_chassis.assign(d.get("chassis", []))
	_owned_modules.assign(d.get("modules", []))
	_owned_consumables = _counts(d.get("consumables", {}))
	changed.emit()


func to_dict() -> Dictionary:
	return {"chassis": chassis, "modules": modules.duplicate(), "consumables": consumables.duplicate()}


func from_dict(d: Dictionary) -> void:
	# A save may name things the tables no longer have.
	chassis = str(d.get("chassis", FREE_CHASSIS))
	if not table("chassis").has(chassis):
		chassis = FREE_CHASSIS
	modules.assign(d.get("modules", []).filter(func(id: String) -> bool: return table("modules").has(id)))
	consumables = _counts(d.get("consumables", {}))
	for id: String in consumables.keys():
		if not table("consumables").has(id):
			consumables.erase(id)
	changed.emit()


func _add_cost(total: Dictionary, add: Dictionary, times: int) -> void:
	for r: String in add:
		total[r] = int(total.get(r, 0)) + int(add[r]) * times


func _drop(counts: Dictionary, id: String, n: int) -> void:
	var left := int(counts.get(id, 0)) - n
	if left > 0:
		counts[id] = left
	else:
		counts.erase(id)


## Counts as ints: JSON gives them back as floats.
func _counts(d: Dictionary) -> Dictionary:
	var out := {}
	for id: String in d:
		out[id] = int(d[id])
	return out
