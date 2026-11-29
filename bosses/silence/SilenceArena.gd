extends Mission
## The final fight (CB-005): The Silence, on the hell road. Owner: final boss.
## Rules in SilenceFight; it reads the player's upgrades and missiles as they
## are (SilenceDemo grants them first).
##
## Run:     tools/godot.sh --path . res://bosses/silence/SilenceDemo.tscn
## Keys:    A/D lane · SPACE jump · 1 2 3 call the Earth weapon down a lane
##          (missiles, then the laser) · J K L interceptor on a lane · E lance
## Options: --autoplay, --phase=1..3 (start later), --feed-delay=<s>,
##          --camera-tier=N, --silence-seed=N
## --demo plays a short cut of it (SilenceDemoCut, meta "demo_cut").
##
## finished: {kind: "silence", won, reason, hits (rover), time}
##
## Graphics quality (BossLook "hell", after VolcanicLook): the air is clear and
## the road and scenery stream far ahead. Low is crisp and cheap; Medium adds
## bloom and the jammer's violet light on the ground; High lets the shards
## mirror the sky and lights the front node; Ultra adds light shafts, a light
## red haze far off, brighter seams and the jammer's light casting shadows.
## (VolcanicScenery brings the embers, ash and heat haze.)

const Fight := preload("res://bosses/silence/SilenceFight.gd")
const Autoplay := preload("res://bosses/silence/SilenceAutoplay.gd")
const View := preload("res://bosses/silence/SilenceView.gd")
const Rhythm := preload("res://bosses/silence/SilenceRhythm.gd")
const Warm := preload("res://bosses/silence/SilenceWarm.gd")
const DemoCut := preload("res://bosses/silence/SilenceDemoCut.gd")
const ROVER := preload("res://art/rover.tscn")
const BOSS := "silence"
const ATTEMPTS := "silence_attempts"   # GameState.story: defeats so far
const ROAD_AHEAD_M := 260.0
const ROAD_BEHIND_M := 40.0
const VIEW_AHEAD_M := 560.0    # road and scenery are drawn this far ahead
const SCENERY_M := 120.0
const CAM_HEIGHT := 6.4
const CAM_BACK := 10.0
const CAM_LOOK_AHEAD := 20.0
const END_HOLD_S := 4.0
const CAMERA_TIER := 3
const STRIKE_KEYS: Array[int] = [KEY_1, KEY_2, KEY_3]
const INTERCEPT_KEYS: Array[int] = [KEY_J, KEY_K, KEY_L]
## The weapons are on the HUD's weapons bar with their keys; the hints keep the driving.
const HINTS: Array[String] = [
	"A/D lane · SPACE jump",
	"A/D lane · SPACE jump",
	"A/D lane · SPACE jump",
	"LIVE · A/D lane · SPACE jump\nE fires the lance down YOUR lane",
]
## The weapons bar: [id, name, key], in order.
const WEAPONS: Array = [[Fight.MISSILE, "Missiles", "1 2 3"], [Fight.LASER, "Laser", "1 2 3"],
	[Fight.INTERCEPTOR, "Interceptor", "J K L"], [Fight.LANCE, "Lance", "E"]]
const BANNERS: Array = [
	["THE SILENCE", "danger"], ["THE FEED IS LYING", "danger"],
	["THE JAMMER IS SURGING", "critical"], ["0.0 s · IN SYNC", "warning"],
]
const RADIO: Array[String] = ["silence_start", "silence_static", "silence_surge", "silence_sync"]
const ENDINGS := {
	"core_destroyed": ["THE SILENCE IS BROKEN", ""],   # Bosses.defeated speaks
	"wrecked": ["ROVER LOST", "silence_lost"],
	"out_of_missiles": ["OUT OF MISSILES", "silence_lost_missiles"],
	"no_laser": ["NO LASER IN ORBIT", "silence_lost"],
	"sync_lost": ["THE LINK FELL OUT OF SYNC", "silence_lost_sync"],
}

var fight: Fight
var autoplay := false

