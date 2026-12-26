class_name RunGenerator
extends RefCounted
## Endless prospecting runs (CB-002 §2.2): draws chunks from the site's pools in
## levels/run_chunks.json, harder the further you go, with an uplink pad every
## BANK_PAD_EVERY_MIN_M .. MAX_M. Deterministic for a seed.
##
## Pool format: {"chunks": {id: {length, slope, hazards?, events?, patches?,
## pad?}}, "sites": {site_id: [tier 0 ids, tier 1 ids, tier 2 ids]}}.
## Offsets ("at") are metres from the chunk start; "patches" are rich soil
## {lane, at, length}; "pad" is the pad's offset. Keep road hazards at least
## RUN_CHUNK_EDGE_M from both ends so chunk joints stay fair.
##
## From run 2 (`difficulty` > 0, see RunDifficulty) the pool also draws from
## "unlocks" [{level, chunks}], chunks gain rocks and the tiers come sooner.
## Deep into any run the rocks and unlocks act as if the level were higher
## (level_here).
##
## Volcanic sites (VolcanicSite) use their own pool; its lava flows and ash
## clouds only appear from the levels in Tuning.RUN_DIFF_LAVA. Aimed asteroids
## never fall on the Polar Rim: its ice would hold back the speed order.
##
## The pools are written for three lanes. On a five-lane road (Tuning.RUN_LANES)
## each chunk is spread over all five (_widen).
##
## next_chunk() returns that chunk placed on the road: {id, start, length,
## slope, hazards, events, patches, pads} with absolute distances.

const POOLS := "res://levels/run_chunks.json"
const DEFAULT_SITE := "plains_of_dust"

static var _data := {}

var site_id: String
var distance := 0.0            # road generated so far
var height := 0.0              # road height at that point

var _rng := RandomNumberGenerator.new()
var _tiers: Array = []
var _last_pad := 0.0
var _pad_gap := 0.0
var _last_id := ""
var _pool := {}   # {chunks, ...}: the shared pools or the site's own
var difficulty := 0
var run_seed := 0
## Chunk ids to lay first, in order (--present's run: every lesson's hazard).
var script_ids: Array = []
var _extra := RandomNumberGenerator.new()   # added rocks: level 0 draws nothing
var _wide := RandomNumberGenerator.new()    # five lanes: which ones a row takes


func _init(site: String, seed_n: int, level_n := 0) -> void:
	run_seed = seed_n
	var data := pools()
	site_id = site if data.get("sites", {}).has(site) else DEFAULT_SITE
	_tiers = data.get("sites", {}).get(site_id, [])
	_pool = PolarSite.chunks() if site_id == "polar_rim" else data
	if VolcanicSite.uses(site):
		site_id = site
		_pool = VolcanicSite.chunks()
	_tiers = _pool.get("tiers", _tiers)
	difficulty = level_n
	_rng.seed = seed_n
	_extra.seed = seed_n + 1
	_wide.seed = seed_n + 2
	_pad_gap = _next_pad_gap()


static func pools() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(POOLS))
		if parsed is Dictionary:
			_data = parsed
		else:
			push_error("RunGenerator: cannot read %s" % POOLS)
	return _data


func next_chunk() -> Dictionary:
	var id := _pick()
	var def: Dictionary = _def(id)
	var slope := float(def.get("slope", 0.0))
	# keep the road near its starting height
	if absf(height + slope * float(def["length"])) > Tuning.RUN_HEIGHT_LIMIT_M \
			and absf(height - slope * float(def["length"])) < absf(height + slope * float(def["length"])):
		slope = -slope
	var chunk := {
		"id": id, "start": distance, "length": float(def["length"]), "slope": slope,
		"hazards": _placed(def.get("hazards", [])), "events": _placed(def.get("events", [])),
		"patches": _placed(def.get("patches", [])), "surfaces": _placed(def.get("surfaces", [])),
		"pads": [] as Array[float],
	}
	_add_rock(chunk, def)
	if Tuning.RUN_LANES > Tuning.RUN_LANES_BASE:
		_widen(chunk)
	if def.has("pad"):
		var at := distance + float(def["pad"])
		chunk["pads"].append(at)
		_last_pad = at
		_pad_gap = _next_pad_gap()
	distance += chunk["length"]
	height += slope * chunk["length"]
	_last_id = id
	return chunk


