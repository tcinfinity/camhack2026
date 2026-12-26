class_name RunSky
extends Node3D
## Things that fall onto the road: falling rocks and the volcano's lava bombs.
## They are drawn LIVE (Earth tracks them); whether they hit is decided on the
## TRUE rover at the moment of impact.
##
## A sky hazard triggers when the TRUE rover is Tuning.RUN_FALL_S away from its
## spot at the current speed, and it lands exactly when the rover would get
## there if nothing changed. Slowing down (let it land in front of you),
## speeding up or changing lane all dodge it. A falling rock with lane -1
## targets whatever lane the rover is in when it triggers.
##
## CB-005 "aim": true makes a big one aimed at where the rover will be at impact,
## "offset" metres ahead of or behind that, across every lane: the dodge is to
## speed up or slow down, away from the marker.
##
## Item: {type, kind, lanes, any_lane, at, group, state, start_at, impact_at,
##        body, shadow, glow, warn, crater, track, aim, offset}. Times are Link.now timestamps.
## An asteroid's spot flashes until it lands (RunImpactWarning); every landing
## leaves a RunImpact.

## A volcano eruption began: lanes it targets (0-based) and seconds to impact.
signal eruption_started(lanes: Array[int], seconds: float)
## Something just landed at `at` (world position on the road).
signal impacted(at: Vector3)

enum { WAIT, FALLING, DONE }

const ROCK := preload("res://art/rock.tscn")
const BOMB := preload("res://art/lava_bomb.tscn")
const SHADOW := preload("res://art/shadow.tscn")
const GLOW := Color("ff5b5b")

var items: Array[Dictionary] = []
## Where things have landed, metres along the road (for tests).
var impact_log: Array[float] = []
var _groups := 0   # eruption numbering, for one banner each
var _level: RunLevel
var _erupted := {}   # group -> true once its banner went up


func build(level: RunLevel, end: float) -> void:
	_level = level
	add_events(level.events, end)


## Adds level events (endless runs add them as the road grows).
func add_events(events: Array, end := INF) -> void:
	for e: Dictionary in events:
		var at := float(e.get("at", 0.0))
		if at >= end - Tuning.RUN_ITEM_END_GAP_M:
			continue
		match str(e.get("type", "")):
			"falling_rock":
				var rock := _item("falling_rock", int(e.get("lane", -1)), at, 0)
				if e.get("aim", false):
					rock["aim"] = true
					rock["offset"] = (posmod(int(at * 7.0), 3) - 1) * Tuning.RUN_AIM_OFFSET_M
				items.append(rock)
			"eruption":
				_groups += 1
				for lane: Variant in e.get("lanes", [1]):
					items.append(_item("lava_bomb", int(lane), at, _groups))
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["at"] < b["at"])


## Frees finished sky hazards further back than `before` metres (endless runs).
func prune(before: float) -> void:
	for i in range(items.size() - 1, -1, -1):
		var item := items[i]
		if item["at"] < before and item["state"] == DONE:
			_clear_views(item)
			items.remove_at(i)


## Debug F7: a falling rock that lands where the TRUE rover will be.
func spawn_rock(rover: RunRover) -> void:
	var at := rover.distance + maxf(rover.speed, 1.0) * Tuning.RUN_FALL_S
	var item := _item("falling_rock", -1, at, 0)
	items.append(item)
	_trigger(item, rover, Tuning.RUN_FALL_S)


## Mars side, every physics tick after the rover moved.
func tick(rover: RunRover) -> void:
	for item in items:
		match item["state"]:
			WAIT:
				var ahead: float = item["at"] - rover.distance
				if ahead <= 0.0:
					item["state"] = DONE
				elif ahead / maxf(rover.speed, 1.0) <= Tuning.RUN_FALL_S:
					_trigger(item, rover, ahead / maxf(rover.speed, 1.0))
			FALLING:
				if Link.now >= item["impact_at"]:
					_impact(item, rover)


