extends Node
## The full-game soak (CB-005): normal play from New Game to the epilogue, played
## by the real flow. Main adds this under `--full --autoplay`; the missions fly
## themselves as in the demo soak, and this makes the choices a player would make
## at the hub, the loadout and in a run, through the same buttons and commands.
##
## Run:  tools/godot.sh --headless --fixed-fps 60 --path . -- --full --autoplay --soak
##       add --keep-going to report every missing step instead of the first.
## Prints `FULL step <id> game <s> runs <n>` as each step of the arc is reached
## and `FULL MISSING <id>: <why>` for one that does not exist or cannot be
## reached. Exit code 0: the whole arc played; 2: something is missing.
## Nothing is ever granted: a step counts only when the game itself did it.

const Sieve := preload("res://data/Sieve.gd")

## CB-005's arc, in order: [id, runs allowed once it is the next thing to do].
const ARC: Array[Array] = [
	["new_game", 0], ["launch", 0], ["landing", 0], ["base_arrival", 0],
	["first_run_teaching", 1], ["first_run_iron_only", 1], ["cave_entrance", 1],
	["first_dig", 4], ["lumenite", 2], ["first_upgrade", 8], ["second_site", 12],
	["new_ore", 4], ["echo_chase", 25], ["weapons", 30], ["miniboss", 4],
	["earth_shipment", 40], ["earth_arsenal", 10], ["final_boss", 4], ["epilogue", 1],
]
## Parts of the arc this soak cannot judge; printed so nobody reads them as passed.
const NOT_CHECKED := "the cave-entrance art and line, how the first dig teaches, " \
		+ "runs getting slowly harder, Houston advising weapons after the chase, the final area's look"
## What the scripted player builds once that step is the next one (and keeps on
## building until it stands): [building, tier].
const SHOPPING := {
	"first_upgrade": [["optics_lab", 1]],
	"weapons": [["armoury", 1]],
	"earth_shipment": [["water_plant", 1], ["water_plant", 2], ["return_launcher", 1]],
}
const BASIC_RESOURCES: Array[String] = ["iron", "ice", "lumenite", "rare"]
const WEAPON := "rover_cannon"
const RUN_S := 90.0       # game seconds before the scripted player calls RETURN
const HUB_S := 1.0        # on the globe before acting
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
var _lessons := 0         # teaching pauses in the current run
var _first_site := ""
var _step := ""
var _step_t := 0.0
var _run_t := 0.0
var _return_sent := false
var _hub_done := false
var _t := 0.0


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
	_hub_done = false
	if from in ["run", "dig", "chase"]:
		_runs += 1
		_total_runs += 1
	if from == "run" and _first_site == "":
		_first_site = str(GameState.results.get("run", {}).get("site_id", ""))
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
			parts.append("no boss appeared in any armed run (none is wired into missions/run)")
		"earth_shipment":
			for recipe: String in Shipments.data()["recipes"]:
				parts.append("%s: %s" % [recipe, Shipments.can_send(Shipments.payload_for(recipe))["reason"]])
		"earth_arsenal":
			parts.append("earth_missiles: %s" % Shipments.can_send(Shipments.payload_for("earth_missiles"))["reason"])
		"final_boss":
			parts.append("the hub offers no final fight; chapter %d" % GameState.chapter)
		"epilogue":
			parts.append("no epilogue plays after the final boss")
	parts.append("stores %s, propellant %d" % [Economy.inventory(), GameState.propellant])
	return "; ".join(parts)


## What the scripted player does on the globe: {"do": "build" | "ship" | "chase"
## | "launch", …}.
func plan_hub() -> Dictionary:
	for item: Array in _shopping():
		if Buildings.can_build(item[0])["ok"]:
			return {"do": "build", "id": item[0]}
	if current() == "echo_chase" and Globe._chase_open():
		return {"do": "chase"}
	if current() in ["earth_shipment", "earth_arsenal"]:
		var recipe := "earth_missiles" if current() == "earth_arsenal" else "funding"
		if Shipments.can_send(Shipments.payload_for(recipe))["ok"] and Shipments.in_transit().is_empty():
			return {"do": "ship", "id": recipe}
	var site := _pick_site()
	var dig := current() in ["first_dig", "lumenite"] and Globe.has_deposit(site)
	return {"do": "launch", "site": site, "kind": "dig" if dig else "run"}


