class_name BossDef
extends Resource
## One boss fight (CB-003 §6.2), filled from data/bosses.json. Owner: WS-7.

@export var id := ""
@export var arena_chunk := ""          # key in bosses.json "chunks"
@export var phases: Array[Dictionary] = []
@export var patterns: Array[Dictionary] = []
@export var weak_point_cadence := 0.0  # seconds between windows, at least
var name := ""
var site := ""
var hp := 1.0
var delay := 0.0             # one-way delay in the arena
var ahead_m := 0.0           # metres ahead of the rover
var radius := 1.0
var armour_mult := 0.25
var weak_width := 1.0        # seconds the core stays open
var react_s := 0.0           # reaction time the window allows for
var slide_s := 0.0           # seconds a copy takes to change lane
var mark := {}               # the Solkin mark: trust_full, late_s, early_s, chance_*
var recommended: Array = []  # {item, building, tier} or {item, trust}


static func from_dict(boss_id: String, data: Dictionary) -> BossDef:
	var def := BossDef.new()
	def.id = boss_id
	for key: String in data:
		if key not in def:
			push_warning("bosses.json: unknown key '%s' on %s" % [key, boss_id])
		elif key == "phases" or key == "patterns":
			(def.get(key) as Array).assign(data[key])
		else:
			def.set(key, data[key])
	return def
