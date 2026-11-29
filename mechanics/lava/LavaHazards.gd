class_name LavaHazards
extends Node3D
## The lava hazards on a road (LavaRules): lava bombs from an eruption, lava
## flows and ash clouds. Like RunSky they are warned and drawn LIVE; whether
## they hit is decided on the TRUE rover.
##
## Use: set `level` (and `crater`, func(distance) -> Vector3, where bombs leave
## from), add_events() as the road grows, tick(rover) every physics tick,
## update_view(camera) every frame, prune()/rewind() like RunSky. call_in()
## fires one at once (bosses).

signal warned(item: Dictionary)
signal hit(item: Dictionary)

enum { WAIT, WARNED, ACTIVE, DONE }

var level: RunLevel
var crater := Callable()
## {type, lanes, side, at, state, warned_at, strike_at, end_at, hurt, view, tracks}
var items: Array[Dictionary] = []

var _director := HazardDirector.new()
var _views := LavaViews.new()
var _last_d := -1.0


func _init() -> void:
	_director.manual = true
	add_child(_director)
	add_child(_views)


## Road events; types that are not lava hazards are ignored.
func add_events(events: Array, end := INF) -> void:
	for e: Dictionary in events:
		if str(e.get("type", "")) in LavaRules.TYPES and float(e.get("at", 0.0)) < end:
			items.append(_item(e))
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["at"] < b["at"])


## Warns an event now: it strikes after the minimum notice.
func call_in(event: Dictionary) -> Dictionary:
	var item := _item(event)
	items.append(item)
	_warn(item)
	return item


## Mars side, every physics tick after the rover moved.
func tick(rover: RunRover) -> void:
	var from := rover.distance if _last_d < 0.0 else minf(_last_d, rover.distance)
	_last_d = rover.distance
	var speed := maxf(rover.speed, 1.0)
	for item in items:
		var type: String = item["type"]
		match item["state"]:
			WAIT:
				var ahead: float = item["at"] - rover.distance
				if ahead <= 0.0:
					item["state"] = DONE   # never fire one with no warning
				elif ahead / speed <= LavaRules.notice_lead(Link.delay) + LavaRules.early_s(type):
					_warn(item)
			WARNED:
				if Link.now >= item["strike_at"]:
					_strike(item, rover)
			ACTIVE:
				if Link.now >= item["end_at"]:
					item["state"] = DONE
					_untrack(item)   # the view stays: it cools where it lies until pruned
				elif type != "ash_cloud" and not rover.airborne() \
						and rover.occupied_lane() in item["lanes"] \
						and rover.distance >= item["at"] - LavaRules.half_m(type) \
						and from <= item["at"] + LavaRules.half_m(type):
					_hurt(item, rover)


## Earth side, every frame.
func update_view(camera: Camera3D = null) -> void:
	for item in items:
		if item["state"] in [WARNED, ACTIVE] and item["view"] != null:
			_views.animate(item, level, _origin(item))
	_views.veil(ash_amount(), camera)


## 0..1: how thick the ash is around the feed right now.
func ash_amount() -> float:
	var out := 0.0
	for item in items:
		if item["type"] == "ash_cloud" and item["state"] == ACTIVE:
			var age: float = Link.now - item["strike_at"]
			var left: float = item["end_at"] - Link.now
			out = maxf(out, clampf(minf(age, left) / Tuning.LAVA_ASH_FADE_S, 0.0, 1.0))
	return out


## Seconds until the next bomb or flow strikes (INF if none is warned).
func next_impact_in() -> float:
	var best := INF
	for item in items:
		if item["state"] == WARNED and item["type"] != "ash_cloud":
			best = minf(best, item["strike_at"] - Link.now)
	return best


func prune(before: float) -> void:
	for i in range(items.size() - 1, -1, -1):
		if items[i]["at"] < before and items[i]["state"] == DONE:
			_clear_views(items[i])
			items.remove_at(i)


## Checkpoint restart at `distance`.
func rewind(distance: float) -> void:
	_director.clear()
	_last_d = -1.0
	var fair := distance + LavaRules.notice_lead(Link.delay) \
		* Tuning.RUN_SPEEDS[Tuning.RUN_START_STEP]
	for item in items:
		_clear_views(item)
		item["state"] = WAIT if item["at"] > fair else DONE
		item["hurt"] = false


func clear() -> void:
	for item in items:
		_clear_views(item)
	items.clear()
	_director.clear()
	_last_d = -1.0
	_views.veil(0.0, null)


func _item(e: Dictionary) -> Dictionary:
	return {
		"type": str(e["type"]), "lanes": LavaRules.lanes(e), "side": str(e.get("side", "left")),
		"at": float(e.get("at", 0.0)), "state": WAIT, "warned_at": 0.0, "strike_at": 0.0,
		"end_at": 0.0, "hurt": false, "view": null, "tracks": [],
	}


func _warn(item: Dictionary) -> void:
	var h := _director.schedule({"type": item["type"], "tiles": [],
		"lead": LavaRules.notice_lead(Link.delay)})
	item["state"] = WARNED
	item["warned_at"] = h["warned_at"]
	item["strike_at"] = h["strike_at"]
	item["end_at"] = h["strike_at"] + LavaRules.duration(item["type"])
	item["view"] = _views.make(item, level)
	var lead: float = h["lead"]
	var text := LavaRules.label(item["type"], item["lanes"])
	match item["type"]:
		"lava_bomb":
			HUD.banner("VOLCANO ERUPTION · " + text, "danger", lead)
			for target: Dictionary in item["view"].get_meta("targets"):
				item["tracks"].append(HUD.track(target["body"], "falling_rock", text,
					{"shadow": target["shadow"], "lane": target["lane"] + 1,
						"impact_at": item["strike_at"]}))
		"lava_flow":
			HUD.banner(text, "danger", lead)
		"ash_cloud":
			HUD.banner("ASH CLOUD · VISIBILITY DOWN", "warning", lead)
	update_view()
	warned.emit(item)


func _strike(item: Dictionary, rover: RunRover) -> void:
	item["state"] = ACTIVE
	_untrack(item)
	if item["view"] != null:
		_views.strike(item)
	if item["type"] == "lava_bomb":
		Audio.sfx("impact")
		if rover.occupied_lane() in item["lanes"] \
				and absf(rover.distance - item["at"]) <= LavaRules.PATCH_HALF_M:
			_hurt(item, rover)


## One hit per hazard.
func _hurt(item: Dictionary, rover: RunRover) -> void:
	if item["hurt"]:
		return
	item["hurt"] = true
	rover.damage()
	Audio.sfx("impact")
	hit.emit(item)


## Where a bomb is thrown from.
func _origin(item: Dictionary) -> Vector3:
	if crater.is_valid():
		return crater.call(item["at"])
	return Vector3(-36.0, 22.0, -(float(item["at"]) + 60.0))


func _clear_views(item: Dictionary) -> void:
	_untrack(item)
	if item["view"] != null:
		item["view"].queue_free()
		item["view"] = null


func _untrack(item: Dictionary) -> void:
	for handle: int in item["tracks"]:
		HUD.untrack(handle)
	item["tracks"].clear()
