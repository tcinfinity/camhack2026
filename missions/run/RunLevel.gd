class_name RunLevel
extends RefCounted
## Loads a Run level (levels/run_*.json). Rebalance the level there, not in code.
##
## Format:
##   {
##     "name": String,
##     "segments": [{"length": metres, "slope": grade}, ...],
##         Road pieces in order. slope is rise per metre: 0.08 = uphill 8 %,
##         negative = downhill, 0 = flat. The level length is the sum of lengths.
##         The road height follows the slopes; uphill and downhill also change
##         the rover's speed (Tuning.RUN_SLOPE_UP_MULT / RUN_SLOPE_DOWN_MULT).
##     "hazards": [{"type": "rock"|"lava", "lane": n | "lanes": [n, ...], "at": m}, ...],
##         Rocks: change lane. Lava cracks: jump. Lanes are 0 (left) .. 2 (right).
##     "pickups": [{"type": "ore", "lane": n, "at": m, "count": 3, "spacing": 6}, ...],
##         count/spacing (optional) make a row of items along the lane.
##         {"type": "crate", "side": "left"|"right", "at": m}: beside the road;
##         passing in the outer lane on that side opens it for ore.
##         {"type": "powerup", "power": "shield"|"booster"|"predictor"|"signal_boost",
##          "lane": n, "at": m}: fills the rover's one slot if it is empty.
##     "events": [...]   things that happen at a distance:
##         {"type": "falling_rock", "lane": n (-1 = the rover's lane), "at": m}
##         {"type": "eruption", "lanes": [n, ...], "at": m}    lava bombs, banner first
##         {"type": "dust_storm", "at": m, "length": m}         fog thickens on screen
##         {"type": "solkin", "at": m, "side": ..., "message": ..., "replies": [...]}
##             only with GameState.flag("solkin_encounter"); see RunSolkin.gd
##     "checkpoints": [m, ...]   after a hull breach the run restarts at the last
##         checkpoint behind the rover. 0 is always one.
##   }
## Distances ("at", lengths) are metres along the road from the start line.
## In --demo only the first Tuning.RUN_LENGTH_DEMO_M metres are driven.

var name := ""
## Highest speed step available (Loadout "speed_max" - 1 on prospecting runs).
var top_step := Tuning.RUN_SPEEDS.size() - 1
## True for a generated road: it also gets faster with distance.
var is_endless := false
## CB-005 difficulty level (RunDifficulty): a little faster.
var difficulty := 0
## Endless runs: rich soil {lane, at, length} and uplink pad distances.
var patches: Array = []
var pads: Array[float] = []
var segments: Array[Dictionary] = []   # {start, length, slope, height} (height at start)
var hazards: Array = []
var pickups: Array = []
var checkpoints: Array[float] = [0.0]
var events: Array = []
var surfaces: Array = []
var length := 0.0

var _end_height := 0.0


## Returns null (and pushes an error) if the file is missing or malformed.
static func load_file(path: String) -> RunLevel:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary or not data.get("segments") is Array:
		push_error("RunLevel: cannot read %s" % path)
		return null
	var level := RunLevel.new()
	level.name = str(data.get("name", ""))
	for s: Dictionary in data["segments"]:
		var seg_length := float(s.get("length", 0.0))
		if seg_length <= 0.0:
			continue
		var slope := float(s.get("slope", 0.0))
		level.segments.append({
			"start": level.length, "length": seg_length, "slope": slope, "height": level._end_height,
		})
		level.length += seg_length
		level._end_height += slope * seg_length
	level.hazards = data.get("hazards", [])
	level.pickups = data.get("pickups", [])
	level.events = data.get("events", [])
	for cp: Variant in data.get("checkpoints", []):
		if float(cp) > 0.0:
			level.checkpoints.append(float(cp))
	level.checkpoints.sort()
	return level


## Road height in metres at `distance`. Flat before the start and after the end.
func height_at(distance: float) -> float:
	var seg := segment_at(distance)
	if seg.is_empty():
		return 0.0 if distance < 0.0 else _end_height
	return seg["height"] + seg["slope"] * (distance - seg["start"])


## Grade at `distance` (0.08 = uphill 8 %).
func slope_at(distance: float) -> float:
	return segment_at(distance).get("slope", 0.0)


## Speed multiplier at `distance`: the slope, and on endless runs the distance.
func speed_mult_at(distance: float) -> float:
	var mult := speed_mult(slope_at(distance))
	if is_endless:
		mult *= RunDifficulty.speed_mult(distance, difficulty)
	return mult


## {} outside the road.
func segment_at(distance: float) -> Dictionary:
	if distance < 0.0 or distance >= length:
		return {}
	for seg in segments:
		if distance < seg["start"] + seg["length"]:
			return seg
	return {}


static func speed_mult(slope: float) -> float:
	if slope > Tuning.RUN_SLOPE_EPS:
		return Tuning.RUN_SLOPE_UP_MULT
	if slope < -Tuning.RUN_SLOPE_EPS:
		return Tuning.RUN_SLOPE_DOWN_MULT
	return 1.0


## An empty level that RunGenerator chunks are appended to (endless runs).
static func endless(level_name: String) -> RunLevel:
	var level := RunLevel.new()
	level.name = level_name
	level.is_endless = true
	return level


## Adds a generated chunk at the end of the road (see RunGenerator.next_chunk).
func append_chunk(chunk: Dictionary) -> void:
	var slope := float(chunk["slope"])
	var seg_length := float(chunk["length"])
	segments.append({"start": length, "length": seg_length, "slope": slope, "height": _end_height})
	length += seg_length
	_end_height += slope * seg_length
	hazards.append_array(chunk.get("hazards", []))
	events.append_array(chunk.get("events", []))
	patches.append_array(chunk.get("patches", []))
	surfaces.append_array(chunk.get("surfaces", []))
	for pad: float in chunk.get("pads", []):
		pads.append(pad)


## A copy whose road profile is safe to read from a worker thread while this
## level keeps growing.
func road_snapshot() -> RunLevel:
	var copy := RunLevel.new()
	copy.name = name
	copy.segments = segments.duplicate(true)
	copy.length = length
	copy._end_height = _end_height
	return copy


## The last checkpoint at or behind `distance`.
func checkpoint_before(distance: float) -> float:
	var best := 0.0
	for cp in checkpoints:
		if cp <= distance:
			best = cp
	return best