## The buildings of this step and earlier ones that do not stand yet.
func _shopping() -> Array:
	var out := []
	for i in mini(_at + 1, ARC.size()):
		for item: Array in SHOPPING.get(ARC[i][0], []):
			var queued: Dictionary = GameState.story.get(Buildings.PENDING, {})
			if Buildings.tier(item[0]) < int(item[1]) and not queued.has(item[0]):
				out.append(item)
	return out


func _open_sites() -> Array:
	return GameState.sites.keys().filter(func(id: String) -> bool:
		return GameState.site_state(id) in ["available", "explored"])


## A new site when the arc asks for one, else the open site that yields most of
## what the next building is short of.
func _pick_site() -> String:
	var open := _open_sites()
	if open.is_empty():
		return Tuning.GLOBE_DEMO_SITE
	var home := _first_site if _first_site in open else str(open[0])
	if current() in ["second_site", "new_ore"]:
		for id: String in open:
			if id != _first_site:
				return id
	var short := {}
	for item: Array in _shopping():
		var cost: Dictionary = Buildings.info(item[0])["tiers"][int(item[1]) - 1].get("cost", {})
		for r: String in cost:
			if int(cost[r]) > Economy.amount(r):
				short[r] = true
	var best := home
	var best_score := 0.0
	for id: String in open:
		var row := Sieve.yields(id)
		var score := 0.0
		for r: String in short:
			score += float(row.get(r, 0.0))
		if score > best_score:
			best = id
			best_score = score
	return best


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
				_act_hub()
		"loadout":
			_fit_weapon()
		"run":
			if get_tree().paused:
				return
			_run_t += delta
			if _run_t >= RUN_S and not _return_sent and may_call_return(main.mission()):
				_return_sent = true
				Link.send({"type": "return", "label": "Return"})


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
			var base := globe.page_node()
			base.select(plan["id"])
			base.ui.build_button.pressed.emit()
			globe.show_page("globe")
			_hub_done = Buildings.can_build(plan["id"])["ok"]  # a dead button: do not spin
		"ship":
			globe.show_page("logistics")
			var button := globe.page_node().find_child("launch_%s_1" % plan["id"], true, false) as Button
			if button != null and not button.disabled:
				button.pressed.emit()
			else:
				_hub_done = true
			globe.show_page("globe")
		"chase":
			_hub_done = true
			var hunt := globe.find_child("Chase", true, false) as Button
			if hunt != null:
				hunt.pressed.emit()
		"launch":
			_hub_done = true
			if globe.select(plan["site"]):
				globe.confirm(plan["kind"])
	_step_t = 0.0 if not _hub_done else _step_t


## Once the Armoury stands, the scripted player takes the cannon on its runs.
func _fit_weapon() -> void:
	var screen := main.screen() as LoadoutScreen
	if screen == null or screen.kind != "run" or WEAPON in Loadout.modules \
			or LoadoutScreen.lock_reason("modules", WEAPON) != "":
		return
	var button := screen.button("module/" + WEAPON)
	if button != null:
		button.pressed.emit()


func _game_t() -> float:
	return main.game_time() if main != null else _t


func _ok(done: bool) -> String:
	return "ok" if done else ""


func _say(line: String) -> void:
	lines.append(line)
	if not quiet:
		print(line)


func _finish() -> void:
	exit_code = 0 if missing.is_empty() else 2
	_say("FULL total game %.1f s, %d runs, %d steps reached, %d missing"
			% [_game_t(), _total_runs, reached.size(), missing.size()])
	if main != null and GameState.has_arg("--soak"):
		get_tree().quit.call_deferred(exit_code)
