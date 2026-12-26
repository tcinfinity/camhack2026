extends RefCounted
## What the hub's goal card says: the current goal (StoryDirector.next_goal())
## and the steps to it, worked out from what the story waits for, Buildings,
## Shipments and the stores. Written words: story/goals.json.
##
## A step: {"title", "where" (what to click), "done", "costs" ([{id, need,
## have}]), "note" (what is short and where to get it), and where there is
## somewhere to show: "tab" (a hub page) and "plot" (on the BASE page)}.

const CHAPTERS := "res://story/chapters.json"
const WORDS := "res://story/goals.json"
const Sieve := preload("res://data/Sieve.gd")
const SHARDS := "echo_shards"

static var _files := {}  # path -> parsed, read once


## {"key", "title"} of the goal, {} once the story is over. Keys: "chapter:N"
## (what starts chapter N), "arm:build", "arm:fit" and "finale".
static func current() -> Dictionary:
	var goal := StoryDirector.next_goal()
	if goal == "":
		return {}
	return {"key": _key_of(goal), "title": _capital(goal.trim_prefix("NEXT: "))}


## The arm goal is looked at first: it shares its words with a chapter's.
static func _key_of(goal: String) -> String:
	var data := _json(CHAPTERS)
	var after: Dictionary = data.get("after_chase", {})
	for id: String in after:
		if after[id] == goal and _arming():
			return "arm:" + id
	for chapter: Dictionary in data.get("chapters", []):
		if chapter["goal"] == goal:
			return "chapter:%d" % int(chapter["n"])
	return "finale"


## True once what goal `key` asked for has happened.
static func done(key: String) -> bool:
	match key:
		"arm:build":
			return Buildings.tier("armoury") >= 1
		"arm:fit":
			return StoryDirector.flag("echo_armed") or not Loadout.fitted_weapons().is_empty()
		"finale":
			return StoryDirector.flag("silence_defeated")
	return StoryDirector.flag("landed") and GameState.chapter >= int(key.get_slice(":", 1))


