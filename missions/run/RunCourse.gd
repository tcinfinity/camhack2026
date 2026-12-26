class_name RunCourse
extends Node3D
## Hazards and pickups on the road, built from the level file.
## Rocks are dodged; lava cracks and craters are jumped.
##
## Two sides, like everything in this mission:
## - Mars: collide() checks the TRUE rover as it crosses each item.
## - Earth: update_view() runs on the DISPLAYED distance. A rock that was hit
##   breaks, and a crystal that was collected disappears, only when the rover on
##   screen gets there; ore is credited then too. Items are drawn live.
##
## Supply crates sit beside the road ("side": "left"|"right"); passing close in
## the outer lane on that side opens one for Tuning.RUN_CRATE_ORE ore.
##
## Item: {type, kind, lanes: Array[int], at, side, view, tracks, hit, seen, credited}.
## HUD boxes go round the objects themselves (boxes()), not the item's centre.

## Earth has just seen a supply crate opened.
signal crate_opened(ore: int)

const SCENES := {
	"rock": preload("res://art/rock.tscn"),
	"lava": preload("res://art/lava_crack.tscn"),
	"crater": preload("res://art/crater.tscn"),
	"ore": preload("res://art/crystal.tscn"),
	"crate": preload("res://art/crate.tscn"),
	"powerup": preload("res://art/powerup.tscn"),
}
const RIDGE := preload("res://art/rock_ridge.tscn")
const KINDS := {"rock": "hazard", "lava": "hazard", "crater": "hazard", "ore": "pickup",
	"crate": "pickup",
	"powerup": "powerup"}
const TRACK_SIZES := {
	"rock": Vector3(2.4, 2.0, 2.2), "lava": Vector3(2.8, 0.4, 1.0), "ore": Vector3(1.0, 1.4, 1.0),
	"crater": Vector3(2.8, 0.6, 3.2),
	"crate": Vector3(2.4, 1.2, 1.6), "powerup": Vector3(1.2, 2.2, 1.2),
}
const POWERUP_NAMES := {
	"shield": "SHIELD", "booster": "BOOSTER", "predictor": "PREDICTOR",
	"signal_boost": "SIGNAL BOOST",
}

var items: Array[Dictionary] = []
## Volcanic ground: the jump hazard ("lava") is a lava crack. Elsewhere it is a
## rock ridge, with the same timing.
var molten := false
## The road's material, if it is not RunRoad's (icy sites).
var ground: Material
var _level: RunLevel
## Hazards get their HUD brackets this close to the displayed rover.
var track_range := Tuning.RUN_TRACK_RANGE_M


func build(level: RunLevel, end: float) -> void:
	_level = level
	add_entries(level.hazards + level.pickups, end)


## Adds level entries (endless runs add them as the road grows).
func add_entries(entries: Array, end := INF) -> void:
	for entry: Dictionary in entries:
		for item in expand(entry):
			if item["at"] >= end - Tuning.RUN_ITEM_END_GAP_M or not SCENES.has(item["type"]):
				continue
			if item["type"] == "powerup" and not GameState.flag("powerups"):
				continue
			item["molten"] = molten
			item["view"] = _make_view(item)
			items.append(item)
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["at"] < b["at"])


## Frees items further back than `before` metres (endless runs).
func prune(before: float) -> void:
	while not items.is_empty() and items[0]["at"] < before:
		var item: Dictionary = items.pop_front()
		_untrack(item)
		if item["view"] != null:
			item["view"].queue_free()


## One level entry -> items. Keys: type, lane or lanes, at, optional count + spacing.
static func expand(entry: Dictionary) -> Array[Dictionary]:
	var lanes: Array[int] = []
	var side := 0
	if entry.has("side"):
		side = -1 if entry["side"] == "left" else 1
		lanes.append(0 if side < 0 else Tuning.RUN_LANES - 1)
	else:
		for lane: Variant in entry.get("lanes", [entry.get("lane", 1)]):
			lanes.append(int(lane))
	var out: Array[Dictionary] = []
	var count := int(entry.get("count", 1))
	for i in count:
		var type := str(entry.get("type", ""))
		out.append({
			"type": type, "kind": KINDS.get(type, "hazard"), "lanes": lanes,
			"at": float(entry.get("at", 0.0)) + i * float(entry.get("spacing", 0.0)), "side": side,
			"power": str(entry.get("power", "")),
			"view": null, "tracks": [], "hit": false, "seen": false, "credited": false,
		})
	return out


## Mars side: the TRUE rover moved from distance `from` to rover.distance.
func collide(rover: RunRover, from: float) -> void:
	var lane := rover.occupied_lane()
	for item in items:
		if item["at"] <= from:
			continue
		if item["at"] > rover.distance:
			break
		if item["kind"] == "hazard" and not item["hit"]:
			rover.streak += 1   # damage() takes it back to nothing
		if item["hit"] or lane not in item["lanes"]:
			continue
		match item["type"]:
			"ore", "crate":
				item["hit"] = true
			"powerup":
				if rover.pick_powerup(item["power"]):
					item["hit"] = true
			"lava", "crater":
				if not rover.airborne():
					item["hit"] = true
					rover.damage()
			_:
				item["hit"] = true
				rover.damage()


