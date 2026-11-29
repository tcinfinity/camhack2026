class_name Damageable
extends Node
## Hit points for an enemy or boss (CB-003 §4). STUB: nothing damages it yet.
## Owner: WS-2.

signal damaged(amount: float)
signal defeated

@export var hp := 1.0
## Weak-point windows, as the owner of the target defines them.
var weak_windows: Array[Dictionary] = []
