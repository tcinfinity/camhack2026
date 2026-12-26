class_name RunCargo
extends Node3D
## Prospecting cargo on the road (CB-002 §2.2): rich soil patches, uplink pads
## and the extraction pad.
##
## Like RunCourse there are two sides:
## - Mars: collide() scoops under the TRUE rover and banks at pads, through
##   RunState. Scooping and banking follow RunState the moment they happen.
## - Earth: update_view() runs on the DISPLAYED telemetry: it launches the
##   pad's rocket, says what happened and brackets the pads.
##
## CB-005: the ground is richer further out (richness_at): each scooped unit is
## worth more and takes the same space, so a deep hold is worth more to lose.
##
## A pad sits in lane RUN_PAD_LANE: driving over it banks by itself, and a
## rover that has had BANK (bank_armed) banks there from any lane.

## Rockets launched from pads (banking on return is not counted).
var pad_banks := 0

const BANKED_SFX := "uplink"   # success, unlike the upload buzz it used to share

var _level: RunLevel
var _patches: Array[Dictionary] = []   # {lane, at, length, view, glints}
## {at, view, track, banked (amount sent from Mars, -1 until passed), seen}
var _pads: Array[Dictionary] = []
var _flights: Array[BankRocket] = []
var _extraction: Node3D
var _extraction_track := -1
var _scoop_fraction := 0.0
var _was_full := false
var _clock := 0.0


func build(level: RunLevel) -> void:
	_level = level
	add_chunk({"patches": level.patches, "pads": level.pads})


## The road grew (endless runs).
func add_chunk(chunk: Dictionary) -> void:
	for p: Dictionary in chunk.get("patches", []):
		var patch := {"lane": int(p["lane"]), "at": float(p["at"]), "length": float(p["length"])}
		var view := RunCargoArt.patch(_level, patch["lane"], patch["at"], patch["length"])
		add_child(view)
		patch["view"] = view
		_patches.append(patch)
	for at: float in chunk.get("pads", []):
		var view := _place(RunCargoArt.pad(), at)
		var rocket := BankRocket.new()
		var x := RunCargoArt.ROCKET_X
		var stand: float = at + RunCargoArt.ROCKET_AHEAD_M   # in view when it lights
		rocket.position = Vector3(x, RunTerrain.height(_level, x, stand) - _level.height_at(at) + 0.05,
			-RunCargoArt.ROCKET_AHEAD_M)
		view.add_child(rocket)
		_pads.append({"at": at, "view": view, "rocket": rocket, "track": -1, "banked": -1,
			"seen": false})


## What one scooped unit is worth `metres` into the run (Tuning.RUN_RICHNESS).
static func richness_at(metres: float) -> int:
	var mult := 1
	if not GameState.demo_mode:
		for step: Array in Tuning.RUN_RICHNESS:
			if metres >= step[0]:
				mult = step[1]
	return mult


## The ground's richness plus what clean driving adds (not in --demo or on an
## authored road).
func worth(metres: float, streak: int) -> int:
	var clean := 0 if GameState.demo_mode or not _level.is_endless else RunDifficulty.streak_bonus(streak)
	return richness_at(metres) + clean


## Mars side: the TRUE rover moved from distance `from` to rover.distance.
func collide(rover: RunRover, from: float) -> void:
	if not RunState.active or rover.dead() or rover.distance <= from:
		return
	_scoop(rover, from)
	for pad in _pads:
		if pad["banked"] >= 0 or pad["at"] <= from or pad["at"] > rover.distance:
			continue
		pad["banked"] = 0
		if rover.bank_armed or rover.occupied_lane() == Tuning.RUN_PAD_LANE:
			rover.bank_armed = false
			pad["banked"] = RunState.bank()
			if pad["banked"] > 0:
				pad_banks += 1


## Earth side, once per frame, from the displayed telemetry.
func update_view(delta: float, shown: Dictionary) -> void:
	_clock += delta
	var d := float(shown.get("distance", 0.0))
	for patch in _patches:
		if patch["at"] - d < Tuning.RUN_TRACK_RANGE_M:
			RunCargoArt.glint(patch["view"], _clock)
	for pad in _pads:
		var ahead: float = pad["at"] - d
		if ahead < 0.0:
			if not pad["seen"]:
				pad["seen"] = true
				_untrack(pad)
				_report_pad(pad, shown)
		elif ahead <= Tuning.RUN_TRACK_RANGE_M and pad["track"] < 0 and not pad["seen"]:
			pad["track"] = HUD.track(pad["view"], "pickup",
				"UPLINK PAD · LANE %d" % (Tuning.RUN_PAD_LANE + 1),
				{"size": RunCargoArt.PAD_SIZE, "edge_arrow": false})
	_update_full(shown)
	_update_extraction(shown)
	_update_flights(delta)


