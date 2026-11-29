extends Node
## The full-game soak (CB-005): normal play from New Game to the epilogue, played
## by the real flow. Main adds this under `--full --autoplay`; the missions fly
## themselves as in the demo soak, and this makes the choices a player would make
## at the hub, the loadout and in a run, through the same buttons and commands.
##
## Run:  tools/godot.sh --headless --fixed-fps 60 --path . -- --full --autoplay --soak
##       add --keep-going to report every missing step instead of the first.
## Prints `FULL run <n>` after each run, dig or chase, `FULL milestone <id>` the
## first time the game does something that pacing is judged by, `FULL step <id> game <s> runs <n>` as each step of the arc is reached
## and `FULL MISSING <id>: <why>` for one that does not exist or cannot be
## reached. Exit code 0: the whole arc played; 2: something is missing.
## Nothing is ever granted: a step counts only when the game itself did it.
## Besides the arc it leaves one dig running in the background and later one
## repeating (#308): each report must pay into the stores and show on the hub.
## Prints `FULL autodig_single ok …` and `FULL autodig_repeat ok …`.

const Sieve := preload("res://data/Sieve.gd")

## CB-005's arc, in order: [id, runs allowed once it is the next thing to do].
## The allowances are wide: they catch what can never happen, not slow pacing.
const ARC: Array[Array] = [
	["new_game", 0], ["launch", 0], ["landing", 0], ["base_arrival", 0],
	["first_run_teaching", 1], ["first_run_iron_only", 1], ["cave_entrance", 1],
	["first_dig", 4], ["lumenite", 2], ["first_upgrade", 30], ["second_site", 30],
	["new_ore", 10], ["echo_chase", 30], ["weapons", 50], ["miniboss", 20],
	["earth_shipment", 60], ["earth_arsenal", 30], ["final_boss", 120], ["epilogue", 4],
]
## Parts of the arc this soak cannot judge; printed so nobody reads them as passed.
const NOT_CHECKED := "the cave-entrance art and line, how the first dig teaches, " \
		+ "runs getting slowly harder, Houston advising weapons after the chase, the final area's look"
## What the arc needs built, in the order the scripted player buys it, as soon as
## it can: [building, tier]. The later ones are what The Silence's readiness list
## asks for and what those stand on.
const SHOPPING: Array[Array] = [
	["optics_lab", 1], ["armoury", 1], ["water_plant", 1], ["water_plant", 2], ["return_launcher", 1],
	["workshop", 1], ["command_hab", 2], ["refinery", 1], ["sensor_mast", 1], ["sensor_mast", 2],
	["armoury", 2], ["water_plant", 3], ["armoury", 3], ["comms_array", 2], ["comms_array", 3],
	["command_hab", 3],
	# Workshop 3 makes a background dig repeat, so it waits for the single one.
	["workshop", 2], ["workshop", 3],
]
## Rarest first: the player goes where the rarest thing it lacks is richest.
const RARITY: Array[String] = ["solite", "areite", "vantrium", "lumenite", "ice", "iron"]
const FIND_BY_DRIVING := "ash_ridge"  # only a long drive turns it up
const HUNT_S := 240.0     # an outing that long, while looking for it
const BASIC_RESOURCES: Array[String] = ["iron", "ice", "lumenite", "rare"]
const WEAPON := "rover_cannon"
const LANCE := "tachyon_lance"  # The Silence asks for it fitted
const ARMOUR := "shield"
const DODGE_LEAD_S := 1.2  # a lane change lands this long before the boulder does
const RUN_S := 90.0       # game seconds before the scripted player calls RETURN
const TRACE := 0.25       # a yield per 10 units below this mostly sieves to nothing
const ICE_IN_STORE := 20    # enough to fill the tanks
const HUB_S := 1.0        # on the globe before acting
const LEAVE_S := 0.5       # on a dig before leaving it running (the pilot waits longer)
const AUTODIGS: Array[String] = ["autodig_single", "autodig_repeat"]
## DigState.MOVES, not named here: naming the dig model leaks it at exit (AutoDig).
const MOVES: Array[String] = ["north", "east", "south", "west"]
const DIG_PILOT := "res://missions/dig/DigPilot.gd"
const DIG_REPORT := "res://scenes/DigReport.gd"
const STALL_S := 900.0    # one screen this long is a dead end

