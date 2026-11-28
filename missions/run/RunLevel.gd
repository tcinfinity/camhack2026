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
##     "hazards": [...],   reserved (PR3): {"type", "lane", "at"}
##     "pickups": [...]    reserved (PR3): {"type", "lane", "at"}
##   }
## Distances ("at", lengths) are metres along the road from the start line.
## In --demo only the first Tuning.RUN_LENGTH_DEMO_M metres are driven.

var name := ""
var segments: Array[Dictionary] = []   # {start, length, slope}
var hazards: Array = []
var pickups: Array = []
var length := 0.0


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
		level.segments.append(
			{"start": level.length, "length": seg_length, "slope": float(s.get("slope", 0.0))}
		)
		level.length += seg_length
	level.hazards = data.get("hazards", [])
	level.pickups = data.get("pickups", [])
	return level