var _auto: Autoplay
var _view := View.new()
var _orbit: ArsenalView
var _warm: Warm
var _feed: FeedView
var _rover_view: Node3D
var _camera := Camera3D.new()
var _level := RunLevel.endless("silence")
var _road := RunRoadStream.new()
var _road_to := -ROAD_BEHIND_M
var _scenery: VolcanicScenery
var _scenery_to := -ROAD_BEHIND_M
var _shake := ChaseShake.new()
var _shown := {}
var _events: Array[Dictionary] = []   # {at, event}: not on the feed yet
var _hits := 0
var _old_feed_delay := 0.0
var _started := 0.0
var _over_for := -1.0
var _markers := {}   # missile id -> {node, track}


func _ready() -> void:
	autoplay = autoplay or GameState.has_arg("--autoplay")
	_old_feed_delay = Tuning.FEED_DELAY
	Tuning.FEED_DELAY = maxf(float(GameState.arg_value("--feed-delay", str(Tuning.FEED_DELAY))), 0.0)
	Link.reset(Tuning.SILENCE_DELAY)
	GameState.camera_tier = int(GameState.arg_value("--camera-tier", str(CAMERA_TIER)))
	_level.append_chunk({"slope": 0.0, "length": 100000.0})
	var cut: DemoCut = DemoCut.new(self) if has_meta("demo_cut") else null
	var seed_value := int(GameState.arg_value("--silence-seed",
			str(get_meta("silence_seed",
					Tuning.SILENCE_DEMO_SEED if cut != null else randi() % 100000))))
	fight = Fight.new(loadout(), Shipments.missiles(), GameState.solkin_trust,
			int(GameState.story.get(ATTEMPTS, 0)), seed_value)
	add_child(fight.arsenal)
	Link.command_arrived.connect(fight.apply)
	Link.set_craft(self)
	_auto = Autoplay.new(fight)
	if cut != null:
		cut.setup(fight)
		add_child(cut)
	_shown = fight.state()
	HUD.clear()
	HUD.set_mode("boss")
	_build_world()
	var later := int(GameState.arg_value("--phase", "0"))
	if later > 0:
		fight.skip_to(clampi(later, 0, Fight.SYNC))
	_show_phase(fight.phase)
	if not has_meta("warming"):
		Audio.music("final_boss")


## Built behind a cover (meta "warming"): the fight holds still and draws one
## of everything until begin(). The caller holds Link's clock.
func warm_up() -> void:
	set_physics_process(false)
	# the next stretch too: built now, not as the rover first moves
	_build_to(float(_shown["distance"]) + VIEW_AHEAD_M + SCENERY_M)
	_warm = Warm.new(_view, _orbit, float(_shown["distance"]))
	_feed.world.add_child(_warm)


func begin() -> void:
	if _warm != null:
		_warm.remove()
		_warm = null
	set_physics_process(true)
	Audio.music("final_boss")


func _exit_tree() -> void:
	Tuning.FEED_DELAY = _old_feed_delay
	if fight != null:
		Link.command_arrived.disconnect(fight.apply)
		for id: int in _markers:
			HUD.untrack(_markers[id]["track"])
	HUD.clear()


## What the rover brings: the chassis's hull and the fitted modules.
static func loadout() -> Dictionary:
	var stats := Loadout.stats()
	return {"hull": int(stats.get("hull", 0)), "shield": int(stats.get("shield", 0)) > 0,
		"turret": "auto_turret" in Loadout.modules, "lance": "tachyon_lance" in Loadout.modules}


func get_true_state() -> Dictionary:
	return fight.state()


func result() -> Dictionary:
	return {"kind": BOSS, "won": fight.outcome.get("won", false),
		"reason": fight.outcome.get("reason", ""), "hits": _hits, "time": Link.now - _started}


func _physics_process(delta: float) -> void:
	var events := fight.step(delta)
	for e in events:
		# Warnings are facts Earth is told directly; what happens on Mars is late.
		if e["type"] in ["warn", "pulse", "phase"]:
			_on_event(e)
		else:
			_events.append({"at": Link.now + Tuning.FEED_DELAY, "event": e})
	if autoplay:
		_auto.tick(events)


