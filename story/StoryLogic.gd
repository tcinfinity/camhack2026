class_name StoryLogic
extends Node
## The StoryDirector's behaviour (CB-003 §7.2): story flags, chapters and the
## next goal. Chapters come from story/chapters.json and always start in order.
## Everything is kept in GameState.story, so SaveGame stores it.
##
## A chapter starts when all of its "needs" hold: "flag", "distance_m" (driven in
## total), "building" + "tier", "readiness" (a boss checklist). Its "on" map turns
## an event into a flag while it is the current chapter. Starting it sets
## "unlocked_<id>" for each of its "unlocks".
##
## Events: "landed", "run_finished" (once per run or dig), "building_built",
## "shipment_sent", "shipment_arrived", "boss_defeated". Each also sets the flag
## of the same name.

signal chapter_started(n: int)

const PATH := "res://story/chapters.json"

## The other systems, as Callables so tests can stand in for them.
var tier_of := func(id: String) -> int:
	var buildings := get_node_or_null("/root/Buildings")
	return buildings.tier(id) if buildings != null else 0
var ready_for := func(boss: String) -> bool:
	var bosses := get_node_or_null("/root/Bosses")
	if bosses == null:
		return false
	var items: Array = bosses.readiness(boss)
	return not items.is_empty() and items.all(func(i: Dictionary) -> bool: return i["done"])
var last_run := func() -> Dictionary:
	return {"kind": RunState.kind, "distance": RunState.distance}

var _data := {}


func chapters() -> Array:
	return _load().get("chapters", [])


## The chapter being played; 0 before the landing.
func chapter() -> int:
	return int(GameState.story.get("chapter", 0))


func flag(flag_name: String) -> bool:
	return bool(GameState.story.get(flag_name, false))


func set_flag(flag_name: String) -> void:
	GameState.story[flag_name] = true


func on_event(event: String) -> void:
	set_flag(event)
	if event == "run_finished":
		var run: Dictionary = last_run.call()
		GameState.story["distance_m"] = float(GameState.story.get("distance_m", 0.0)) + float(run["distance"])
		if run["kind"] == "story":
			set_flag("story_run_done")
	var current := _entry(chapter())
	if current.get("on", {}).has(event):
		set_flag(current["on"][event])
	_advance()


## "NEXT: build the Armoury"; "" once the story is over.
func next_goal() -> String:
	var next := _entry(chapter() + 1)
	if not next.is_empty():
		return next["goal"]
	var finale: Dictionary = _load().get("finale", {})
	return "" if flag(finale.get("done_flag", "")) else str(finale.get("goal", ""))


func _advance() -> void:
	var next := _entry(chapter() + 1)
	while not next.is_empty() and _holds(next.get("needs", {})):
		var n := int(next["n"])
		GameState.story["chapter"] = n
		for id: String in next.get("unlocks", []):
			set_flag("unlocked_" + id)
		chapter_started.emit(n)
		next = _entry(n + 1)


func _holds(needs: Dictionary) -> bool:
	if needs.has("flag") and not flag(needs["flag"]):
		return false
	if needs.has("distance_m") and float(GameState.story.get("distance_m", 0.0)) < float(needs["distance_m"]):
		return false
	if needs.has("building") and int(tier_of.call(needs["building"])) < int(needs.get("tier", 1)):
		return false
	return not needs.has("readiness") or bool(ready_for.call(needs["readiness"]))


func _entry(n: int) -> Dictionary:
	for c: Dictionary in chapters():
		if int(c["n"]) == n:
			return c
	return {}


func _load() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if parsed is Dictionary:
			_data = parsed
		else:
			push_error("StoryLogic: %s is not a JSON object" % PATH)
	return _data
