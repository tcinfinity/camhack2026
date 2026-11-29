extends Mission
## The deep dig (CB-005, CONTRACTS §15, docs/design/12 and 13): a stack of top-down
## layers under one shaft. The TRUE rover lives in a DigState; Earth sees only what
## sonar has mapped, through Link.
##
## Commands (through Link.send): {"type": "dig", "op"} by hand ("north", "east",
## "south", "west", "drill", "extract", "lift" with "to", "abort", "retreat"),
## {"type": "program"} (needs the `autonomy` unlock) and {"type": "use", "item"}.
## Below the radio shadow nothing sent arrives: it is counted in `missed`.
##
## The dig ends when the rover is lifted to the surface, or a program or RETREAT
## leaves it at the shaft ("returned"), when it is lost ("destroyed" | "battery"),
## or after DIG_STRANDED_S below the shadow with nothing left to do. finish() gets
## RunState's result plus `resources` {id: units banked}, `ore`, `hits` and `time`;
## `background` is true if the program was left running (AutoDig).
##
## What is mapped, dug and taken is kept per site in GameState.sites[id]["dig"]
## (except under --demo). --autoplay drives it with DigPilot's commands.

## The HUD's dig chrome is fed by this alone (CONTRACTS §15).
signal dig_hud_changed(state: Dictionary)

const DigSite := preload("res://missions/dig/DigSite.gd")
const DigPilot := preload("res://missions/dig/DigPilot.gd")
const DigLayerView := preload("res://missions/dig/DigLayerView.gd")
const DigControls := preload("res://missions/dig/DigControls.gd")
const DigTeach := preload("res://missions/dig/DigTeach.gd")
const DEFAULT_SITE := "deep_canyon"
## Both are built alongside this; the dig runs without them.
const HUD_PATH := "res://hud/DigHud.gd"
const AUTODIG_PATH := "res://missions/dig/AutoDig.gd"
const OP_NAMES := {"north": "Move north", "east": "Move east", "south": "Move south",
	"west": "Move west", "drill": "Drill", "extract": "Extract", "lift": "Lift",
	"abort": "Abort", "retreat": "Retreat"}

var _level := {}
var _site := DEFAULT_SITE
var _world: DigState
var _interp := Interpreter.new()
var _view: DigLayerView
var _controls: DigControls
var _teach: DigTeach  # null except on the first dig
var _tutorial := false  # the teach flag goes with its last beat; the titles stay
var _hud: Control     # DigHud, if it is there

# Mars side
var _queue: Array = []  # ops that have arrived and wait their turn
var _homing := false    # RETREAT: on the way to the shaft
var _ran := false       # a program or RETREAT ends the dig at the shaft
var _picture := {}      # the latest sonar picture; never changed once made
var _seq := 0
var _program_name := ""
var _missed := 0
var _unused := 0        # consumables that did nothing
var _explosions := 0
var _time := 0.0
var _over := ""         # "" | "returned" | "destroyed" | "battery"
var _end_timer := 0.0
var _stranded_t := 0.0
var _autoplay_t := -1.0
var _autoplay_ops: Array = []

# Earth side
var _sent := {}         # {name, program}: uploaded, not yet seen running
var _uploaded: Array = []
var _simulated: Array = []
var _seen_missed := 0
var _seen_unused := 0
var _seen_hull := 0
var _seen_lost := ""
var _hud_state := {}


func _ready() -> void:
	var site := GameState.arg_value("--site", RunState.site_id if RunState.active else DEFAULT_SITE)
	_site = site if GameState.sites.has(site) else DEFAULT_SITE
	_level = DigSite.level(DEFAULT_SITE if GameState.demo_mode else _site)
	var from_loadout := RunState.active and RunState.kind == "dig"
	var taught := DigTeach.wanted(GameState.story, GameState.demo_mode) or GameState.has_arg("--dig-teach") \
			or has_meta("teach")   # --present teaches its demo dig
	_world = DigState.new(_level, _options(from_loadout))
	if not from_loadout:
		RunState.begin("dig", _site, _world.cargo_max)
	_world.run_state = RunState
	if not GameState.demo_mode:
		_world.from_save(GameState.sites[_site].get("dig", {}))
	finished.connect(func(_result: Dictionary) -> void: _remember())  # before Main saves
	_add_screen()
	Link.reset(Tuning.DIG_TUTORIAL_DELAY if taught else Tuning.DIG_DELAY)
	Link.set_craft(self)
	Link.command_arrived.connect(_on_command_arrived)
	HUD.clear()
	HUD.set_mode("dig_layers" if _hud != null else "dig")
	HUD.set_program_name("")
	Audio.music("mining")
	_world.sonar.ping(_world.rover_cell, Tuning.DIG_SONAR_RADIUS)  # the first sweep
	_take_picture()
	_seen_hull = _world.hull
	_view.show_survey(_picture)
	_controls.editor.set_program(_level.get("program", []))
	if taught:
		_teach = DigTeach.new(_view)
		_tutorial = true
	_autoplay_t = Tuning.DIG_AUTOPLAY_AFTER_S if GameState.has_arg("--autoplay") else -1.0
	_warp(float(GameState.arg_value("--warp", "0")))