func _process(delta: float) -> void:
	var latest := Link.displayed_state()
	if not latest.is_empty():
		_shown = latest
	while not _events.is_empty() and _events[0]["at"] <= Link.now:
		_on_event(_events.pop_front()["event"])
	var d := float(_shown["distance"])
	var pos: Vector3 = _shown["position"]
	_stream(d)
	_rover_view.position = pos + Vector3(0.0, RunTerrain.bump(pos.x, -pos.z), 0.0)
	# the heaving ground carries it, unless it is in the air above it
	var heave := _view.wave.height_at(pos.x, -pos.z)
	_rover_view.position.y += heave if pos.y < 0.05 else maxf(heave - pos.y, 0.0)
	var x := pos.x * Tuning.RUN_CAM_LANE_FOLLOW
	_camera.position = Vector3(x, CAM_HEIGHT, -d + CAM_BACK)
	_camera.look_at(Vector3(x, 1.0, -d - CAM_LOOK_AHEAD))
	_view.update(_shown, delta)
	_shake.strength = maxf(_shake.strength, _view.wave.shaking())
	_shake.apply(_camera, delta, _feed.glitch.can_glitch())
	_scenery.update(_camera)
	_draw_markers(d)
	_update_hud()
	if _over_for >= 0.0:
		_over_for += delta
		if _over_for >= END_HOLD_S:
			finish(result())


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("move_left"):
		Link.send({"type": "lane_left"})
	elif event.is_action_pressed("move_right"):
		Link.send({"type": "lane_right"})
	elif event.is_action_pressed("primary"):
		Link.send({"type": "jump"})
	elif event.is_action_pressed("use_powerup"):
		_say(fight.fire_lance())
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	var lane := STRIKE_KEYS.find(key.physical_keycode)
	if lane >= 0:
		_say(fight.fire_laser(lane) if fight.phase == Fight.STATIC else fight.fire_missile(lane))
	lane = INTERCEPT_KEYS.find(key.physical_keycode)
	if lane >= 0:
		_say(fight.fire_interceptor(lane))


func _say(refusal: String) -> void:
	if refusal != "":
		HUD.notify(refusal, "info", 1.2)


func _on_event(e: Dictionary) -> void:
	_view.on_event(e)
	match e["type"]:
		"warn":
			var pattern: String = e["volley"]["pattern"]
			if pattern == "titan":
				HUD.banner("TITAN WALL · INTERCEPTOR NOW (J K L)", "critical", 3.5)
				Link.radio("silence_titan")
				Audio.sfx("alarm")
			elif pattern == "deaf":
				HUD.notify("DEAD LANE COMING", "hazard", 3.0, "Commands sent into it are lost")
		"pulse":
			HUD.banner("JAMMER PULSE · DELAY RISING", "warning", float(e["at"]) - Link.now)
			Audio.sfx("alarm")
		"phase":
			_show_phase(e["phase"])
		"hit":
			_hits += 1
			HUD.notify("HIT" if fight.rover.hull > 0 else "HULL GONE", "hazard", 2.0)
			_shake.add(0.8)
			_feed.force_glitch()
			Audio.sfx("impact")
		"turret":
			HUD.notify("AUTO-TURRET GOT IT", "powerup", 2.0)
		"lost":
			HUD.notify("COMMAND LOST", "hazard", 2.0, "The rover is in a dead lane")
		"cleared":   # ArsenalView draws the strike itself
			HUD.notify("INTERCEPTOR · LANE %d CLEARED" % (e["lane"] + 1), "powerup", 2.0)
		"node":
			_blast(e["lane"], Fight.AHEAD_M)
			WeaponShake.of(_feed.world).kick(Fight.MISSILE,
					_view.spot(e["lane"], float(_shown["distance"]), Fight.AHEAD_M))
			if e["hit"]:
				HUD.notify("NODE DOWN · %d LEFT" % e["left"], "pickup", 3.0, "The delay eases")
			else:
				HUD.notify("MISSED", "delay", 3.0, "The jammer gains: delay up")
		"shield":
			HUD.notify("SHIELD CRACKED" if e["hit"] else "THAT WAS A COPY",
					"pickup" if e["hit"] else "hazard", 3.0)
		"core":
			if e["hit"]:
				_blast(fight.rover.lane, Fight.AHEAD_M * 0.7)
				HUD.notify("CORE HIT · %d MORE" % e["left"], "pickup", 1.5)
		"over":
			_end(e["outcome"])