## Earth side, every frame: move what is falling (live).
func update_view() -> void:
	for item in items:
		if item["state"] != FALLING:
			continue
		var span: float = item["impact_at"] - item["start_at"]
		var k := clampf((Link.now - item["start_at"]) / maxf(span, 0.01), 0.0, 1.0)
		var target := _ground(item)
		var drop := Tuning.RUN_FALL_HEIGHT * (1.0 - k * k)
		var body: Node3D = item["body"]
		if item["type"] == "lava_bomb":
			body.position = target + Tuning.RUN_BOMB_FROM * (1.0 - k) + Vector3(0.0, drop, 0.0)
			item["glow"].visible = item["impact_at"] - Link.now <= Tuning.RUN_BOMB_GLOW_S
		else:
			body.position = target + Vector3(0.0, drop, 0.0)
		body.rotation.y += 0.05
		var grow := lerpf(0.6, 1.5, k)
		item["shadow"].scale = Vector3(grow, 1.0, grow)
		if item["warn"] != null and item["warn"].update(k, Link.now):
			Audio.sfx("packet", RunImpactWarning.pitch_at(k))


## Seconds until the next impact (INF if nothing is falling).
func next_impact_in() -> float:
	var best := INF
	for item in items:
		if item["state"] == FALLING:
			best = minf(best, item["impact_at"] - Link.now)
	return best


## Checkpoint restart at `distance`: anything further on can fall again, except
## what would trigger too close to the restart to be fair.
func rewind(distance: float) -> void:
	var fair := distance + Tuning.RUN_FALL_S * Tuning.RUN_SPEEDS[Tuning.RUN_START_STEP]
	for item in items:
		_clear_views(item)
		item["state"] = WAIT if item["at"] > fair else DONE
		if item["any_lane"]:
			item["lanes"] = [-1] as Array[int]
		if item["group"] > 0 and item["at"] > distance:
			_erupted.erase(item["group"])


func _item(type: String, lane: int, at: float, group: int) -> Dictionary:
	return {
		"type": type, "kind": "hazard", "lanes": [lane] as Array[int], "any_lane": lane < 0,
		"at": at, "group": group, "state": WAIT, "start_at": 0.0, "impact_at": 0.0,
		"body": null, "shadow": null, "glow": null, "warn": null, "crater": null, "track": -1,
		"aim": false, "offset": 0.0,
	}


func _trigger(item: Dictionary, rover: RunRover, seconds: float) -> void:
	if item["any_lane"]:
		item["lanes"] = [rover.occupied_lane()] as Array[int]
	if item["aim"]:
		_aim(item, rover, seconds)
	item["state"] = FALLING
	item["start_at"] = Link.now
	item["impact_at"] = Link.now + seconds
	var lane: int = item["lanes"][0]
	var shadow: Node3D = SHADOW.instantiate()
	shadow.transform = shadow_pose(item)
	add_child(shadow)
	item["shadow"] = shadow
	if item["type"] == "falling_rock":
		item["warn"] = RunImpactWarning.new()
		item["warn"].transform = shadow_pose(item)
		if item["aim"]:   # the ring is the ground it will hit
			item["warn"].scale = Vector3(Tuning.RUN_LANES * Tuning.RUN_LANE_WIDTH * 0.5, 1.0,
				Tuning.RUN_AIM_HIT_M) / Vector3(RunImpactWarning.RADIUS, 1.0, RunImpactWarning.RADIUS)
		add_child(item["warn"])
	var body: Node3D = (BOMB if item["type"] == "lava_bomb" else ROCK).instantiate()
	add_child(body)
	_no_fog(body)  # Earth tracks it, so it stays readable through the haze
	item["body"] = body
	if item["aim"]:
		body.scale = Vector3.ONE * Tuning.RUN_AIM_SIZE
	if item["type"] == "lava_bomb":
		item["glow"] = _glow_strip(item)
		if not _erupted.has(item["group"]):
			_erupted[item["group"]] = true
			eruption_started.emit(_group_lanes(item["group"]), seconds)
	var name_text := "LAVA BOMB" if item["type"] == "lava_bomb" else "IMPACT"
	var label := "BIG IMPACT · W OR S" if item["aim"] else "%s · LANE %d" % [name_text, lane + 1]
	item["track"] = HUD.track(body, "falling_rock", label, {
		"shadow": shadow, "lane": (Tuning.RUN_PAD_LANE if item["aim"] else lane) + 1, "impact_at": item["impact_at"],
	})
	update_view()


