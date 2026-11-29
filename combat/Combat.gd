extends Node
## Weapons with delay profiles (CB-003 §4). STUB: nothing fires. Owner: WS-2.
## Data: data/weapons.json.


## Sends {"type": "fire", "weapon", "lane", "t_target"} through Link.send with the
## weapon's delay_mode. Returns the command id, or -1 if nothing was sent.
@warning_ignore("unused_parameter")
func fire(weapon_id: String, target: Vector3) -> int:
	return -1


## Where and when a shot sent now lands: {"pos": Vector3, "eta": seconds}.
@warning_ignore("unused_parameter")
func target_marker(weapon_id: String, target: Vector3) -> Dictionary:
	return {"pos": target, "eta": 0.0}
