extends Node
## What the player takes on the next run or dig (CB-002 §3). See docs/CONTRACTS.md §11.
## Owner: A. Tables: data/chassis.json, data/modules.json, data/consumables.json.

signal changed

const FREE_CHASSIS := "scrap_bot"

var chassis := FREE_CHASSIS
var modules: Array[String] = []
## consumable id -> count carried (deep digs).
var consumables := {}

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


## Total price of the current loadout as a cost Dictionary (see Economy).
func cost() -> Dictionary:
	var total := {}
	_add_cost(total, table("chassis").get(chassis, {}).get("cost", {}), 1)
	for m in modules:
		_add_cost(total, table("modules").get(m, {}).get("cost", {}), 1)
	for c: String in consumables:
		_add_cost(total, table("consumables").get(c, {}).get("cost", {}), int(consumables[c]))
	return total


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


## Pays for the loadout. False (nothing taken) if the player cannot afford it.
func buy() -> bool:
	return Economy.spend(cost())


## Call when the craft is destroyed or runs out of battery: paid modules and
## consumables are gone, and so is the chassis unless it is the free one.
func on_craft_lost() -> void:
	modules.clear()
	consumables.clear()
	chassis = FREE_CHASSIS
	changed.emit()


func to_dict() -> Dictionary:
	return {"chassis": chassis, "modules": modules.duplicate(), "consumables": consumables.duplicate()}


func from_dict(d: Dictionary) -> void:
	chassis = str(d.get("chassis", FREE_CHASSIS))
	modules.assign(d.get("modules", []))
	consumables = (d.get("consumables", {}) as Dictionary).duplicate()
	changed.emit()


func _add_cost(total: Dictionary, add: Dictionary, times: int) -> void:
	for r: String in add:
		total[r] = int(total.get(r, 0)) + int(add[r]) * times