var keep_going := false
var quiet := false        # tests: collect lines without printing
var main: Node            # Main; null in tests

var lines: Array[String] = []
var reached: Array[String] = []
var missing := {}         # step id -> why
var exit_code := -1       # set once the soak is over

var _at := 0
var _runs := 0            # runs, digs and chases since the step became current
var _total_runs := 0
var _noted := {}          # milestone id -> true
var _dry := {}            # site -> true once a dig there brought nothing home
var _lessons := 0         # teaching pauses in the current run
var _first_site := ""
var _step := ""
var _step_t := 0.0
var _run_t := 0.0
var _return_sent := false
var _dodged := {}          # ids of the miniboss's throws already answered
var _hub_done := false
var _t := 0.0
var _autodig := {}      # autodig id -> {site, state: "started" | "paid" | "ok" | "missing", report}
var _stores := {}       # Economy as the mission under way began
var _leave_tried := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # teaching and cutscenes pause the tree
	keep_going = GameState.has_arg("--keep-going")
	HUD.teach_done.connect(on_lesson)
	main.step_changed.connect(func(to: String) -> void: on_step(_step, to))
	_say("FULL not checked: " + NOT_CHECKED)


## The step the soak is working toward; "" once the arc is done.
func current() -> String:
	return str(ARC[_at][0]) if _at < ARC.size() else ""


func budget(id: String) -> int:
	for entry in ARC:
		if entry[0] == id:
			return int(entry[1])
	return 0


## Tests: start part way down the arc.
func skip_to(id: String) -> void:
	while current() != id and current() != "":
		_at += 1
	_runs = 0


func on_lesson(_element_id: String) -> void:
	_lessons += 1


## Main moved from one screen to the next.
func on_step(from: String, to: String) -> void:
	if exit_code >= 0:
		return
	_step = to
	if to == "run":
		_lessons = 0  # the launch teaches too
	_step_t = 0.0
	_run_t = 0.0
	_return_sent = false
	_dodged = {}
	_hub_done = false
	_leave_tried = false
	if from in ["run", "dig"]:
		autodig_report(GameState.story.get(AutoDig.REPORTS, []), _stores)
	if to in ["run", "dig"]:
		_stores = Economy.inventory()
	if exit_code >= 0:
		return
	if from in ["run", "dig", "chase", "silence"]:
		_runs += 1
		_total_runs += 1
		_say_run(from)
	var dug: Dictionary = GameState.results.get("dig", {})
	if from == "dig" and dug.get("ore", 1) == 0 and not dug.get("background", false):
		_dry[str(dug.get("site_id", ""))] = true
	if from == "run" and _first_site == "":
		_first_site = str(GameState.results.get("run", {}).get("site_id", ""))
	_note_milestones()
	while current() != "" and exit_code < 0:
		var verdict := _judge(current(), from, to)
		if verdict == "ok":
			reached.append(current())
			_say("FULL step %s game %.1f s runs %d" % [current(), _game_t(), _total_runs])
		elif verdict == "" and _runs > budget(current()) and budget(current()) > 0:
			verdict = "not reached in %d runs: %s" % [budget(current()), _why(current())]
		if verdict == "":
			break
		if verdict != "ok":
			missing[current()] = verdict
			_say("FULL MISSING %s: %s" % [current(), verdict])
			if not keep_going:
				_finish()
				return
		_at += 1
		_runs = 0
	if current() == "" and exit_code < 0:
		_finish()


