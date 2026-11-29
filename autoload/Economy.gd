extends Node
## Resources the player owns and spends (CB-002 §3). See docs/CONTRACTS.md §11.
## Owner: A. Amounts and costs are Dictionaries of resource id -> int.

signal changed

## Commonest first. Ice is water; the other five are the mineral ladder, each
## found further from the first site (data/yields.json).
const RESOURCES: Array[String] = ["iron", "ice", "lumenite", "vantrium", "areite", "solite"]
const NAMES := {"iron": "Iron", "ice": "Ice", "lumenite": "Lumenite", "vantrium": "Vantrium",
		"areite": "Areite", "solite": "Solite"}

var _stock := {"iron": 0, "ice": 0, "lumenite": 0, "vantrium": 0, "areite": 0, "solite": 0}


func amount(resource: String) -> int:
	return int(_stock.get(resource, 0))


## A copy of the whole inventory.
func inventory() -> Dictionary:
	return _stock.duplicate()


func can_afford(cost: Dictionary) -> bool:
	for r: String in cost:
		if amount(r) < int(cost[r]):
			return false
	return true


## Takes `cost` if the player can afford all of it. Returns false and changes nothing otherwise.
func spend(cost: Dictionary) -> bool:
	if not can_afford(cost):
		return false
	for r: String in cost:
		_stock[r] = amount(r) - int(cost[r])
		GameState.story["spent"] = spent() + int(cost[r])
	changed.emit()
	return true


## Units of any resource ever spent in this game (saved with the story flags).
func spent() -> int:
	return int(GameState.story.get("spent", 0))


## Adds `amounts`. Unknown resource ids and negative amounts are ignored.
func earn(amounts: Dictionary) -> void:
	for r: String in amounts:
		if r in RESOURCES and int(amounts[r]) > 0:
			_stock[r] = amount(r) + int(amounts[r])
	changed.emit()


func reset() -> void:
	for r in RESOURCES:
		_stock[r] = 0
	changed.emit()


func to_dict() -> Dictionary:
	return _stock.duplicate()


func from_dict(d: Dictionary) -> void:
	for r in RESOURCES:
		_stock[r] = maxi(int(d.get(r, 0)), 0)
	_stock["areite"] += maxi(int(d.get("rare", 0)), 0)  # saves from before the ladder
	changed.emit()
