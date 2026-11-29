extends Node
## Chapters and story flags (CB-003 §7). Owner: WS-3. Chapters come from
## story/chapters.json and always start in order. The chapter is GameState.chapter
## and everything else is GameState.story, so SaveGame stores it all.
##
## Chapter 1 starts on "landed". A later one starts when all of its "needs" hold: "flag", "distance_m" (driven in
## total), "building" + "tier", "readiness" (a boss checklist). Its "on" map turns
## an event into a flag while it is the current chapter. Starting it sets
## "unlocked_<id>" for each of its "unlocks", and each flag in its "sets".
##
## Events: "landed", "run_finished" (once per run or dig), "building_built",
## "shipment_sent", "shipment_arrived", "boss_defeated". Each also sets the flag
## of the same name, and a finished dig sets "dig_done".
##
## A chapter's "cutscene" plays once at the hub, unless its "unless" flag is set
## by then. Its "beats" ([{"cutscene", "needs"}]) are more of them, each once the
## chapter has started and its own "needs" hold.

signal chapter_started(n: int)

const PATH := "res://story/chapters.json"

## The other systems, as Callables so tests can stand in for them.
var tier_of := func(id: String) -> int: return Buildings.tier(id)
var ready_for := func(boss: String) -> bool:
	var items: Array = Bosses.readiness(boss)
	return not items.is_empty() and items.all(func(i: Dictionary) -> bool: return i["done"])
var last_run := func() -> Dictionary:
	return {"kind": RunState.kind, "distance": RunState.distance}

var _data := {}


func chapters() -> Array:
	return _load().get("chapters", [])


func flag(flag_name: String) -> bool:
	return bool(GameState.story.get(flag_name, false))


func set_flag(flag_name: String) -> void:
	GameState.story[flag_name] = true


## Game events, e.g. "run_finished", "building_built", "boss_defeated".
func on_event(event_name: String) -> void:
	var first_landing := event_name == "landed" and not flag("landed")
	set_flag(event_name)
	if event_name == "run_finished":
		var run: Dictionary = last_run.call()
		GameState.story["distance_m"] = float(GameState.story.get("distance_m", 0.0)) + float(run["distance"])
		# the hub flow drives "prospect"; "story" counts as a surface run too
		set_flag("dig_done" if run["kind"] == "dig" else "surface_run_done")
	var current := _entry(GameState.chapter)
	if current.get("on", {}).has(event_name):
		set_flag(current["on"][event_name])
	if first_landing:
		_start(_entry(1))
	_advance()


## Cutscenes of the chapters started so far that have a file and have not been
## seen, in story order. The hub plays them.
func unseen_cutscenes() -> Array[String]:
	var out: Array[String] = []
	for c: Dictionary in chapters():
		if int(c["n"]) > GameState.chapter:
			continue
		var ids: Array = [] if flag(c.get("unless", "")) else [c.get("cutscene", "")]
		for beat: Dictionary in c.get("beats", []):
			if _holds(beat.get("needs", {})):
				ids.append(beat["cutscene"])
		for id: String in ids:
			if id != "" and not flag("seen_cutscene_" + id) \
					and FileAccess.file_exists(CutsceneScript.DIR + id + ".json"):
				out.append(id)
	return out


## The hub's "NEXT: build the Armoury"; "" once the story is over.
func next_goal() -> String:
	var next := _entry(GameState.chapter + 1 if flag("landed") else 1)
	if not next.is_empty():
		return next["goal"]
	var finale: Dictionary = _load().get("finale", {})
	return "" if flag(finale.get("done_flag", "")) else str(finale.get("goal", ""))


func _advance() -> void:
	if not flag("landed"):
		return
	var next := _entry(GameState.chapter + 1)
	while not next.is_empty() and _holds(next.get("needs", {})):
		_start(next)
		next = _entry(GameState.chapter + 1)


func _start(entry: Dictionary) -> void:
	var n := int(entry["n"])
	GameState.chapter = n
	for id: String in entry.get("unlocks", []):
		set_flag("unlocked_" + id)
	for gift: String in entry.get("sets", []):
		set_flag(gift)
	chapter_started.emit(n)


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
			push_error("StoryDirector: %s is not a JSON object" % PATH)
	return _data