## "ok", "" (not yet) or why the step cannot happen.
func _judge(id: String, from: String, to: String) -> String:
	var result: Dictionary = GameState.results.get(from, {})
	match id:
		"new_game":
			return _ok(to == "launch")
		"launch", "landing":
			if from != id:
				return ""
			return "skipped" if result.get("skipped", false) else "ok"
		"base_arrival":
			if from == "landing" and to == "globe":
				return "the landing goes straight to the hub"
			return _ok(from == "arrival")
		"first_run_teaching":
			if from != "run":
				return ""
			return "ok" if _lessons > 0 else "the first surface run pauses to teach nothing (no HUD.teach)"
		"first_run_iron_only":
			if from != "results:run":
				return ""
			var other := Economy.RESOURCES.filter(func(r: String) -> bool: return r != "iron" and Economy.amount(r) > 0)
			return "ok" if other.is_empty() else "the first run also paid %s" % ", ".join(other)
		"cave_entrance":
			if to == "dig":
				return "ok"
			return "the first run returns to the hub, not to a cave entrance and the first dig" if to == "globe" else ""
		"first_dig":
			return _ok(from == "dig" and result.get("reason", "") == "returned")
		"lumenite":
			return _ok(from == "results:dig" and Economy.amount("lumenite") > 0)
		"first_upgrade":
			return _ok(Buildings.tier("optics_lab") >= 1)
		"second_site":
			var site := str(GameState.results.get("run", {}).get("site_id", ""))
			return _ok(from == "results:run" and site != "" and site != _first_site)
		"new_ore":
			return _ok(Economy.RESOURCES.any(func(r: String) -> bool:
				return r not in BASIC_RESOURCES and Economy.amount(r) > 0))
		"echo_chase":
			return _ok(StoryDirector.flag("chase_won"))
		"weapons":
			return _ok(from == "run" and WEAPON in Loadout.modules)
		"miniboss":
			return _ok(StoryDirector.flag("boss_defeated"))
		"earth_shipment":
			return _ok(StoryDirector.flag("shipment_arrived"))
		"earth_arsenal":
			return _ok(Shipments.missiles() > 0)
		"final_boss":
			return _ok(StoryDirector.flag("silence_defeated"))
		"epilogue":
			return _ok(StoryDirector.flag("seen_cutscene_epilogue"))
	return "unknown step"


## Why a step that ran out of runs never happened, from the game's own state.
func _why(id: String) -> String:
	var parts := PackedStringArray()
	for item: Array in _shopping():
		var check := Buildings.can_build(item[0])
		parts.append("%s tier %d: %s" % [Buildings.info(item[0]).get("name", item[0]), item[1], check["reason"]])
	match id:
		"second_site":
			parts.append("open sites: %s" % ", ".join(_open_sites()))
		"new_ore":
			parts.append("no resource beyond %s is ever paid" % ", ".join(BASIC_RESOURCES))
		"echo_chase":
			parts.append("the hub's chase opens at chapter 3; chapter %d, %.0f m driven"
					% [GameState.chapter, float(GameState.story.get("distance_m", 0.0))])
		"miniboss":
			parts.append("no miniboss was driven off (it waits on runs once the chase is over)")
		"earth_shipment":
			for recipe: String in Shipments.data()["recipes"]:
				parts.append("%s: %s" % [recipe, Shipments.can_send(Shipments.payload_for(recipe))["reason"]])
		"earth_arsenal":
			parts.append("earth_missiles: %s" % Shipments.can_send(Shipments.payload_for("earth_missiles"))["reason"])
		"final_boss":
			parts.append("background digs not yet seen to pay: %s" % ", ".join(autodig_outstanding()))
			parts.append("final fight not won; chapter %d, Command Hab %d, Ash Ridge %s; unmet: %s" % [GameState.chapter,
					Buildings.tier("command_hab"), GameState.site_state(FIND_BY_DRIVING),
					", ".join(Bosses.readiness(Bosses.FINAL).filter(func(i: Dictionary) -> bool:
						return not i["done"]).map(func(i: Dictionary) -> String: return i["item"]))])
		"epilogue":
			parts.append("the epilogue only follows the final fight")
	parts.append("stores %s, propellant %d" % [Economy.inventory(), GameState.propellant])
	return "; ".join(parts)


