class_name Cues
extends Node
## The scene cues' player (CB-005), reached as Audio.cues. Cue ids: CueSynth.CUES.
##   Audio.cues.play("build_confirm")
##   Audio.cues.loop("throttle", self, level)   # any frame; 0 stops it
##   Audio.cues.stop("throttle")                # stop() silences everything
## A loop belongs to its `owner_node` and stops when that leaves the tree, so a
## scene never has to clean up. Everything is on (or under) the "SFX" bus.

signal played(id: String, from_s: float)

const VOICES := 6
## Loops whose pitch follows their level: [pitch at 0, pitch at 1].
const PITCH_BY_LEVEL := {"throttle": [0.8, 1.2]}
const PAN_WIDTH := 0.85      # how far to one side a gust starts

var _shots: Array[AudioStreamPlayer] = []
var _next := 0
var _loops := {}             # id -> {player, level, owner}
var _incoming := {}          # rock keys already sounding
var _sweeps := {}            # id -> [from, to, t, seconds]
var _prewarm := -1           # WorkerThreadPool task, -1 = none
var _quitting := false


func _ready() -> void:
	for i in VOICES:
		_shots.append(_new_player(PROCESS_MODE_ALWAYS))
	if not _silent():
		prewarm()


## Synthesises every cue in the background, so none is made when first heard.
func prewarm() -> void:
	finish_prewarm()
	_prewarm = WorkerThreadPool.add_task(func() -> void:
		for id: String in CueSynth.CUES:
			if _quitting:
				return
			CueSynth.stream(id)
		for track: String in BossMusic.TRACKS:
			if _quitting:
				return
			BossMusic.stream(track), false, "scene cues")


func finish_prewarm() -> void:
	if _prewarm != -1:
		WorkerThreadPool.wait_for_task_completion(_prewarm)
		_prewarm = -1


func _exit_tree() -> void:
	_quitting = true
	finish_prewarm()


## A one-shot. `from_s` starts part-way through.
func play(id: String, pitch := 1.0, volume_db := 0.0, from_s := 0.0) -> void:
	var wav := CueSynth.stream(id)
	if wav == null or CueSynth.is_loop(id):
		push_warning("Audio.cues.play: no one-shot '%s'" % id)
		return
	played.emit(id, from_s)
	if _silent():
		return
	var p := _shots[_next]
	_next = (_next + 1) % _shots.size()
	p.stream = wav
	p.bus = _bus(id)
	p.pitch_scale = pitch
	p.volume_db = volume_db
	p.play(from_s)


## Starts or adjusts a looping cue. level 0..1 is its loudness (0 stops it),
## pan -1 (left) .. 1 (right). It pauses with the game.
func loop(id: String, owner_node: Node, level := 1.0, pan := 0.0, pitch := 1.0) -> void:
	if not CueSynth.is_loop(id):
		push_warning("Audio.cues.loop: no loop '%s'" % id)
		return
	if level <= 0.01:
		stop(id)
		return
	var entry: Dictionary = _loops.get(id, {})
	if entry.is_empty():
		entry = {"player": _new_player(PROCESS_MODE_PAUSABLE), "level": 0.0, "owner": null}
		entry["player"].stream = CueSynth.stream(id)
		_loops[id] = entry
		played.emit(id, 0.0)
	entry["owner"] = weakref(owner_node)
	entry["level"] = clampf(level, 0.0, 1.0)
	var p: AudioStreamPlayer = entry["player"]
	if pan != 0.0 or _panners(id) != null:
		_set_pan(id, pan)
	p.bus = _bus(id)
	var range_: Array = PITCH_BY_LEVEL.get(id, [1.0, 1.0])
	p.pitch_scale = pitch * lerpf(range_[0], range_[1], entry["level"])
	p.volume_db = linear_to_db(entry["level"])
	if not p.playing and not _silent():
		p.play()