## Leaving early (F1, or the scene closed) closes the run the dig had open.
func _exit_tree() -> void:
	if not _finished:
		_remember()
	if RunState.active and RunState.kind == "dig":
		RunState.finish("returned")


func level() -> Dictionary:
	return _level


func world() -> DigState:
	return _world


func editor() -> BlockEditor:
	return _controls.editor


func controls() -> DigControls:
	return _controls


func view() -> DigLayerView:
	return _view


func teach() -> DigTeach:
	return _teach


## What the HUD was last given.
func hud_state() -> Dictionary:
	return _hud_state


func _remember() -> void:
	if not GameState.demo_mode:
		GameState.sites[_site]["dig"] = _world.to_save()


## The loadout's craft, what the base has unlocked and the site's gates.
func _options(from_loadout: bool) -> Dictionary:
	var stats := Loadout.stats()
	var site := _site
	var opts := {
		"cargo_max": int(stats.get("cargo", 8)), "hull": int(stats.get("hull", 2)),
		"battery": float(stats.get("battery", Tuning.DIG_BATTERY_UNITS)) / Tuning.DIG_BATTERY_UNITS,
		"drill_tier": 2 if Buildings.unlocked("drill_mk2") else 1,
		"can_enter": func(layer: int) -> Dictionary: return LayerGate.can_enter(layer, site),
		# A dig opened without a loadout (standalone) gets a sonar charge to try.
		"consumables": Loadout.consumables.duplicate() if from_loadout or not Loadout.consumables.is_empty()
			else {"deep_sonar": 1},
	}
	if GameState.demo_mode:
		opts["time_scale"] = Tuning.DIG_TIME_SCALE_DEMO
	return opts


func _add_screen() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5  # below the HUD (10)
	add_child(layer)
	_view = DigLayerView.new()
	layer.add_child(_view)
	if ResourceLoader.exists(HUD_PATH):
		_hud = load(HUD_PATH).new()
		layer.add_child(_hud)
		dig_hud_changed.connect(_hud.apply)
	else:
		_view.title = str(_level["title"])
	_controls = DigControls.new(Buildings.unlocked("autonomy"), ResourceLoader.exists(AUTODIG_PATH),
		_hud == null)
	layer.add_child(_controls)
	_controls.command.connect(send)
	_controls.consumable.connect(use_consumable)
	_controls.background.connect(leave_running)
	_controls.editor.upload_requested.connect(upload)
	_controls.editor.simulate_requested.connect(simulate)


func _warp(seconds: float) -> void:
	var dt := 1.0 / Engine.physics_ticks_per_second
	for i in int(seconds / dt):
		Link.advance(dt)
		_physics_process(dt)
		_process(dt)


# --- Earth: commands ------------------------------------------------------------

## One command by hand. `to` is the lift's layer.
func send(op: String, to := -1) -> void:
	var cmd := {"type": "dig", "op": op, "label": OP_NAMES.get(op, op).to_upper()}
	if op == "lift":
		var gate := LayerGate.can_enter(to, _site)
		var refusal: String = "" if gate["ok"] else gate["reason"]
		if refusal == "" and not LayerGate.manual_allowed(to):
			refusal = "programs only down there"
		if to < 0 or refusal != "":
			_view.show_news("LIFT REFUSED", refusal, "hazard", 3.0)
			return
		cmd["to"] = to
		cmd["label"] = "LIFT TO %s" % ("SURFACE" if to == 0 else "L%d" % to)
	Link.send(cmd)
	Audio.sfx("upload")