## What the scripted player does on the globe: {"do": "build" | "ship" | "chase"
## | "silence" | "launch", …}.
func plan_hub() -> Dictionary:
	for item: Array in _shopping():
		if Buildings.can_build(item[0])["ok"]:
			return {"do": "build", "id": item[0]}
	if Globe._chase_open():
		return {"do": "chase"}
	for recipe in wanted_shipments():
		if Shipments.can_send(Shipments.payload_for(recipe))["ok"]:
			return {"do": "ship", "id": recipe}
	if autodig_outstanding().is_empty() and Globe.silence_on_globe() \
			and Bosses.can_fit_out(Bosses.FINAL) and _can_arm_for_the_end():
		return {"do": "silence"}
	var trip := _pick_trip()
	return {"do": "launch", "site": trip[0], "kind": trip[1]}


## The background dig to start at the next dig, or "": a single one once
## programs are unlocked, then a repeating one once the base allows that.
func auto_due() -> String:
	if not _autodig.has(AUTODIGS[0]):
		return AUTODIGS[0] if Buildings.unlocked("autonomy") else ""
	if _autodig[AUTODIGS[0]]["state"] == "ok" and not _autodig.has(AUTODIGS[1]) and Buildings.unlocked("auto_dig"):
		return AUTODIGS[1]
	return ""


## Those not yet seen to pay and show.
func autodig_outstanding() -> Array[String]:
	return AUTODIGS.filter(func(id: String) -> bool: return _autodig.get(id, {}).get("state", "") != "ok")


## The dig due has been left running at `site`.
func autodig_started(site: String) -> void:
	_autodig[auto_due()] = {"site": site, "state": "started"}


## A mission has ended: a dig left running must have reported, and what it says
## it paid must be in the stores (`before` is the stores as the mission began).
## Ice is not compared: the Water Plant takes some after every mission.
func autodig_report(reports: Array, before: Dictionary) -> void:
	for id: String in _autodig:
		var dig: Dictionary = _autodig[id]
		for report: Dictionary in reports:
			if dig["state"] != "started" or report["site_id"] != dig["site"]:
				continue
			var paid: Dictionary = report["res"]
			var short := paid.keys().filter(func(r: String) -> bool:
				return r != "ice" and Economy.amount(r) - int(before.get(r, 0)) < int(paid[r]))
			if report["lost"]:
				_autodig_failed(id, "the rover was lost: %s" % report["reason"])
			elif paid.is_empty():
				_autodig_failed(id, "the first trip brought nothing home")
			elif not short.is_empty():
				_autodig_failed(id, "the report says %s but the stores did not get the %s" % [paid, ", ".join(short)])
			elif report["running"] != (id == AUTODIGS[1]):
				_autodig_failed(id, "still running: %s" % report["running"])
			else:
				dig["state"] = "paid"
				dig["report"] = report.duplicate(true)


## The hub has been looked at: did it show the report of each dig that paid?
func autodig_hub_shows(shown: bool) -> void:
	for id: String in _autodig:
		var dig: Dictionary = _autodig[id]
		if dig["state"] != "paid":
			continue
		if shown:
			dig["state"] = "ok"
			_say("FULL %s ok at %s, paid %s, game %.1f s runs %d"
					% [id, dig["site"], dig["report"]["res"], _game_t(), _total_runs])
		else:
			_autodig_failed(id, "the hub does not show its report")


func _autodig_failed(id: String, why: String) -> void:
	_autodig[id]["state"] = "missing"
	missing[id] = why
	_say("FULL MISSING %s: %s" % [id, why])
	if not keep_going:
		_finish()


## The pilot's commands as blocks that do the same from the shaft. The final
## lift to the surface is left out: a rover left at the shaft is home.
static func program_for(ops: Array, heading: int) -> Array:
	var out: Array = []
	for op: Variant in ops:
		if op is Dictionary:
			if int(op["to"]) > 0:
				out.append({"op": "lift_to", "n": int(op["to"])})
		elif op in MOVES:
			var turn := posmod(MOVES.find(op) - heading, 4)
			heading = MOVES.find(op)
			for i in (2 if turn == 2 else mini(turn, 1)):
				out.append({"op": "turn_left" if turn == 3 else "turn_right"})
			if turn == 0 and not out.is_empty() and out[-1]["op"] == "forward":
				out[-1]["n"] += 1
			else:
				out.append({"op": "forward", "n": 1})
		else:
			out.append({"op": op})
	return out