## A wind gust pushing towards `push` (x right): heard from the side it comes
## from, sweeping across as it passes.
func gust(push: Vector2, volume_db := 0.0) -> void:
	var side := clampf(push.normalized().x, -1.0, 1.0) * PAN_WIDTH
	_sweeps["gust"] = [-side, side * 0.6, 0.0, float(CueSynth.CUES["gust"][0])]
	_set_pan("gust", -side)
	play("gust", 1.0, volume_db)


## Call every frame for each approaching rock: one rising tone per `key`, joined
## part-way when late so that it always ends at the impact.
func incoming(key: int, seconds_left: float) -> void:
	if seconds_left > CueSynth.INCOMING_S or seconds_left <= 0.0 or _incoming.has(key):
		return
	_incoming[key] = true
	play("asteroid_incoming", 1.0, 0.0, CueSynth.INCOMING_S - seconds_left)


## The click for fitting a Loadout item (chassis, module or consumable id).
func equip(item_id: String) -> void:
	var cue := "equip_module"
	if item_id == "shield":
		cue = "equip_shield"
	elif Loadout.table("chassis").has(item_id):
		cue = "equip_chassis"
	elif Loadout.table("consumables").has(item_id):
		cue = "equip_consumable"
	elif Loadout.table("modules").get(item_id, {}).get("weapon", false):
		cue = "equip_weapon"
	play(cue)


## Stops one loop, or ("") every cue and forgets the rocks (a restart).
func stop(id := "") -> void:
	if id == "":
		for key: String in _loops.keys():
			stop(key)
		for p in _shots:
			p.stop()
		_incoming.clear()
		_sweeps.clear()
	elif _loops.has(id):
		var p: AudioStreamPlayer = _loops[id]["player"]
		p.stop()
		p.queue_free()
		_loops.erase(id)


func level_of(id: String) -> float:
	return _loops[id]["level"] if _loops.has(id) else 0.0


func pan_of(id: String) -> float:
	var effect := _panners(id)
	return effect.pan if effect != null else 0.0


## Moves the gust sweeps on and drops the loops whose scene has gone.
func advance(dt: float) -> void:
	for id: String in _loops.keys():
		var owner_node: Node = _loops[id]["owner"].get_ref()
		if owner_node == null or not owner_node.is_inside_tree():
			stop(id)
	for id: String in _sweeps.keys():
		var s: Array = _sweeps[id]
		s[2] += dt
		_set_pan(id, lerpf(s[0], s[1], minf(s[2] / s[3], 1.0)))
		if s[2] >= s[3]:
			_sweeps.erase(id)


func _process(delta: float) -> void:
	advance(delta)


func _new_player(mode: ProcessMode) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.process_mode = mode
	p.bus = "SFX"
	add_child(p)
	return p


## A panned cue gets its own bus (made on first use) that feeds "SFX".
func _bus(id: String) -> String:
	return "Cue_" + id if AudioServer.get_bus_index("Cue_" + id) != -1 else "SFX"


func _panners(id: String) -> AudioEffectPanner:
	var bus := AudioServer.get_bus_index("Cue_" + id)
	return AudioServer.get_bus_effect(bus, 0) as AudioEffectPanner if bus != -1 else null


func _set_pan(id: String, pan: float) -> void:
	if _panners(id) == null:
		var bus := AudioServer.bus_count
		AudioServer.add_bus(bus)
		AudioServer.set_bus_name(bus, "Cue_" + id)
		AudioServer.set_bus_send(bus, "SFX")
		AudioServer.add_bus_effect(bus, AudioEffectPanner.new())
	_panners(id).pan = clampf(pan, -1.0, 1.0)


## Nothing is heard headless, and a stream still playing when a capture quits
## leaks (see Audio._silent).
func _silent() -> bool:
	return AudioServer.get_driver_name() == "Dummy" or GameState.has_arg("--capture")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and get_tree().auto_accept_quit:  # not while asking
		stop()