## Sends a program to the rover as one packet. The block editor calls this.
func upload(program: Array, program_name: String) -> void:
	if not Buildings.unlocked("autonomy"):
		_view.show_news("PROGRAMS LOCKED", "build the Sensor Mast for Autonomy", "hazard", 3.0)
		return
	Link.send({"type": "program", "name": program_name, "program": program,
		"size_bytes": JSON.stringify(program).length()})
	_sent = {"name": program_name, "program": program.duplicate(true)}
	_uploaded = program.duplicate(true)
	_simulated = []
	_controls.editor.show_note("")
	_controls.uploaded()
	HUD.set_program_name(program_name)
	Audio.sfx("upload")
	_refresh_preview()


func use_consumable(item: String) -> void:
	Link.send({"type": "use", "item": item, "label": item.replace("_", " ").to_upper()})
	Audio.sfx("upload")


## A dry run against what Earth has been sent, drawn as the preview path. It sends
## nothing and reveals nothing.
func simulate() -> void:
	_simulated = _controls.editor.program.duplicate(true)
	var result := _dry_run().run_program(_simulated)
	_view.set_path(result["path"])
	var ending: String = {"end": "program ends", "unmapped": "reaches unmapped rock",
		"hazard": "hits a hazard", "lift": "takes the lift", "battery": "battery empty",
		"limit": "never finishes"}[result["end"]]
	_controls.editor.show_note("DRY RUN · %s after %d s · %d ore aboard · battery %d%%"
		% [ending, roundi(result["seconds"]), result["cargo"], roundi(result["battery"] * 100.0)],
		HudStyle.CYAN)


## Leaves the uploaded program to run while the player does something else: the
## rover's dig carries on in AutoDig and the mission ends.
func leave_running() -> void:
	if _uploaded.is_empty() or _over != "" or not ResourceLoader.exists(AUTODIG_PATH):
		return
	_remember()
	load(AUTODIG_PATH).start(_uploaded, _site)
	_interp.stop()
	_finish_dig("returned", true)


func _dry_run() -> DigDryRun:
	var survey := _view.survey
	return DigDryRun.from_survey(survey, {"cargo_max": _world.cargo_max,
		"drill_tier": _world.drill_tier, "battery": 1.0})


# --- Mars ------------------------------------------------------------------------

## Link snapshots this about ten times a second (CONTRACTS §1).
func get_true_state() -> Dictionary:
	return {
		"layer": _world.layer, "depth": _world.depth_m(), "hull": _world.hull,
		"battery": _world.battery, "cargo": _world.cargo_total(), "banked": _sum(_world.banked),
		"minerals": _minerals(), "action": _world.action_type(), "progress": _world.progress(),
		"active_block": _interp.active_path.duplicate(), "program_state": _interp.state,
		"program_name": _program_name, "missed": _missed, "unused": _unused,
		"lost": _world.lost_reason, "map": _picture,
	}


func _on_command_arrived(cmd: Dictionary) -> void:
	if _over != "":
		return
	if _world.in_shadow():
		_missed += 1
		return
	match str(cmd.get("type", "")):
		"program":
			_program_name = str(cmd.get("name", ""))
			_queue.clear()
			_homing = false
			_ran = true
			_stranded_t = 0.0
			_interp.load_program(cmd.get("program", []), _world)
		"use":
			if not _world.use(str(cmd.get("item", ""))):
				_unused += 1
		"dig":
			_on_op(str(cmd.get("op", "")), int(cmd.get("to", -1)))
		_:
			return
	_take_picture()


## A command by hand takes over from whatever program was running.
func _on_op(op: String, to: int) -> void:
	_interp.stop()
	_ran = op == "retreat"
	_homing = op == "retreat"
	if op in ["abort", "retreat"]:
		_queue.clear()
	elif op != "lift":
		_queue.append(op)
	elif LayerGate.manual_allowed(to):
		_queue.append({"op": "lift", "to": to})


func _physics_process(delta: float) -> void:
	if _finished:
		return
	_time += delta
	if _over != "":
		_tick_ending(delta)
		return
	_autoplay(delta)
	var events := _world.advance(delta)
	for event: Dictionary in events:
		if event["type"] == "explosion":
			_explosions += 1
	var acted := false
	if not _world.lost and not _world.busy():
		acted = _next_action()
	if acted or not events.is_empty():
		_take_picture()
	_check_end(delta)


## Starts whatever comes next: RETREAT, a command waiting, or the program's block.
func _next_action() -> bool:
	if _homing:
		if _world.at_shaft():
			_homing = false
		else:
			_world.act("go_to_shaft")
			_homing = not _world.last_blocked
		return true
	if not _queue.is_empty():
		_world.act(_queue.pop_front())
		return true
	if _interp.state == "running":
		_interp.step()
		return true
	return false