## Difficulty tier at `metres` into the run: 0, 1, 2.
static func tier_at(metres: float) -> int:
	return mini(int(metres / Tuning.RUN_TIER_M), 2)


## Speed multiplier at `metres`: the run gets faster as it goes.
static func speed_mult(metres: float) -> float:
	return minf(1.0 + Tuning.RUN_SPEED_GROWTH_PER_KM * metres / 1000.0, Tuning.RUN_SPEED_MULT_MAX)


## One-way delay at `metres` from the relay. `relay_factor` (< 1 with the Relay
## upgrade) scales the growth. Flag Tuning.RUN_RELAY_DELAY off: constant.
static func delay_at(metres: float, relay_factor := 1.0) -> float:
	var d := Tuning.RUN_DELAY_START
	if Tuning.RUN_RELAY_DELAY:
		d += Tuning.RUN_RELAY_DELAY_PER_KM * relay_factor * metres / 1000.0
	return minf(d, Tuning.RUN_RELAY_DELAY_MAX)


func _pick() -> String:
	if not script_ids.is_empty():
		return str(script_ids.pop_front())
	if distance <= 0.0:
		return "start"
	var pad_def: Dictionary = _pool["chunks"]["pad"]
	if distance + float(pad_def["pad"]) - _last_pad >= _pad_gap:
		return "pad"
	var tier := tier_at(distance + difficulty * Tuning.RUN_DIFF_TIER_HEAD_M)
	var pool: Array = (_tiers[mini(tier, _tiers.size() - 1)] + _unlocked()).filter(_open)
	var id := str(pool[_rng.randi() % pool.size()])
	if id == _last_id and pool.size() > 1:
		id = str(pool[(pool.find(id) + 1) % pool.size()])
	return id


## The difficulty where the road is being built: one more level every
## RUN_DIFF_DEEP_EVERY_M from RUN_DIFF_DEEP_FROM_M on (not in --demo).
func level_here() -> int:
	var deep := 0
	if distance >= Tuning.RUN_DIFF_DEEP_FROM_M and not GameState.demo_mode:
		deep = 1 + int((distance - Tuning.RUN_DIFF_DEEP_FROM_M) / Tuning.RUN_DIFF_DEEP_EVERY_M)
	return mini(difficulty + deep, Tuning.RUN_DIFF_MAX_LEVEL)


## A chunk of this site's pool, or a shared one unlocked into it.
func _def(id: String) -> Dictionary:
	return _pool["chunks"][id] if _pool["chunks"].has(id) else pools()["chunks"][id]


func _unlocked() -> Array:
	var out := []
	for unlock: Dictionary in pools().get("unlocks", []):
		if level_here() >= int(unlock["level"]):
			out.append_array(unlock["chunks"])
	return out


## Not a chunk with a lava kind this level has not unlocked.
func _open(id: String) -> bool:
	return _def(id).get("events", []).all(func(e: Dictionary) -> bool:
		if e.get("aim", false) and site_id == "polar_rim":
			return false   # ice holds speed orders back
		return level_here() >= int(Tuning.RUN_DIFF_LAVA.get(e["type"], 0)))


## One more one-lane rock where there is room. Never on the start, a pad, ice or
## in an ash cloud, nor near an aimed asteroid (its dodge needs the road).
func _add_rock(chunk: Dictionary, def: Dictionary) -> void:
	var here := level_here()
	if here <= 0 or chunk["start"] <= 0.0 or def.has("pad") or def.has("surfaces"):
		return
	if def.get("events", []).any(func(e: Dictionary) -> bool:
			return e["type"] == "ash_cloud" or e.get("aim", false)):
		return
	if _extra.randf() >= minf(Tuning.RUN_DIFF_EXTRA_ROCK * here, Tuning.RUN_DIFF_EXTRA_ROCK_MAX):
		return
	var spots: Array[float] = []
	var at := Tuning.RUN_CHUNK_EDGE_M
	while at <= chunk["length"] - Tuning.RUN_CHUNK_EDGE_M:
		var clear := true
		for e: Dictionary in def.get("hazards", []) + def.get("events", []):
			if e["type"] != "dust_storm" and absf(float(e["at"]) - at) < Tuning.RUN_DIFF_ROW_GAP_M:
				clear = false
		if clear:
			spots.append(at)
		at += 5.0
	if spots.is_empty():
		return
	chunk["hazards"].append({"type": "rock", "lanes": [_extra.randi() % Tuning.RUN_LANES_BASE],
		"at": chunk["start"] + spots[_extra.randi() % spots.size()]})