func _show_phase(phase: int) -> void:
	HUD.banner(BANNERS[phase][0], BANNERS[phase][1], 4.0)
	HUD.set_hints(HINTS[phase])
	Link.radio(RADIO[phase])
	if phase == Fight.SYNC:
		GameState.camera_tier = 4     # the feed goes perfect (CB-003 §6.3)
		Audio.sfx("powerup")


func _end(outcome: Dictionary) -> void:
	_over_for = 0.0
	Audio.music("run")   # the battle track fades out over the end banner
	var ending: Array = ENDINGS[outcome["reason"]]
	HUD.banner(ending[0], "warning" if outcome["won"] else "critical")
	if ending[1] != "":
		Link.radio(ending[1])
	GameState.story[Shipments.MISSILES] = fight.missiles
	GameState.hull = fight.rover.hull
	if outcome["won"]:
		Bosses.defeated(BOSS)
	else:
		GameState.story[ATTEMPTS] = int(GameState.story.get(ATTEMPTS, 0)) + 1
		if outcome["reason"] == "wrecked":
			Loadout.on_craft_lost()


func _blast(lane: int, ahead: float) -> void:
	ChaseBlast.spawn(_feed.world, _view.spot(lane, float(_shown["distance"]), ahead), _feed.glitch) \
			.shake.connect(_shake.add)


## Earth missiles in the air: where each will come down, and how soon.
func _draw_markers(d: float) -> void:
	var live := {}
	for m in fight.flying:
		var id: int = m["id"]
		live[id] = true
		if not _markers.has(id):
			var node := Node3D.new()
			var torus := TorusMesh.new()
			torus.inner_radius = 1.25
			torus.outer_radius = 1.33
			node.add_child(ArtKit.part(torus, ArtKit.material(View.CYAN, 0.5, 0.0, 2.0)))
			_feed.world.add_child(node)
			# no tag: the weapons bar counts it down
			_markers[id] = {"node": node, "track": -1}
		_markers[id]["node"].position = _view.spot(m["lane"], d, Fight.AHEAD_M)
	for id: int in _markers.keys():
		if not live.has(id):
			HUD.untrack(_markers[id]["track"])
			_markers[id]["node"].queue_free()
			_markers.erase(id)


func _update_hud() -> void:
	var phase: int = _shown["phase"]
	var wall: Dictionary = fight.arsenal.info(Fight.INTERCEPTOR)
	var spare := "Interceptors %d" % wall["ammo"]
	var detail: String
	var progress: float
	var sub: String
	match phase:
		Fight.BOMBARDMENT:
			detail = "Missile where the front node WILL be"
			progress = 1.0 - float(_shown["nodes"]) / Tuning.SILENCE_NODES
			sub = "Nodes %d · missiles %d · %s" % [_shown["nodes"], fight.missiles, spare]
		Fight.STATIC:
			var laser: String = fight.arsenal.can_fire(Fight.LASER)["reason"]
			if laser == "COOLING":
				laser = "%.0f s" % fight.arsenal.info(Fight.LASER)["cooldown_left"]
			detail = "Laser the one the Solkin mark"
			progress = 0.25
			sub = "Shield %d · laser %s · %s" % [_shown["shield_hits"], laser if laser != "" else "READY", spare]
		Fight.SURGE:
			detail = "Stay alive"
			progress = 0.5
			sub = spare
		_:
			detail = "Drive into the core's lane. Press E"
			progress = 1.0 - float(_shown["core_hits"]) / Tuning.SILENCE_CORE_HITS
			sub = "Core %d · IN SYNC %.0f s" % [_shown["core_hits"], fight.sync_left()]
	HUD.set_objective("THE SILENCE · %s" % Fight.NAMES[phase], detail, progress, sub)
	HUD.set_weapons(weapon_slots())
	HUD.set_status({"hull": _shown["hull"], "hull_max": maxi(fight.rover.hull, int(_shown["hull"])),
		"shield_armed": _shown["shield"], "speed": float(_shown["speed"]) * 3.6})