## On the dig screen, as a player does it: write the way to the ore as a
## program, upload it and press RUN IN BACKGROUND.
func _leave_running() -> void:
	var dig: Mission = main.mission()
	if dig == null or not dig.has_method("leave_running"):
		return
	_leave_tried = true
	var world: RefCounted = dig.world()
	var program := program_for(load(DIG_PILOT).plan(world), world.heading)
	if not program.any(func(b: Dictionary) -> bool: return b["op"] == "extract"):
		return  # nothing in reach here: the pilot digs, and the shaft counts as dry
	var controls: Control = dig.controls()
	controls.set_mode("program")
	dig.editor().set_program(program)
	dig.editor().upload()
	for button: Button in controls.find_children("*", "Button", true, false):
		if button.text == "RUN IN BACKGROUND" and button.is_visible_in_tree() and not button.disabled:
			var site := RunState.site_id
			var id := auto_due()
			autodig_started(site)
			_say("FULL %s left at %s, %d blocks" % [id, site, program.size()])
			button.pressed.emit()
			if not AutoDig.status(site)["running"]:
				_autodig_failed(id, "RUN IN BACKGROUND left nothing running at %s" % site)
			return
	_autodig_failed(auto_due(), "the dig screen offers no RUN IN BACKGROUND")


## Looks for each paid dig's line in the hub's dig report.
func _read_dig_report() -> void:
	var globe := main.screen() as Globe
	if globe == null:
		return
	var report := globe.find_child("DigReport", true, false)
	var said: Array = [] if report == null else report.find_children("*", "Label", true, false) \
			.map(func(l: Label) -> String: return l.text)
	var unshown := _autodig.values().filter(func(d: Dictionary) -> bool:
		return d["state"] == "paid" and load(DIG_REPORT).line(d["report"]) not in said)
	autodig_hub_shows(unshown.is_empty())


func _say_run(kind: String) -> void:
	var result: Dictionary = GameState.results.get(kind, {})
	var stock := Economy.inventory()
	var held := PackedStringArray()
	for r: String in stock:
		if int(stock[r]) > 0:
			held.append("%s %d" % [r, stock[r]])
	_say("FULL run %d %s %s at %s: %.0f m, chapter %d, stores before sieving: %s" % [_total_runs, kind,
			result.get("reason", "-"), result.get("site_id", "-"), float(result.get("distance", 0.0)),
			GameState.chapter, ", ".join(held)])


## The first time each of these is true, in whatever order they happen.
func _note_milestones() -> void:
	var now := {
		"first_building": Buildings.tier("optics_lab") >= 1,
		"chase_open": GameState.chapter >= 3,
		"echo_chase": StoryDirector.flag("chase_won"),
		"armoury": Buildings.tier("armoury") >= 1,
		"return_launcher": Buildings.tier("return_launcher") >= 1,
		"shipment_sent": StoryDirector.flag("shipment_sent"),
		"shipment_arrived": StoryDirector.flag("shipment_arrived"),
		"miniboss": StoryDirector.flag("boss_defeated"),
		"earth_missiles": Shipments.missiles() > 0,
		"ash_ridge_open": GameState.site_state(FIND_BY_DRIVING) != "locked",
		"silence_site_open": GameState.chapter >= 7,
	}
	for id: String in now:
		if now[id] and not _noted.has(id):
			_noted[id] = true
			_say("FULL milestone %s game %.1f s runs %d" % [id, _game_t(), _total_runs])


## The first canister still to order, or "".
func next_shipment() -> String:
	var wanted := wanted_shipments()
	return "" if wanted.is_empty() else wanted[0]


## What Earth is still to send, in order, leaving out what is on its way. Until a
## canister has made the trip, funding; then what the readiness list asks for.
func wanted_shipments() -> Array[String]:
	var flying := Shipments.in_transit().map(func(f: Dictionary) -> String: return f["recipe"])
	var per_canister := int(Shipments.data()["recipes"]["earth_missiles"]["items"]["earth_missiles"])
	var wants := {
		"funding": not StoryDirector.flag("shipment_arrived"),
		"earth_missiles": Shipments.missiles() + flying.count("earth_missiles") * per_canister
				< Tuning.SILENCE_MISSILES_NEEDED,
		"relay_satellite": not StoryDirector.flag("relay_satellite"),
		"orbital_interceptor": EarthArsenal.owned("orbital_interceptor") == 0,
		"laser_array": EarthArsenal.owned("laser_array") == 0,
	}
	var out: Array[String] = []
	for id: String in wants:
		if wants[id] and (id == "earth_missiles" or id not in flying):
			out.append(id)
	return out


