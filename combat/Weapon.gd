class_name Weapon
extends Resource
## One weapon (CB-003 §4.2). Owner: WS-2.

@export var id := ""
@export var source := ""  # building or shipment that unlocks it
@export_enum("link", "relay", "earth", "tachyon", "none") var delay_mode := "link"
@export var flight_time := 0.0
@export var damage := 0.0
@export var aoe := 0.0
@export var reload := 0.0
@export var heat := 0.0
@export var ammo := 0
@export var charges := 0