## The HUD's weapons bar: every weapon of the fight, greyed outside its phase.
func weapon_slots() -> Array:
	var phase: int = _shown["phase"]
	var live := fight.outcome.is_empty()
	var out := []
	for w: Array in WEAPONS:
		var id: String = w[0]
		var slot := {"id": id, "name": w[1], "key": w[2], "ready": 1.0, "count": -1, "lands_in": -1.0}
		match id:
			Fight.MISSILE:
				slot["available"] = live and phase == Fight.BOMBARDMENT and fight.missiles > 0
				slot["count"] = fight.missiles
				slot["ready"] = 1.0 - fight.reload_left(id) / maxf(Combat.weapon(id).reload, 0.01)
				for m in fight.flying:
					var t: float = maxf(m["lands_at"] + Tuning.FEED_DELAY - Link.now, 0.0)
					slot["lands_in"] = t if slot["lands_in"] < 0.0 else minf(slot["lands_in"], t)
			Fight.LANCE:
				if not fight.lance:
					continue
				slot["available"] = live and phase == Fight.SYNC
				slot["ready"] = 1.0 - fight.reload_left(id) / Tuning.SILENCE_LANCE_RELOAD_S
			_:
				var info: Dictionary = fight.arsenal.info(id)
				var data := EarthArsenal.data(id)
				var full := float(data.get("orbit_s", data["cooldown"])) if info["ammo"] == 0 \
						else float(data["cooldown"])
				slot["available"] = live and EarthArsenal.owned(id) > 0 \
						and (phase == Fight.STATIC if id == Fight.LASER else phase != Fight.SYNC)
				slot["count"] = info["ammo"]
				slot["ready"] = 1.0 - float(info["cooldown_left"]) / maxf(full, 0.01)
				slot["lands_in"] = _orbit.countdown(id)
		out.append(slot)
	return out


func _stream(d: float) -> void:
	_build_to(d + VIEW_AHEAD_M)
	_road.prune(d - ROAD_BEHIND_M)
	_scenery.prune(d - ROAD_BEHIND_M)


func _build_to(ahead: float) -> void:
	while _road_to < ahead:
		_road.add_range(_level.road_snapshot(), _road_to, _road_to + Tuning.RUN_ROAD_CHUNK_M, false)
		_road_to += Tuning.RUN_ROAD_CHUNK_M
	while _scenery_to < ahead:
		_scenery.add_range(_scenery_to, _scenery_to + SCENERY_M)
		_scenery_to += SCENERY_M


func _build_world() -> void:
	_feed = FeedView.new()
	add_child(_feed)
	var world := _feed.world
	var env := MarsEnvironment.new()
	world.add_child(env)
	VolcanicLook.dress(env, "hell")
	var ground := VolcanicLook.ground_material("hell")
	_road.child_entered_tree.connect(func(piece: Node) -> void:
		(piece as MeshInstance3D).material_override = ground
		View.Shockwave.refine_piece(piece as MeshInstance3D))
	world.add_child(_road)
	_road.start(_level, -ROAD_BEHIND_M, VIEW_AHEAD_M, -ROAD_BEHIND_M, ROAD_AHEAD_M, false)
	_road_to = VIEW_AHEAD_M
	_scenery = VolcanicScenery.new("hell",
			func(x: float, at: float) -> float: return RunTerrain.height(_level, x, at))
	world.add_child(_scenery)
	_view.crater = func(at: float) -> Vector3: return _scenery.crater_ahead(at)
	world.add_child(_view)
	_view.setup(fight)
	_view.wave.ground = ground
	_rover_view = ROVER.instantiate()
	world.add_child(_rover_view)
	var dressing := RoverDressing.new()
	_rover_view.add_child(dressing)
	dressing.dress(Loadout.chassis, Loadout.modules, Loadout.consumables, false)
	_camera.fov = Tuning.RUN_CAM_FOV
	_camera.far = 1500.0
	world.add_child(_camera)
	_camera.current = true
	var look := BossLook.new()
	world.add_child(look)
	look.applied.connect(_view.set_quality)
	look.setup(env, _camera, "hell")
	_orbit = ArsenalView.new(fight.arsenal, func(lane: int, at: float) -> Vector3:
		return Vector3(RunRover.lane_x(lane), 0.2, -at))
	_orbit.glitch = _feed.glitch
	_orbit.quiet = true   # the weapons bar counts strikes down
	world.add_child(_orbit)
	var board := CanvasLayer.new()
	board.layer = 9
	add_child(board)
	var rhythm := Rhythm.new(fight)
	board.add_child(rhythm)
