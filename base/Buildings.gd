extends Node
## Base buildings (CB-003 §1). STUB: nothing can be built yet. Owner: WS-1.
## Data: data/buildings.json. Tiers live in GameState.buildings (saved).

signal building_changed(id: String, tier: int)


## Built tier of a building; 0 = empty plot.
func tier(id: String) -> int:
	return int(GameState.buildings.get(id, 0))


## {"ok": bool, "reason": String} for building or upgrading `id` now.
@warning_ignore("unused_parameter")
func can_build(id: String) -> Dictionary:
	return {"ok": false, "reason": "Not available yet"}


## Spends the cost and queues the build (BUILD_COMPLETES_AFTER_RUNS).
@warning_ignore("unused_parameter")
func build(id: String) -> void:
	pass


## Builds under construction (scaffolds).
func pending() -> Array[Dictionary]:
	return []


## Call after each run or dig.
func complete_pending() -> void:
	pass
