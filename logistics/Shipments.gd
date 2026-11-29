extends Node
## Shipments to and from Earth (CB-003 §3). STUB. Owner: WS-6.
## Data: data/earth_recipes.json.

signal shipment_arrived(items: Dictionary)


## Launches a payload (resource id -> amount) to Earth.
@warning_ignore("unused_parameter")
func send(payload: Dictionary) -> void:
	pass


func in_transit() -> Array[Dictionary]:
	return []


## Call once per run: shipments move on, and arrivals emit shipment_arrived.
func advance() -> void:
	pass