## The steps to goal `key`, in order, done ones included.
static func steps(key: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	match key:
		"arm:build":
			_build(out, "armoury", 1)
		"arm:fit":
			_build(out, "armoury", 1)
			_fit_weapon(out, "rover_cannon")
		"finale":
			_written(out, "finale")
		_:
			_chapter(out, int(key.get_slice(":", 1)))
	if done(key):
		for step in out:
			step["done"] = true
	return out


## The first step still to do, {} if none.
static func next_step(key: String) -> Dictionary:
	for step in steps(key):
		if not step["done"]:
			return step
	return {}


## Where to get `resource` with the sites open now.
static func source(resource: String) -> String:
	if resource == SHARDS:
		return "beat an Echo on a surface run"
	var sites := SiteCatalog.all()
	for layer: String in ["surface", "dig"]:
		var best := ""
		var most := 0.0
		for site: Dictionary in sites:
			var amount := float(Sieve.yields(site["id"], layer).get(resource, 0.0))
			if amount > most and GameState.site_state(site["id"]) in ["available", "explored"]:
				best = site["name"]
				most = amount
		if best != "":
			return "%s at %s" % ["surface run" if layer == "surface" else "deep dig", best]
	for site: Dictionary in sites:
		if resource in site["surface"] or resource in site["dig"]:
			return "open %s first (%s)" % [site["name"], str(site.get("unlock", "")).to_lower()]
	return "keep exploring"


static func _chapter(out: Array[Dictionary], n: int) -> void:
	var entry := {}
	for chapter: Dictionary in StoryDirector.chapters():
		if int(chapter["n"]) == n:
			entry = chapter
	var needs: Dictionary = entry.get("needs", {})
	if needs.is_empty():
		_written(out, "land")
	if needs.has("distance_m"):
		_written(out, "distance")
		out[-1]["note"] = "%.1f of %.1f km driven so far." % [
				float(GameState.story.get("distance_m", 0.0)) / 1000.0, float(needs["distance_m"]) / 1000.0]
	if needs.get("flag", "") == "shipment_sent":
		_canister(out)
	elif needs.has("flag"):
		_written(out, needs["flag"])
	if needs.has("building"):
		_build(out, needs["building"], int(needs.get("tier", 1)))
	if needs.has("readiness"):
		_readiness(out, needs["readiness"])


static func _written(out: Array[Dictionary], id: String) -> void:
	for words: Dictionary in _json(WORDS).get(id, []):
		out.append(_step(words["title"], words["where"], false, words.get("tab", "")))


## Return Launcher, propellant, a payload, LAUNCH.
static func _canister(out: Array[Dictionary]) -> void:
	_build(out, "return_launcher", 1)
	var launcher := Buildings.tier("return_launcher") >= 1
	var need := int(Shipments.data()["propellant"])
	var fuelled := GameState.propellant >= need
	var recipes := WaterPlant.recipes()
	var from := out.size()
	_build(out, "water_plant", int(recipes["electrolysis"]["tier"]))
	if fuelled:
		for i in range(from, out.size()):
			out[i]["done"] = true
	var fuel := _step("Make %d propellant" % need,
			"Finish a run or dig with ice in stores: the Water Plant makes it by itself", fuelled)
	if not fuelled:
		_price(fuel, {"ice": _ice_for(need - GameState.propellant, recipes)})
	out.append(fuel)
	var recipe := _payload()
	var send := _step("Send a canister home", "On the Logistics tab, press Launch next to %s"
			% Shipments.data()["recipes"][recipe]["name"], false, "logistics" if launcher else "")
	_price(send, Shipments.payload_for(recipe))
	out.append(send)


## Ice that melts into the water `propellant` takes, less the water in store.
static func _ice_for(propellant: int, recipes: Dictionary) -> int:
	var split: Dictionary = recipes["electrolysis"]
	var melt: Dictionary = recipes["melt"]
	var water := ceili(float(propellant) / int(split["out"]["propellant"])) * int(split["in"]["water"])
	var short := maxi(water - GameState.water, 0)
	return ceili(float(short) / int(melt["out"]["water"])) * int(melt["in"]["ice"])


## The recipe Earth takes now that is closest to being in the stores.
static func _payload() -> String:
	var best := ""
	var score := INF
	var all: Dictionary = Shipments.data()["recipes"]
	for id: String in all:
		var spec: Dictionary = all[id]
		if spec.has("requires_flag") and not StoryDirector.flag(spec["requires_flag"]):
			continue
		if spec.get("once", false) and StoryDirector.flag(id):
			continue
		var total := 0.0
		for r: String in spec["cost"]:
			total += int(spec["cost"][r]) + 1000.0 * maxi(int(spec["cost"][r]) - Economy.amount(r), 0)
		if total < score:
			best = id
			score = total
	return best


## Every step to building `id` at `tier`, what it needs first included.
static func _build(out: Array[Dictionary], id: String, tier: int) -> void:
	var spec := Buildings.info(id)
	var built := Buildings.tier(id)
	var called: String = spec["name"]
	if built >= tier:
		_add(out, _step(_build_title(called, tier), "Done", true))
		return
	if not Buildings.open():
		_add(out, _step("Open the base: bring lumenite up",
				"On the Globe tab, open a site and choose Deep dig (a surface run there finds the deposit)", false, "globe"))
	for t in range(built + 1, tier + 1):
		var level: Dictionary = spec["tiers"][t - 1]
		var requires: Dictionary = level.get("requires", {})
		for other: String in requires:
			_build(out, other, int(requires[other]))
		_gate(out, level)
		if t == 1 and Buildings.can_build(id)["reason"].begins_with("No free plot"):
			_build(out, Buildings.HAB, Buildings.tier(Buildings.HAB) + 1)
		var plot := _plot_for(id)
		var where := "On the Base tab, point at an empty plot, press Build and pick %s" % called if t == 1 \
				else "On the Base tab, point at the %s and press Upgrade" % called
		var step := _step(_build_title(called, t), where, false, "base", plot)
		if Buildings.pending().any(func(p: Dictionary) -> bool: return p["id"] == id and p["tier"] == t):
			step["where"] = "Under construction: finish a run or dig"
		else:
			_price(step, level.get("cost", {}))
		_add(out, step)


static func _build_title(called: String, tier: int) -> String:
	return "Build the %s" % called if tier == 1 else "Upgrade the %s to tier %d" % [called, tier]


## A tier that waits for an Earth shipment or for the story.
static func _gate(out: Array[Dictionary], level: Dictionary) -> void:
	var flag := str(level.get("flag", ""))
	if flag == "" or StoryDirector.flag(flag):
		return
	if Shipments.data()["recipes"].has(flag):
		var name: String = Shipments.data()["recipes"][flag]["name"]
		var step := _step("Get the %s from Earth" % name.to_lower(), "On the Logistics tab, press Launch next to %s" % name,
				false, "logistics" if Buildings.tier("return_launcher") >= 1 else "")
		_price(step, Shipments.payload_for(flag))
		_add(out, step)
	else:
		_add(out, _step("Wait for %s" % level.get("flag_text", flag), "Follow the story's goals until then"))


static func _fit_weapon(out: Array[Dictionary], module: String) -> void:
	var spec: Dictionary = Loadout.table("modules")[module]
	var step := _step("Fit the %s and launch" % spec["name"],
			"On the Loadout tab, pick %s and press Launch" % spec["name"], false, "loadout")
	_price(step, spec.get("cost", {}))
	out.append(step)


static func _readiness(out: Array[Dictionary], boss: String) -> void:
	var how: Dictionary = _json(WORDS).get("readiness", {})
	for item: Dictionary in Bosses.readiness(boss):
		var where := "See the readiness list on the Globe tab"
		for start: String in how:
			if start in str(item["item"]):
				where = how[start]
		out.append(_step(item["item"], where, item["done"]))


## The plot to light for `id`: where it stands, else a free one that takes it.
static func _plot_for(id: String) -> String:
	if Buildings.on_plot(Buildings.plot_of(id)) == id:
		return Buildings.plot_of(id)
	for plot: String in [id] + Buildings.ids():
		if id in Buildings.options(plot):
			return plot
	return ""


## Sets the step's costs against the stores, and the note on what is short.
static func _price(step: Dictionary, cost: Dictionary) -> void:
	var short := PackedStringArray()
	for r: String in cost:
		var need := int(cost[r])
		if need <= 0:
			continue
		var have := GameState.echo_shards if r == SHARDS else Economy.amount(r)
		step["costs"].append({"id": r, "need": need, "have": have})
		if have < need:
			var called := "echo shards" if r == SHARDS else str(Economy.NAMES[r]).to_lower()
			short.append("Short %d %s: %s." % [need - have, called, source(r)])
	step["note"] = " ".join(short)


static func _step(title: String, where: String, is_done := false, tab := "", plot := "") -> Dictionary:
	var step := {"title": title, "where": where, "done": is_done, "costs": [], "note": ""}
	if tab != "" and not is_done:
		step["tab"] = tab
		if plot != "":
			step["plot"] = plot
	return step


## Appends unless the same step is there already (two things can need one building).
static func _add(out: Array[Dictionary], step: Dictionary) -> void:
	if not out.any(func(s: Dictionary) -> bool: return s["title"] == step["title"]):
		out.append(step)


static func _capital(line: String) -> String:
	return line.left(1).to_upper() + line.substr(1)


static func _arming() -> bool:
	return StoryDirector.flag("chase_finished") and not StoryDirector.flag("echo_armed") \
			and Loadout.fitted_weapons().is_empty()


static func _json(path: String) -> Dictionary:
	if not _files.has(path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		_files[path] = parsed if parsed is Dictionary else {}
	return _files[path]