## Spreads a three-lane chunk over five lanes: cracks still cross the whole road,
## a row of rocks or bombs fills more of it, and soil and ice move to their side.
func _widen(chunk: Dictionary) -> void:
	for entry: Dictionary in chunk["hazards"] + chunk["events"]:
		if not entry.has("lanes") and int(entry.get("lane", -1)) < 0:
			continue   # aimed at the rover, or from one side
		var count: int = entry["lanes"].size() if entry.has("lanes") else 1
		entry.erase("lane")
		entry["lanes"] = range(Tuning.RUN_LANES) if count >= Tuning.RUN_LANES_BASE else _wide_row(count)
	for entry: Dictionary in chunk["patches"]:
		entry["lane"] = _wide_lane(int(entry["lane"]))
	for entry: Dictionary in chunk["surfaces"]:
		var lanes := []
		for lane: Variant in entry.get("lanes", [entry.get("lane", 1)]):
			lanes.append_array([[0, 1], [2], [3, 4]][int(lane)])
		entry.erase("lane")
		entry["lanes"] = lanes


## Lanes a row takes: two for one of three, three (from the top levels on, four)
## for two of three, always with a free lane within RUN_WIDE_REACH of any lane.
func _wide_row(count: int) -> Array:
	var want := 2 if count <= 1 else (4 if level_here() >= Tuning.RUN_DIFF_MAX_LEVEL else 3)
	var rows := wide_rows(want)
	return rows[_wide.randi() % rows.size()].duplicate()


## Every fair way to block `count` lanes of the road.
static func wide_rows(count: int) -> Array:
	var out := []
	for mask in 1 << Tuning.RUN_LANES:
		var lanes := range(Tuning.RUN_LANES).filter(func(l: int) -> bool: return mask & (1 << l))
		if lanes.size() == count and row_is_fair(lanes):
			out.append(lanes)
	return out


## A free lane is never more than RUN_WIDE_REACH lanes away.
static func row_is_fair(blocked: Array) -> bool:
	return range(Tuning.RUN_LANES).all(func(from: int) -> bool:
		return range(Tuning.RUN_LANES).any(func(to: int) -> bool:
			return to not in blocked and absi(to - from) <= Tuning.RUN_WIDE_REACH))


## A lane of the pools (0 left, 1 middle, 2 right) on the wide road.
func _wide_lane(lane: int) -> int:
	if lane == 1:
		return Tuning.RUN_PAD_LANE
	var beside := 1 if _wide.randf() < Tuning.RUN_WIDE_PATCH_BESIDE else 0
	return beside if lane == 0 else Tuning.RUN_LANES - 1 - beside


## Distance to the next pad. Chosen low enough that the chunk it lands after
## cannot push it past BANK_PAD_EVERY_MAX_M.
func _next_pad_gap() -> float:
	var longest := 0.0
	for c: Dictionary in _pool.get("chunks", {}).values():
		longest = maxf(longest, float(c["length"]))
	var low: float = Tuning.pick(Tuning.BANK_PAD_EVERY_MIN_M, Tuning.RUN_DEMO_PAD_M)
	var high: float = Tuning.pick(Tuning.BANK_PAD_EVERY_MAX_M - longest, Tuning.RUN_DEMO_PAD_M)
	return _rng.randf_range(low, maxf(high, low))


## Chunk-relative entries moved to their place on the road.
func _placed(entries: Array) -> Array:
	var out := []
	for e: Dictionary in entries:
		var copy := e.duplicate(true)
		copy["at"] = distance + float(e.get("at", 0.0))
		out.append(copy)
	return out