## The buildings the arc needs that do not stand yet. Those
## past the Return Launcher wait until it stands, so they do not eat its iron.
func _shopping() -> Array:
	var core := SHOPPING.find(["return_launcher", 1]) + 1
	var list := SHOPPING if Buildings.tier("return_launcher") >= 1 else SHOPPING.slice(0, core)
	if _autodig.get(AUTODIGS[0], {}).get("state", "") != "ok":
		list = list.filter(func(item: Array) -> bool: return item[0] != "workshop" or int(item[1]) == 1)
	return list.filter(func(item: Array) -> bool:
		return Buildings.tier(item[0]) < int(item[1]))


## Ash Ridge is still unknown and the laser array, which needs it, unsent.
func hunting() -> bool:
	return GameState.site_state(FIND_BY_DRIVING) == "locked" and Buildings.tier("return_launcher") >= 1 \
			and EarthArsenal.owned("laser_array") == 0


func run_seconds() -> float:
	return HUNT_S if hunting() else RUN_S


## The lance and shield are fitted, or can be paid for.
func _can_arm_for_the_end() -> bool:
	var cost := {}
	for id: String in [LANCE, ARMOUR]:
		if id not in Loadout.modules and not Loadout.owns(id):
			var price: Dictionary = Loadout.table("modules")[id]["cost"]
			for r: String in price:
				cost[r] = int(cost.get(r, 0)) + int(price[r])
	return Economy.can_afford(cost)


## The resources still lacking for the next building, the canisters to order and
## the lance.
func _lacking() -> Dictionary:
	var costs: Array[Dictionary] = []
	for item: Array in _shopping():
		var reason: String = Buildings.can_build(item[0])["reason"]
		if reason == "Not enough resources":
			costs.append(Buildings.info(item[0])["tiers"][int(item[1]) - 1].get("cost", {}))
			break
	var ships := Buildings.tier("return_launcher") >= 1
	if ships:
		for id in wanted_shipments():
			var recipe: Dictionary = Shipments.data()["recipes"][id]
			if not recipe.has("requires_flag") or StoryDirector.flag(recipe["requires_flag"]):
				costs.append(recipe["cost"])
	if Buildings.tier("armoury") >= 3 and LANCE not in Loadout.modules:
		costs.append(Loadout.table("modules")[LANCE]["cost"])
	var out := {}
	for cost in costs:
		for r: String in cost:
			if r in Economy.RESOURCES and int(cost[r]) > Economy.amount(r):
				out[r] = true
	# A canister also burns propellant, which the Water Plant makes from ice.
	if ships and not wanted_shipments().is_empty() \
			and GameState.propellant < int(Shipments.data()["propellant"]) and Economy.amount("ice") < ICE_IN_STORE:
		out["ice"] = true
	return out


func _open_sites() -> Array:
	return GameState.sites.keys().filter(func(id: String) -> bool:
		return GameState.site_state(id) in ["available", "explored"])


## [site, "run" | "dig"]: a new site or the first dig when the arc asks for one,
## else wherever the rarest thing it lacks is richest.
func _pick_trip() -> Array:
	var open := _open_sites()
	if open.is_empty():
		return [Tuning.GLOBE_DEMO_SITE, "run"]
	var home := _first_site if _first_site in open else str(open[0])
	if current() in ["first_dig", "lumenite"]:
		return [home, "dig" if Globe.has_deposit(home) else "run"]
	if current() in ["second_site", "new_ore"]:
		for id: String in open:
			if id != _first_site:
				return [id, "run"]
	if auto_due() != "":
		for id: String in open:
			if Globe.has_deposit(id) and not _dry.has(id):
				return [id, "dig"]
	var lacking := _lacking()
	for resource in RARITY:
		if not lacking.has(resource):
			continue
		var best: Array = []
		var best_score := 0.0
		for id: String in open:
			for kind: String in ["run", "dig"]:
				if kind == "dig" and (not Globe.has_deposit(id) or _dry.has(id)):
					continue
				var score := _share(Sieve.yields(id, "surface" if kind == "run" else "dig"), {resource: true})
				if score > best_score:
					best = [id, kind]
					best_score = score
		if not best.is_empty():
			return best
	return [home, "run"]