## The drawn patch or pad ("patch" | "pad") next beyond `d`; null if none.
func view_ahead(kind: String, d: float) -> Node3D:
	for entry: Dictionary in _patches if kind == "patch" else _pads:
		if entry["at"] > d:
			if kind == "pad":
				return entry["view"]
			# the patch's mesh is laid along the road: ring its middle
			var middle := Node3D.new()
			var at: float = entry["at"] + entry["length"] * 0.5
			middle.position = Vector3(RunRover.lane_x(entry["lane"]), _level.height_at(at), -at)
			entry["view"].add_child(middle)
			return middle
	return null


## Frees what the displayed rover has left behind.
func prune(before: float) -> void:
	while not _patches.is_empty() and _patches[0]["at"] + _patches[0]["length"] < before:
		_patches.pop_front()["view"].queue_free()
	while not _pads.is_empty() and _pads[0]["at"] < before:
		var pad: Dictionary = _pads.pop_front()
		_untrack(pad)
		pad["view"].queue_free()


func _exit_tree() -> void:
	for pad in _pads:
		_untrack(pad)
	if _extraction_track >= 0:
		HUD.untrack(_extraction_track)
		_extraction_track = -1


func _scoop(rover: RunRover, from: float) -> void:
	if rover.airborne():
		return
	var lane := rover.occupied_lane()
	var rich := 0.0
	for patch in _patches:
		if patch["lane"] == lane:
			rich += maxf(minf(rover.distance, patch["at"] + patch["length"])
				- maxf(from, patch["at"]), 0.0)
	_scoop_fraction += (rover.distance - from) * Tuning.RUN_SCOOP_PER_M \
		+ rich * Tuning.RUN_SCOOP_RICH_PER_M
	var whole := int(_scoop_fraction)
	if whole > 0:
		_scoop_fraction -= whole   # what does not fit stays on the ground
		RunState.scoop(whole, worth(rover.distance, rover.streak))


## Earth sees the rover cross a pad.
func _report_pad(pad: Dictionary, shown: Dictionary) -> void:
	if pad["banked"] > 0:
		_launch_rocket(pad)
		HUD.notify("CANISTER LAUNCHED", "pickup", 3.0, "%d regolith safe in orbit" % pad["banked"])
		Audio.sfx(BANKED_SFX)
	elif int(shown.get("unbanked", 0)) > 0:
		HUD.notify("UPLINK PAD MISSED", "hazard", 3.0, "cargo still on board")


func _update_full(shown: Dictionary) -> void:
	var full := shown.has("load") and int(shown["load"]) >= RunState.cargo_max \
		and RunState.cargo_max > 0
	if full and not _was_full:
		HUD.notify("HOLD FULL", "info", 3.0, "bank at an uplink pad")
	_was_full = full


func _update_extraction(shown: Dictionary) -> void:
	var at := int(shown.get("return_at", -1))
	if at < 0 or _extraction != null:
		return
	_extraction = _place(RunCargoArt.extraction(), at)
	_extraction_track = HUD.track(_extraction, "pickup", "EXTRACTION",
		{"size": RunCargoArt.PAD_SIZE})
	HUD.notify("RETURNING", "info", 3.0, "extraction in %d m · saves %d%% of the hold"
		% [maxi(at - int(shown["distance"]), 0), roundi(Tuning.RUN_RETURN_SALVAGE_SHARE * 100.0)])


## The rocket waiting at (or gone from) pad `i` (tests and captures).
func pad_rocket(i: int) -> BankRocket:
	return _pads[i]["rocket"]


## It leaves its pad's node first: the pad is pruned while it is still flying.
func _launch_rocket(pad: Dictionary) -> void:
	var rocket: BankRocket = pad["rocket"]
	rocket.reparent(self)
	rocket.launch()
	_flights.append(rocket)


func _update_flights(delta: float) -> void:
	for i in range(_flights.size() - 1, -1, -1):
		if not _flights[i].step(delta):
			_flights[i].queue_free()
			_flights.remove_at(i)


func _place(node: Node3D, at: float) -> Node3D:
	node.position = Vector3(0.0, _level.height_at(at), -at)
	node.rotation.x = atan(_level.slope_at(at))
	add_child(node)
	return node


func _untrack(pad: Dictionary) -> void:
	if pad["track"] >= 0:
		HUD.untrack(pad["track"])
		pad["track"] = -1