## --autoplay: the pilot's commands, one after another, as a player would press them.
func _autoplay(delta: float) -> void:
	if _autoplay_t < 0.0:
		return
	_autoplay_t -= delta
	if _autoplay_t >= 0.0:
		return
	if _autoplay_ops.is_empty():
		_autoplay_ops = DigPilot.plan(_world)
	var op: Variant = _autoplay_ops.pop_front()
	if op is Dictionary:
		send(op["op"], op["to"])
	else:
		send(op)
	# The plan ends with the lift home; nothing more to send after it.
	_autoplay_t = Tuning.DIG_AUTOPLAY_STEP_S if not _autoplay_ops.is_empty() else -1.0


func _take_picture() -> void:
	_seq += 1
	# At the surface there is no layer to map: the last one stays up.
	_picture = _world.survey() if _world.layer > 0 else _picture.duplicate()
	_picture["seq"] = _seq
	_picture["at"] = Link.now
	_picture["on"] = _world.layer
	_picture["run"] = _interp.fork(null) if _interp.state == "running" else null
	var explored := {}
	for id: int in _world.layer_ids():
		var dims := _world.size(id)
		explored[id] = float(_world.mapped(id).get_true_bit_count()) / (dims.x * dims.y)
	_picture["explored"] = explored


## Everything mined so far, aboard and banked, by mineral.
func _minerals() -> Dictionary:
	var out: Dictionary = _world.banked.duplicate()
	for res: String in _world.cargo:
		out[res] = int(out.get(res, 0)) + int(_world.cargo[res])
	return out


static func _sum(counts: Dictionary) -> int:
	var n := 0
	for res: String in counts:
		n += counts[res]
	return n


func _check_end(delta: float) -> void:
	if _world.lost:
		_end("battery" if _world.lost_reason == "battery" else "destroyed")
		return
	if _world.busy() or _homing or not _queue.is_empty() or _interp.state == "running":
		_stranded_t = 0.0
		return
	if _world.layer == 0 or (_ran and _world.at_shaft()):
		_end("returned")
	elif _world.in_shadow():
		_stranded_t += delta  # nothing can reach it to say what to do next
		if _stranded_t >= Tuning.DIG_STRANDED_S:
			_world.lost_reason = "stranded"
			_end("destroyed")


## Decided on Mars now; Earth sees it one delay later.
func _end(reason: String) -> void:
	_over = reason
	_interp.stop()
	_take_picture()
	_end_timer = Tuning.FEED_DELAY + Tuning.DIG_RESULT_HOLD_S


func _tick_ending(delta: float) -> void:
	var before := _end_timer
	_end_timer -= delta
	var hold := Tuning.DIG_RESULT_HOLD_S
	if before > hold and _end_timer <= hold:
		if _over == "returned":
			_view.show_news("ROVER AT THE SHAFT", "%d units banked" % _sum(_world.banked), "pickup", hold)
			Link.radio("dig_home")
		else:
			_view.show_news("ROVER LOST", "cargo left underground", "hazard", hold)
			Audio.sfx("alarm")
	if _end_timer <= 0.0:
		_finish_dig(_over, false)


func _finish_dig(reason: String, background: bool) -> void:
	_discover(_world.banked)  # in case the rover was home before the picture was
	var result := RunState.finish(reason)
	if reason != "returned":
		Loadout.on_craft_lost()
	result.merge({"resources": _world.banked.duplicate(), "ore": _sum(_world.banked),
		"hits": _explosions, "time": _time, "background": background})
	finish(result)


# --- Earth: the picture -----------------------------------------------------------

func _process(_delta: float) -> void:
	var seen := Link.displayed_state()
	var picture: Dictionary = seen.get("map", _view.survey)
	if picture.get("seq", 0) > _view.survey.get("seq", 0) and picture.get("fog") != null:
		_view.show_survey(picture)
		_refresh_preview()
	_show_news(seen)
	_controls.editor.show_telemetry(seen.get("active_block", []), seen.get("program_state", "idle"),
		seen.get("program_name", ""))
	_controls.editor.set_arrival(Link.delay
		+ JSON.stringify(_controls.editor.program).length() / Tuning.BANDWIDTH_BYTES_PER_S)
	_controls.set_items(_world.consumables)
	if _hud == null:  # the dig's own HUD shows the rover's numbers
		HUD.set_status({
			"hull": seen.get("hull", _seen_hull), "hull_max": int(Loadout.stats().get("hull", 2)),
			"battery": seen.get("battery", 1.0), "unbanked": seen.get("cargo", 0),
			"banked": seen.get("banked", 0), "cargo_max": _world.cargo_max,
			"depth": seen.get("depth", 0.0),
		})
	_update_hud(seen)
	if _teach != null and not _finished:
		_teach.update(_delta, seen)