## How much of a yields row is something wanted, 0..1.
static func _share(row: Dictionary, wanted: Dictionary) -> float:
	var total := 0.0
	var useful := 0.0
	for r: String in row:
		total += float(row[r])
		if wanted.has(r) and float(row[r]) >= TRACE:
			useful += float(row[r])
	return 0.0 if total <= 0.0 else useful / total


func _process(delta: float) -> void:
	if exit_code >= 0:
		return
	_t += delta
	_step_t += delta
	if _step_t > STALL_S:
		missing[current()] = "stuck on screen '%s' for %.0f s" % [_step, STALL_S]
		_say("FULL MISSING %s: %s" % [current(), missing[current()]])
		_finish()
		return
	match _step:
		"globe":
			if _step_t >= HUB_S and not _hub_done and not Cutscene.is_playing():
				_read_dig_report()
				if exit_code < 0:
					_act_hub()
		"dig":
			if not _leave_tried and _step_t >= LEAVE_S and not get_tree().paused and auto_due() != "":
				_leave_running()
		"loadout":
			_fit_weapon()
		"run":
			if get_tree().paused:
				return
			_run_t += delta
			_fight_in_run()
			if not _return_sent and may_call_return(main.mission()) \
					and time_to_return(_run_t, _battery_left(), run_seconds()):
				_return_sent = true
				Link.send({"type": "return", "label": "Return"})


## After a full outing, or at once when the battery warning shows.
static func time_to_return(seconds: float, battery_share: float, outing := RUN_S) -> bool:
	return seconds >= outing or battery_share <= Tuning.RUN_BATTERY_LOW


func _battery_left() -> float:
	var run: Mission = main.mission()
	var rover: RunRover = run.true_rover() if run != null and run.has_method("true_rover") else null
	return 1.0 if rover == null or rover.battery_max <= 0.0 else rover.battery / rover.battery_max


func _fight_in_run() -> void:
	var run: Mission = main.mission()
	if run == null:
		return
	var echo: Variant = run.get("_echo")
	var pilot := run.get_node_or_null("DemoPilot") as DemoPilot
	if echo != null and pilot != null and echo.hurler.active:
		fight(run, pilot, echo)


## The miniboss, as a player takes it on: fire the fitted weapon when the screen
## says FIRE NOW, and change lane for each boulder or rock aimed at this one.
func fight(run: Node, pilot: DemoPilot, echo: Variant) -> void:
	var weapon: String = echo.trigger()
	if weapon != "" and echo.fire_in(weapon) == 0.0:
		echo.press_fire()
	for h: Dictionary in echo.hurler.director.pending():
		var left: float = float(h["strike_at"]) - Link.now
		if _dodged.has(h["id"]) or left > Link.delay + DODGE_LEAD_S or int(h["lane"]) != pilot._lane:
			continue
		_dodged[h["id"]] = true
		var rover: RunRover = run.true_rover()
		var item := {"at": rover.distance + rover.speed * left, "lanes": [int(h["lane"])]}
		var to: int = pilot._free_lane(item, run.hazards() + [item])  # it counts itself as blocked
		while pilot._lane != to:
			var left_of := to < pilot._lane
			Link.send({"type": "lane_left" if left_of else "lane_right"})
			pilot._lane += -1 if left_of else 1


## The tutorial run ends itself, at the cave.
static func may_call_return(run: Node) -> bool:
	return run != null and not (run.has_method("is_tutorial") and run.is_tutorial())


