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
##     "hazards": [...],   reserved (PR3): {"type", "lane", "at"}
##     "pickups": [...]    reserved (PR3): {"type", "lane", "at"}
##   }
## Distances ("at", lengths) are metres along the road from the start line.
## In --demo only the first Tuning.RUN_LENGTH_DEMO_M metres are driven.

var name := ""
var segments: Array[Dictionary] = []   # {start, length, slope, height} (height at start)
var hazards: Array = []
var pickups: Array = []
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


## Speed multiplier from the slope at `distance`.
func speed_mult_at(distance: float) -> float:
	return speed_mult(slope_at(distance))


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