## The spot: where the rover will be in `seconds` if nothing changes, plus the
## offset, across every lane.
func _aim(item: Dictionary, rover: RunRover, seconds: float) -> void:
	var ghost := RunRover.from_state(rover.get_true_state(), _level, rover.end_distance)
	var left := seconds
	while left > 0.0:
		ghost.step(minf(1.0 / 60.0, left))
		left -= 1.0 / 60.0
	item["at"] = ghost.distance + item["offset"]
	var all: Array[int] = []
	all.assign(range(Tuning.RUN_LANES))
	item["lanes"] = all


func _impact(item: Dictionary, rover: RunRover) -> void:
	item["state"] = DONE
	var reach := Tuning.RUN_BOMB_HIT_M if item["type"] == "lava_bomb" else Tuning.RUN_FALL_HIT_M
	if item["aim"]:
		reach = Tuning.RUN_AIM_HIT_M
	if rover.occupied_lane() in item["lanes"] and absf(rover.distance - item["at"]) <= reach:
		rover.damage()
	Audio.sfx("impact")
	_untrack(item)
	item["body"].queue_free()
	item["body"] = null
	if item["glow"] != null:
		item["glow"].queue_free()
		item["glow"] = null
	item["shadow"].visible = false
	if item["warn"] != null:
		item["warn"].queue_free()
		item["warn"] = null
	item["crater"] = RunImpact.new()
	item["crater"].transform = shadow_pose(item)
	if item["aim"]:
		item["crater"].footprint = Vector2(2.4, 2.0)
	add_child(item["crater"])
	impacted.emit(_ground(item))


## Where a sky hazard lands: the lane centre on the actual (bumpy) road surface.
func _ground(item: Dictionary) -> Vector3:
	var d: float = item["at"]
	var x := _x(item)
	return Vector3(x, RunTerrain.height(_level, x, d), -d)


## Sideways: the lane it is for; the middle of the road for an aimed one.
static func _x(item: Dictionary) -> float:
	return 0.0 if item.get("aim", false) else RunRover.lane_x(item["lanes"][0])


## The shadow disc: tilted with the authored slope and lifted above the highest
## bump the road can have, so no part of it is ever buried (#66 finding 2).
func shadow_pose(item: Dictionary) -> Transform3D:
	var d: float = item["at"]
	var x := _x(item)
	var lift := Tuning.RUN_BUMP_M + Tuning.RUN_SHADOW_CLEAR_M
	var basis := Basis(Vector3.RIGHT, atan(_level.slope_at(d)))
	return Transform3D(basis, Vector3(x, _level.height_at(d) + lift, -d))


## The red lane highlight before a lava bomb lands.
func _glow_strip(item: Dictionary) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = Vector3(Tuning.RUN_LANE_WIDTH - 0.3, 0.05, Tuning.RUN_BOMB_HIT_M * 2.0)
	var strip := MeshInstance3D.new()
	strip.mesh = box
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(GLOW, 0.55)
	mat.disable_fog = true
	strip.material_override = mat
	strip.position = _ground(item) + Vector3(0.0, 0.12, 0.0)
	strip.rotation.x = atan(_level.slope_at(item["at"]))
	strip.visible = false
	add_child(strip)
	return strip


static func _no_fog(node: Node) -> void:
	for child in node.get_children():
		var mi := child as MeshInstance3D
		if mi != null and mi.material_override is StandardMaterial3D:
			(mi.material_override as StandardMaterial3D).disable_fog = true
		_no_fog(child)


func _group_lanes(group: int) -> Array[int]:
	var lanes: Array[int] = []
	for item in items:
		if item["group"] == group:
			lanes.append_array(item["lanes"])
	lanes.sort()
	return lanes


func _clear_views(item: Dictionary) -> void:
	_untrack(item)
	for key: String in ["body", "shadow", "glow", "warn", "crater"]:
		if item[key] != null:
			item[key].queue_free()
			item[key] = null


func _untrack(item: Dictionary) -> void:
	if item["track"] >= 0:
		HUD.untrack(item["track"])
		item["track"] = -1