## Emits dig_hud_changed (CONTRACTS §15) when anything in it has changed.
func _update_hud(seen: Dictionary) -> void:
	var on: int = seen.get("map", {}).get("on", 1)
	_controls.layer = on
	var explored: Dictionary = seen.get("map", {}).get("explored", {})
	var layers: Array = []
	for entry: Dictionary in _level["layers"]:
		var gate := LayerGate.can_enter(entry["id"], _site)
		layers.append({"id": entry["id"], "name": entry["name"], "depth_m": entry["depth_m"].duplicate(),
			"explored": float(explored.get(entry["id"], 0.0)), "locked": not gate["ok"], "reason": gate["reason"]})
	var state := {"site_title": "Tutorial" if _tutorial else _level["title"], "layer": on, "layers": layers,
		"shadow_m": Tuning.RADIO_SHADOW_DEPTH, "mode": _controls.mode,
		"program_locked": not Buildings.unlocked("autonomy"), "battery": float(seen.get("battery", 1.0)),
		"cargo": int(seen.get("cargo", 0)), "cargo_max": _world.cargo_max,
		"drill_tier": _world.drill_tier, "counts": seen.get("minerals", {}).duplicate()}
	if state != _hud_state:
		_hud_state = state
		dig_hud_changed.emit(state)
		if _tutorial:
			var mapped: float = layers[0]["explored"]
			HUD.set_objective("OBJECTIVE", "Explore the cave, then drill into the Lumenite seam.",
				mapped, "CAVE MAPPED %d%%" % roundi(mapped * 100.0))
		else:
			HUD.set_objective("OBJECTIVE", "Find ore, bank it at the shaft and lift to the surface.",
				float(state["cargo"]) / maxi(_world.cargo_max, 1), "CARGO %d / %d" % [state["cargo"], _world.cargo_max])


## CB-005: the first lumenite Earth sees. The base reads the flag to open building.
func _discover(minerals: Dictionary) -> void:
	if int(minerals.get("lumenite", 0)) <= 0 or GameState.story.get("lumenite_found", false):
		return
	GameState.story["lumenite_found"] = true
	_view.discover("lumenite")
	Audio.sfx("chime")
	Link.radio("dig_lumenite_found")


## Messages for what the telemetry has just brought.
func _show_news(seen: Dictionary) -> void:
	if seen.is_empty():
		return
	_discover(seen.get("minerals", {}))
	if not _sent.is_empty() and seen.get("program_name", "") == _sent["name"]:
		_sent = {}
	var missed: int = seen.get("missed", 0)
	if missed > _seen_missed:
		_seen_missed = missed
		_sent = {}
		_view.show_news("NOT HEARD", "the rover is below the radio shadow", "hazard", 4.0)
		_refresh_preview()
	var unused: int = seen.get("unused", 0)
	if unused > _seen_unused:
		_seen_unused = unused
		_view.show_news("NOTHING TO DO", "kept for later", "info", 3.0)
	var hull: int = seen.get("hull", _seen_hull)
	if hull < _seen_hull:
		_view.show_news("ROVER HIT", "hull −%d" % (_seen_hull - hull), "hazard", 3.0)
		Audio.sfx("impact")
	_seen_hull = hull
	var lost: String = seen.get("lost", "")
	if lost != "" and _seen_lost == "":
		_seen_lost = lost
		Link.radio("dig_lost")


## The cyan path: the program the rover was running at the last picture, else the
## commands in flight, else the upload in flight or the last dry run.
func _refresh_preview() -> void:
	if not _view.survey.has("tiles"):
		return
	var running: Interpreter = _view.survey.get("run")
	var ops: Array = Link.in_flight_commands() \
		.filter(func(e: Dictionary) -> bool: return e["cmd"].get("type") == "dig") \
		.map(func(e: Dictionary) -> String: return e["cmd"]["op"])
	var result := {}
	if running != null:
		var sim := _dry_run()
		result = sim.run(running.fork(sim))
	elif not ops.is_empty():
		result = _dry_run().run_ops(ops)
	elif not _sent.is_empty():
		result = _dry_run().run_program(_sent["program"])
	elif not _simulated.is_empty():
		result = _dry_run().run_program(_simulated)
	_view.set_path(result.get("path", []))
