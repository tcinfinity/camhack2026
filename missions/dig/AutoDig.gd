class_name AutoDig
## Background and automated digs (CB-005 §6.4, CONTRACTS §15). An uploaded program is
## left at a site; when the next mission ends the trip is simulated on DigState with
## the same hazards, and what the rover banked is paid into Economy. With the
## `auto_dig` unlock it repeats after every mission at Tuning.AUTODIG_YIELD_MULT,
## until stopped, lost or a trip brings nothing home. Owner: C.
##
## Saved in GameState.sites[id]["auto"] (and the dug site in ["dig"]); unread reports
## in GameState.story["dig_reports"].
##
## A report: {site_id, res: {resource: units paid}, lost, reason, running, trips}.

## Loaded when a trip runs: Main names this class, and naming the dig model here
## leaks the whole game at exit (a script reference cycle).
const DIG_SITE := "res://missions/dig/DigSite.gd"
const DIG_STATE := "res://missions/dig/DigState.gd"
const LAYER_GATE := "res://missions/dig/LayerGate.gd"
const INTERPRETER := "res://blocks/Interpreter.gd"
const Sieve := preload("res://data/Sieve.gd")
const REPORTS := "dig_reports"
const MAX_STEPS := 3000  # program steps in one trip: ends one that never would
const DT := 0.25


## Leaves `program` running at the site. The rover sent is the loadout's as it is now.
static func start(program: Array, site_id: String) -> void:
	if program.is_empty() or not GameState.sites.has(site_id):
		return
	var stats := Loadout.stats()
	GameState.sites[site_id]["auto"] = {
		"running": true, "repeating": Buildings.unlocked("auto_dig"), "trips": 0, "last": {}, "lost": false,
		"program": program.duplicate(true),
		"rig": {"cargo_max": int(stats.get("cargo", 8)), "hull": int(stats.get("hull", 2)),
			"battery": float(stats.get("battery", Tuning.DIG_BATTERY_UNITS)) / Tuning.DIG_BATTERY_UNITS,
			"drill_tier": 2 if Buildings.unlocked("drill_mk2") else 1},
		# Started from the dig itself: that dig ending is not "the next mission".
		"skip": RunState.active and RunState.kind == "dig",
	}


static func stop(site_id: String) -> void:
	var auto := _auto(site_id)
	if not auto.is_empty():
		auto["running"] = false


static func status(site_id: String) -> Dictionary:
	var auto := _auto(site_id)
	return {"running": auto.get("running", false), "repeating": auto.get("repeating", false),
		"trips": int(auto.get("trips", 0)), "last": auto.get("last", {}).duplicate(), "lost": auto.get("lost", false)}


## A mission has ended: one trip at every site with a dig running.
static func resolve_after_run() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for site_id: String in GameState.sites:
		var auto := _auto(site_id)
		if not auto.get("running", false):
			continue
		if auto.get("skip", false):
			auto["skip"] = false
			continue
		out.append(_trip(site_id, auto))
	if not out.is_empty():
		GameState.story[REPORTS] = GameState.story.get(REPORTS, []) + out
	return out


## The reports the hub has not shown yet; they are forgotten.
static func take_reports() -> Array:
	var reports: Array = GameState.story.get(REPORTS, [])
	GameState.story.erase(REPORTS)
	return reports


static func _auto(site_id: String) -> Dictionary:
	return GameState.sites.get(site_id, {}).get("auto", {})


static func _trip(site_id: String, auto: Dictionary) -> Dictionary:
	var opts: Dictionary = auto["rig"].duplicate()
	var gate: GDScript = load(LAYER_GATE)
	opts["can_enter"] = func(layer: int) -> Dictionary: return gate.can_enter(layer, site_id)
	var dig: RefCounted = load(DIG_STATE).new(load(DIG_SITE).level(site_id), opts)
	dig.from_save(GameState.sites[site_id].get("dig", {}))
	_run(dig, auto["program"])
	GameState.sites[site_id]["dig"] = dig.to_save()

	var gained := Sieve.earnings({"kind": "dig", "resources": dig.banked}, Buildings.tier("refinery"))
	var mult: float = Tuning.AUTODIG_YIELD_MULT if auto["repeating"] else 1.0
	var paid := {}
	for res: String in gained:
		var n := roundi(int(gained[res]) * mult)
		if n > 0:
			paid[res] = n
	Economy.earn(paid)

	auto["trips"] = int(auto["trips"]) + 1
	auto["last"] = paid
	auto["lost"] = dig.lost
	auto["running"] = auto["repeating"] and not dig.lost and not paid.is_empty()
	return {"site_id": site_id, "res": paid.duplicate(), "lost": dig.lost, "reason": dig.lost_reason,
		"running": auto["running"], "trips": auto["trips"]}


## One run of the program from the shaft. Below the radio shadow a rover the program
## leaves away from the shaft can never be called home: it is lost.
static func _run(dig: RefCounted, program: Array) -> void:
	var interp: RefCounted = load(INTERPRETER).new()
	interp.load_program(program, dig)
	for i in MAX_STEPS:
		if dig.lost or interp.state != "running":
			break
		interp.step()
		dig.advance(DT)
		while dig.busy() and not dig.lost:
			dig.advance(DT)
	if not dig.lost and dig.in_shadow() and not dig.at_shaft():
		dig.lost = true
		dig.lost_reason = "stranded"