func _act_hub() -> void:
	var globe := main.screen() as Globe
	if globe == null:
		return
	var plan := plan_hub()
	_say("FULL hub %s" % JSON.stringify(plan))
	match plan["do"]:
		"build":
			globe.show_page("base")
			var built := build_at_base(globe.page_node(), plan["id"])
			globe.show_page("globe")
			if not built:
				missing[current()] = "the base screen does not build %s, though it can be paid for" % plan["id"]
				_say("FULL MISSING %s: %s" % [current(), missing[current()]])
				_finish()
		"ship":
			globe.show_page("logistics")
			var button := globe.page_node().find_child("launch_%s_1" % plan["id"], true, false) as Button
			if button != null and not button.disabled:
				button.pressed.emit()
			else:
				_hub_done = true
			globe.show_page("globe")
		"silence":
			_hub_done = true
			globe.open_silence()
			globe.briefing.engage_button.pressed.emit()
		"chase":
			_hub_done = true
			var hunt := globe.find_child("Chase", true, false) as Button
			if hunt != null:
				hunt.pressed.emit()
		"launch":
			_hub_done = true
			if globe.select(plan["site"]):
				globe.confirm(plan["kind"])
	if not _hub_done:
		_step_t = 0.0  # more to do on this visit


## Builds or upgrades `id` the way a player does: point at its plot (or one it
## fits), BUILD to fan out the choices, pick it, confirm. False if nothing started.
func build_at_base(base: Control, id: String) -> bool:
	var plot := Buildings.on_plot(Buildings.plot_of(id)) == id
	var at := Buildings.plot_of(id) if plot else ""
	for spot: String in BaseArt.PLOTS:
		if at == "" and Buildings.on_plot(spot) == "" and id in Buildings.options(spot):
			at = spot
	if at == "":
		return false
	var was := Buildings.tier(id)
	base.select(at)
	base.ui.build_button.pressed.emit()
	var choice: int = base.ui.choices.find(id)
	if not base.ui.menu_open or choice < 0 or not Buildings.can_build(id)["ok"]:
		return false
	base.ui.choose(choice)
	base.ui.confirm_button.pressed.emit()
	return Buildings.tier(id) > was


## The scripted player fits what it can for a run: the lance once the Armoury
## allows (The Silence asks for it), the cannon, the shield, and while looking
## for Ash Ridge the bigger rover and battery. A lost rover takes them with it,
## so this is every time.
func _fit_weapon() -> void:
	var screen := main.screen() as LoadoutScreen
	if screen == null or screen.kind != "run":
		return
	if hunting() and Loadout.chassis == Loadout.FREE_CHASSIS:
		_pick(screen, "chassis", "prospector", Loadout.FREE_CHASSIS)
	var modules: Array[String] = [LANCE, ARMOUR, WEAPON]
	if hunting():
		modules.append("battery")
	for id in modules:
		if id not in Loadout.modules:
			_pick(screen, "module", id, id)


## Presses a card, and puts it back if it cannot all be paid: LAUNCH would
## otherwise drop the whole fit.
func _pick(screen: LoadoutScreen, table: String, id: String, undo: String) -> void:
	var tables := "chassis" if table == "chassis" else "modules"
	if LoadoutScreen.lock_reason(tables, id) != "" or screen.button("%s/%s" % [table, id]) == null:
		return
	screen.button("%s/%s" % [table, id]).pressed.emit()
	if not Economy.can_afford(Loadout.cost()):
		screen.button("%s/%s" % [table, undo]).pressed.emit()


func _game_t() -> float:
	return main.game_time() if main != null else _t


func _ok(done: bool) -> String:
	return "ok" if done else ""


func _say(line: String) -> void:
	lines.append(line)
	if not quiet:
		print(line)


func _finish() -> void:
	if current() == "":  # the arc is whole: the background digs must be too
		for id in autodig_outstanding():
			if not missing.has(id):
				missing[id] = "the epilogue came before it %s" % (
						"was started" if not _autodig.has(id) else "paid and showed")
				_say("FULL MISSING %s: %s" % [id, missing[id]])
	exit_code = 0 if missing.is_empty() else 2
	_say("FULL total game %.1f s, %d runs, %d steps reached, %d missing"
			% [_game_t(), _total_runs, reached.size(), missing.size()])
	if main != null and GameState.has_arg("--soak"):
		get_tree().quit.call_deferred(exit_code)
