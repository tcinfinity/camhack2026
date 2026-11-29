class_name BossDef
extends Resource
## One boss fight (CB-003 §6.2). Owner: WS-7.

@export var id := ""
@export var arena_chunk := ""
@export var phases: Array[Dictionary] = []
@export var patterns: Array[Dictionary] = []
@export var weak_point_cadence := 0.0  # seconds between windows
