extends RefCounted
## The UPGRADES tab's graph, without its drawing: a node per building tier,
## chassis and module, what joins them, and buying one. Buildings and Loadout
## stay the authority on what is open and what it costs.
##
## A node: {key, id, kind: "building" | "item", tier (building), table (item),
##  column, level (the column tier an item hangs under, 0 for none), name, title,
##  state: "owned" | "building" | "available" | "locked" | "hidden",
##  affordable, cost, unlocks, reasons, gate: "" | "earth" | "story", gate_met}
## Keys are "workshop:2" and "item:hauler". A building the story has not opened
## (Buildings.options() leaves it out) is "hidden": a "?" that says nothing, as
## is everything that needs it.

## Left to right. "kit" holds what needs no building; neighbours are chosen so
## the cross-links stay short.
const COLUMNS: Array[String] = ["kit", "workshop", "command_hab", "comms_array", "optics_lab",
		"sensor_mast", "armoury", "water_plant", "return_launcher", "refinery", "defence_grid", "greenhouse"]
const NUMERALS: Array[String] = ["I", "II", "III", "IV"]
const HIDDEN_HINT := "Not discovered yet"


## key -> node, column by column, top to bottom.
static func nodes() -> Dictionary:
	var out := {}
	for column: String in COLUMNS:
		for i in _tiers(column).size():
			out["%s:%d" % [column, i + 1]] = _building(column, i + 1)
		for table: String in ["chassis", "modules"]:
			for id: String in Loadout.table(table):
				if _column_of(table, id) == column:
					out["item:" + id] = _item(table, id)
	return out


## [{from, to, cross}]: a column's own spine and branches, then (cross) the
## requirements that reach in from another column.
static func edges() -> Array:
	var out := []
	for id: String in Buildings.ids():
		var tiers := _tiers(id)
		for i in tiers.size():
			var key := "%s:%d" % [id, i + 1]
			if i > 0:
				out.append({"from": "%s:%d" % [id, i], "to": key, "cross": false})
			var requires: Dictionary = tiers[i].get("requires", {})
			for other: String in requires:
				out.append({"from": "%s:%d" % [other, int(requires[other])], "to": key, "cross": true})
	for table: String in ["chassis", "modules"]:
		for id: String in Loadout.table(table):
			var requires: Dictionary = Loadout.table(table)[id].get("requires", {})
			for other: String in requires:
				out.append({"from": "%s:%d" % [other, int(requires[other])], "to": "item:" + id,
						"cross": other != _column_of(table, id)})
	return out


## Builds the tier or buys the item `key` names. False (nothing taken) unless it
## is available and paid for.
static func buy(key: String) -> bool:
	var node: Dictionary = nodes().get(key, {})
	if node.get("state", "") != "available" or not node["affordable"]:
		return false
	var id: String = node["id"]
	if node["kind"] == "building":
		Buildings.build(id)
		return true
	# Loadout.buy() pays for the selection, so it is this item alone for a moment.
	var picks := Loadout.to_dict()
	Loadout.from_dict({"chassis": id} if node["table"] == "chassis" else {"modules": [id]})
	var bought := Loadout.buy()
	Loadout.from_dict(picks)
	return bought


## True while the story keeps `id` off the build menu.
static func hidden(id: String) -> bool:
	var first: Dictionary = _tiers(id)[0] if not _tiers(id).is_empty() else {}
	var placed: bool = Buildings.tier(id) > 0 or GameState.story.get(Buildings.PENDING, {}).has(id)
	return not placed and first.has("flag") and not StoryDirector.flag(first["flag"])


static func _tiers(id: String) -> Array:
	return Buildings.info(id).get("tiers", [])


static func _column_of(table: String, id: String) -> String:
	var requires: Dictionary = Loadout.table(table)[id].get("requires", {})
	return "kit" if requires.is_empty() else str(requires.keys()[0])


static func _blank(key: String, id: String, kind: String, column: String, level: int) -> Dictionary:
	return {"key": key, "id": id, "kind": kind, "column": column, "level": level, "name": "?", "title": "?",
			"state": "hidden", "affordable": false, "cost": {}, "unlocks": "",
			"reasons": PackedStringArray([HIDDEN_HINT]), "gate": "", "gate_met": false}


static func _building(id: String, tier: int) -> Dictionary:
	var node := _blank("%s:%d" % [id, tier], id, "building", id, tier)
	node["tier"] = tier
	if hidden(id):
		return node
	var spec: Dictionary = _tiers(id)[tier - 1]
	var title: String = Buildings.info(id)["name"]
	var single := _tiers(id).size() == 1
	node.merge({"title": title, "name": title if single else "%s %s" % [title, NUMERALS[tier - 1]],
			"cost": spec.get("cost", {}), "unlocks": str(spec.get("unlocks", "")),
			"reasons": PackedStringArray()}, true)
	if spec.has("flag"):
		node["gate"] = "earth" if str(spec.get("flag_text", "")).begins_with("Earth") else "story"
		node["gate_met"] = StoryDirector.flag(spec["flag"])
	var built := Buildings.tier(id)
	if tier <= built:
		node["state"] = "owned"
		return node
	if tier == built + 1 and GameState.story.get(Buildings.PENDING, {}).has(id):
		node["state"] = "building"
		return node
	var reasons := PackedStringArray()
	if tier > built + 1:
		reasons.append("Needs %s tier %d" % [title, tier - 1])
	var needs := Buildings.requirement(spec.get("requires", {}))
	if needs != "":
		reasons.append(needs)
	if node["gate"] != "" and not node["gate_met"]:
		reasons.append("Needs " + str(spec.get("flag_text", spec["flag"])))
	var affordable := false
	if reasons.is_empty():
		var check := Buildings.can_build(id)
		affordable = check["ok"]
		if not check["ok"] and check["reason"] != "Not enough resources":
			reasons.append(check["reason"])  # no free plot
	node["reasons"] = reasons
	node["affordable"] = affordable
	node["state"] = "available" if reasons.is_empty() else "locked"
	return node


static func _item(table: String, id: String) -> Dictionary:
	var entry: Dictionary = Loadout.table(table)[id]
	var requires: Dictionary = entry.get("requires", {})
	var column := _column_of(table, id)
	var level := 0 if requires.is_empty() else int(requires[column])
	var node := _blank("item:" + id, id, "item", column, level)
	node["table"] = table
	if not Loadout.owns(id):
		for other: String in requires:
			if hidden(other):
				return node
	var needs := Buildings.requirement(requires)
	var cost: Dictionary = entry.get("cost", {})
	node.merge({"name": entry["name"], "title": entry["name"], "cost": cost, "unlocks": _about(table, entry),
			"reasons": PackedStringArray(), "affordable": Economy.can_afford(cost)}, true)
	if Loadout.owns(id):
		node["state"] = "owned"
	elif needs != "":
		node["state"] = "locked"
		node["reasons"] = PackedStringArray([needs])
		node["affordable"] = false
	else:
		node["state"] = "available"
	return node


static func _about(table: String, entry: Dictionary) -> String:
	var stats: Dictionary = entry.get("stats", {})
	if table == "chassis":
		return "Rover chassis: hull %d, cargo %d, battery %d" % [stats["hull"], stats["cargo"], stats["battery"]]
	if entry.get("weapon", false):
		return "Rover weapon for surface runs"
	var parts := PackedStringArray()
	for stat: String in stats:
		var line: String = LoadoutScreen.BONUS_TEXT.get(stat, stat)
		parts.append(line % int(stats[stat]) if "%d" in line else line)
	return "Rover module: " + ", ".join(parts)