## Earth side, once per frame. Returns how many crystals the displayed rover
## has just been seen collecting.
func update_view(shown: float) -> int:
	var ore := 0
	for item in items:
		if item["seen"]:
			# Once the displayed rover is past it, hide it before the camera (behind
			# the rover) reaches it: up close it would fill the bottom of the frame.
			if item["at"] - shown < -Tuning.RUN_ITEM_HIDE_BEHIND_M and item["view"].visible:
				item["view"].visible = false
			continue
		var ahead: float = item["at"] - shown
		if ahead < 0.0:
			item["seen"] = true
			_untrack(item)
			if item["hit"] and not item["credited"]:
				if item["type"] == "crate":
					item["credited"] = true
					ore += Tuning.RUN_CRATE_ORE
					crate_opened.emit(Tuning.RUN_CRATE_ORE)
					continue
				item["view"].visible = false
				if item["type"] == "ore":
					item["credited"] = true
					ore += 1
		elif ahead <= track_range and item["tracks"].is_empty():
			for box in boxes(item):
				item["tracks"].append(HUD.track(box["node"], item["kind"], box["label"],
					{"size": box["size"], "edge_arrow": false}))
	return ore


## The HUD boxes of an item: [{node, size, label}], one round each object, so
## none sits over an empty lane. A crack across the whole road reads as one.
func boxes(item: Dictionary) -> Array[Dictionary]:
	var view: Node3D = item["view"]
	var size: Vector3 = TRACK_SIZES[item["type"]]
	var lanes: Array[int] = item["lanes"]
	if item["type"] in ["lava", "crater"] and lanes.size() >= Tuning.RUN_LANES:
		size.x += (lanes.size() - 1) * Tuning.RUN_LANE_WIDTH
		return [{"node": view, "size": size, "label": label(item)}]
	var out: Array[Dictionary] = []
	for i in lanes.size():
		var one := item.duplicate()
		one["lanes"] = [lanes[i]] as Array[int]
		out.append({"node": view.get_child(i).get_node("Middle"), "size": size, "label": label(one)})
	return out


## Seconds until the displayed rover reaches the next hazard it has not passed.
func next_hazard_eta(shown: float, speed: float) -> float:
	for item in items:
		if item["kind"] == "hazard" and item["at"] >= shown:
			return (item["at"] - shown) / maxf(speed, 0.1)
	return INF


## Checkpoint restart: everything after `distance` is back as it was, except
## ore that was already credited.
func rewind(distance: float) -> void:
	for item in items:
		if item["at"] <= distance or item["credited"]:
			continue
		_untrack(item)
		item["hit"] = false
		item["seen"] = false
		item["view"].visible = true


static func label(item: Dictionary) -> String:
	var lanes: Array[int] = item["lanes"]
	match item["type"]:
		"lava":
			if not item.get("molten", false):
				return "RIDGE · JUMP" if lanes.size() >= Tuning.RUN_LANES \
					else "RIDGE · LANE %d" % (lanes[0] + 1)
			if lanes.size() >= Tuning.RUN_LANES:
				return "LAVA CRACK · JUMP"
			return "LAVA · LANE %d" % (lanes[0] + 1)
		"crater":
			if lanes.size() >= Tuning.RUN_LANES:
				return "CRATER · JUMP"
			return "CRATER · LANE %d" % (lanes[0] + 1)
		"ore":
			return "ORE"
		"crate":
			return "SUPPLY CRATE · ORE ×%d" % Tuning.RUN_CRATE_ORE
		"powerup":
			return POWERUP_NAMES.get(item["power"], "POWER-UP")
		_:
			var names := PackedStringArray()
			for lane in lanes:
				names.append(str(lane + 1))
			return "ROCK · LANE %s" % "+".join(names)


func _make_view(item: Dictionary) -> Node3D:
	var root := Node3D.new()
	var d: float = item["at"]
	root.position = Vector3(0.0, _level.height_at(d), -d)
	root.rotation.x = atan(_level.slope_at(d))
	for lane: int in item["lanes"]:
		var ridge: bool = item["type"] == "lava" and not molten
		var piece: Node3D = (RIDGE if ridge else SCENES[item["type"]]).instantiate()
		if ridge:
			piece.ground = ground
			piece.at = Vector2(RunRover.lane_x(lane), d)
		piece.position.x = RunRover.lane_x(lane)
		if item["side"] != 0:
			piece.position.x = item["side"] * Tuning.RUN_CRATE_X
		root.add_child(piece)
		var middle := Node3D.new()   # what the HUD box goes round
		middle.name = "Middle"
		middle.position.y = TRACK_SIZES[item["type"]].y * 0.5
		piece.add_child(middle)
	add_child(root)
	return root


func _untrack(item: Dictionary) -> void:
	for handle: int in item["tracks"]:
		HUD.untrack(handle)
	item["tracks"].clear()
