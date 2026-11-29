extends Mission
## Boss 1 (CB-003 §6.2): an arena run against The Mirror in a looping stretch of
## canyon. The rover drives, the boss and its copies keep pace ahead, and its
## rocks and boulders come through the Echo Hurler's rules (enemies/). Finishes
## with {"won": bool}. Not in the Main flow yet.
##
## Run:     tools/godot.sh --path . res://bosses/MirrorArena.tscn [-- --autoplay]
## Keys:    A/D change lane · C dig a trench · 1 2 3 fire the cannon down a lane
## Options: --trust=<n> (default 1), --feed-delay=<s>, --camera-tier=N
##
## Graphics quality (BossLook "canyon", on top of MarsEnvironment): Low is a
## clean, crisp canyon with few motes; Medium adds soft bloom, ambient
## occlusion and light shafts; High has the Mirror's glass mirror the sky and
## its core light the road; Ultra is the warm hazy showpiece: cream aerial haze,
## a big sun bloom, thick shafts, glinting dust, drifting dust banks, tyre
## tracks and dirt off the wheels. Hits burst into sparks and light from Medium.

const MirrorFight := preload("res://bosses/MirrorFight.gd")
const MirrorFigure := preload("res://bosses/MirrorFigure.gd")
const MirrorView := preload("res://bosses/MirrorView.gd")
const Ghost := preload("res://bosses/Ghost.gd")
const ROVER := preload("res://art/rover.tscn")
const BOSS := "mirror"
const ROAD_AHEAD_M := 240.0      # trenches are laid this far ahead
const VIEW_AHEAD_M := 600.0      # the road is drawn this far ahead: a long, clear view
const ROAD_BEHIND_M := 30.0
const ATTACKS_FOR_S := 3600.0   # the Mirror never retreats
const AUTOPLAY_MARGIN_S := 0.2
const CAMERA_TIER := 3
const HINTS := "A/D lane · C trench · 1 2 3 fire down a lane\nShell lands %.1f s after you see it"
const END_HOLD_S := 4.0

var fight: Node                # MirrorFight
var rover := RunRover.new()    # the true rover
var hurler := EchoHurler.new()
var autoplay := false
## {"won": bool} once the fight is over, else empty.
var outcome := {}

var _level := RunLevel.endless("canyon_mirror")
var _feed: FeedView
var _road := RunRoadStream.new()
var _road_to := -ROAD_BEHIND_M
var _view := MirrorView.new()
var _rover_view: Node3D
var _ghost_rover: Node3D
var _figures: Array[Node3D] = []   # [0] is the real one
var _mark := Node3D.new()
var _mark_track := -1
var _frame := Node3D.new()     # rides with the drawn rover: combat space
var _camera: Camera3D
var _dust := RunDust.new()
var _look := BossLook.new()
var _chunk := {}
var _trenches_to := 0.0
var _shown_hp := 0.0
var _shown_hull := Tuning.HULL_MAX
var _seen: Array[Dictionary] = []   # hits not on the feed yet
var _dodged := -1              # hazard id autoplay has answered
var _old_feed_delay := 0.0
var _old_camera_tier := 1
var _ended_at := -1.0


func _ready() -> void:
	autoplay = autoplay or GameState.has_arg("--autoplay")
	var def: BossDef = Bosses.def(BOSS)
	_chunk = Bosses.chunk(def.arena_chunk)
	_old_feed_delay = Tuning.FEED_DELAY
	Tuning.FEED_DELAY = maxf(float(GameState.arg_value("--feed-delay", str(Tuning.FEED_DELAY))), 0.0)
	Link.reset(def.delay)
	Combat.reset()
	Combat.auto_step = false   # stepped here, after the boss has moved
	if GameState.has_arg("--trust"):
		GameState.solkin_trust = int(GameState.arg_value("--trust", "1"))
	_old_camera_tier = GameState.camera_tier
	GameState.camera_tier = CAMERA_TIER
	_level.append_chunk({"slope": 0.0, "length": 100000.0})
	HUD.clear()
	HUD.set_mode("run")
	_build_world()
	fight = MirrorFight.new(def, GameState.solkin_trust, randi())
	add_child(fight)
	_shown_hp = def.hp
	Combat.add_target(fight.body)
	Combat.impact.connect(_on_impact)
	Link.command_arrived.connect(_on_command_arrived)
	Link.set_craft(self)
	add_child(hurler)
	_view.setup(_level, hurler)
	hurler.warned.connect(_view.on_warned)
	hurler.struck.connect(func(h: Dictionary, _hit: bool) -> void: _view.on_struck(h))
	_lay_trenches()
	hurler.start(ATTACKS_FOR_S)
	HUD.banner("THE MIRROR", "danger", 4.0)
	HUD.notify("ITS COPIES ARE FAKE TELEMETRY", "hazard", 6.0, "Fire at the one the Solkin mark")


func _exit_tree() -> void:
	Tuning.FEED_DELAY = _old_feed_delay
	GameState.camera_tier = _old_camera_tier
	Link.command_arrived.disconnect(_on_command_arrived)
	Combat.impact.disconnect(_on_impact)
	Combat.reset()
	Combat.auto_step = true


func get_true_state() -> Dictionary:
	return {"position": Vector3(rover.x, 0.0, -rover.distance), "distance": rover.distance,
		"lane": rover.lane, "hull": rover.hull}


func fire(lane: int) -> void:
	if outcome.is_empty() and Combat.fire("rover_cannon", fight.aim_point(lane)) < 0:
		HUD.notify(Combat.can_fire("rover_cannon")["reason"], "info", 1.0)


func _physics_process(delta: float) -> void:
	rover.step(delta)
	fight.step()
	_lay_trenches()
	if outcome.is_empty():
		hurler.tick(rover)
	Combat.advance(delta)
	if outcome.is_empty():
		if rover.dead():
			_end(false)
		elif autoplay:
			_play()


func _process(delta: float) -> void:
	var shown := Link.displayed_state()
	if shown.is_empty():
		shown = get_true_state()
	var seen_at: float = Link.now - Tuning.FEED_DELAY
	var d := float(shown["distance"])
	var at: Vector3 = shown["position"]
	_shown_hull = int(shown.get("hull", _shown_hull))
	_stream_road(d)
	_frame.position.z = -d
	_rover_view.position = at
	_dust.follow(at, Tuning.RUN_SPEEDS[rover.speed_step], false)
	_camera.position = Vector3(at.x * Tuning.RUN_CAM_LANE_FOLLOW, 6.2, at.z + 9.5)
	_draw_figures(seen_at, d)
	_view.thrower = _figures[0].position + Vector3.UP * MirrorFigure.HEIGHT
	_view.update(shown)
	while not _seen.is_empty() and _seen[0]["at"] <= Link.now:
		_show_hit(_seen.pop_front())
	var markers: TargetMarkers = _frame.get_node("Markers")
	markers.update()
	_update_hud(seen_at)
	if _ended_at >= 0.0 and Link.now - _ended_at >= END_HOLD_S:
		_ended_at = -1.0
		finish(outcome)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("move_left"):
		Link.send({"type": "lane_left"})
	elif event.is_action_pressed("move_right"):
		Link.send({"type": "lane_right"})
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.physical_keycode:
		KEY_1, KEY_2, KEY_3:
			fire(key.physical_keycode - KEY_1)
		KEY_C:
			Link.send({"type": "dig", "label": "Dig trench"})


func _on_command_arrived(cmd: Dictionary) -> void:
	if cmd.get("type", "") == "dig":
		hurler.apply(cmd)
	else:
		rover.apply(cmd)


## Answers what is on screen: steps out of an attack's way, and fires at the
## marked one when the shell would land in the open window.
func _play() -> void:
	for h: Dictionary in hurler.director.pending():
		if h["id"] != _dodged and int(h["lane"]) == rover.lane:
			_dodged = h["id"]
			Link.send({"type": "lane_right" if rover.lane == 0 else "lane_left"})
	if not Combat.can_fire("rover_cannon")["ok"]:
		return
	var seen_at: float = Link.now - Tuning.FEED_DELAY
	var lane: int = fight.marked_lane(seen_at)
	var land: float = Link.now + Combat.command_delay("rover_cannon") \
			+ Combat.weapon("rover_cannon").flight_time
	if lane >= 0 and fight.cycle_at(land) == fight.cycle_at(seen_at) \
			and fight.body.is_open(land - AUTOPLAY_MARGIN_S) and fight.body.is_open(land + AUTOPLAY_MARGIN_S):
		fire(lane)


## The arena chunk repeats: keep its trenches laid well ahead of the rover.
func _lay_trenches() -> void:
	while _trenches_to < rover.distance + ROAD_AHEAD_M:
		for t: Dictionary in _chunk["trenches"]:
			hurler.trenches.append({"lane": int(t["lane"]), "at": _trenches_to + float(t["at"]),
				"length": float(t["length"])})
		_trenches_to += float(_chunk["length"])


func _stream_road(d: float) -> void:
	while _road_to < d + VIEW_AHEAD_M:
		_road.add_range(_level.road_snapshot(), _road_to, _road_to + Tuning.RUN_ROAD_CHUNK_M, false)
		_road_to += Tuning.RUN_ROAD_CHUNK_M
	_road.prune(d - ROAD_BEHIND_M)


func _draw_figures(seen_at: float, d: float) -> void:
	var n: int = fight.cycle_at(seen_at)
	var form: Dictionary = fight.formation(n)
	var before: Dictionary = fight.formation(maxi(n - 1, 0))
	var alive := _shown_hp > 0.0
	for i in _figures.size():
		var figure: Node3D = _figures[i]
		var copy := i - 1
		figure.visible = alive and (i == 0 or copy < form["fakes"].size())
		if not figure.visible:
			continue
		var lane: int = form["real"] if i == 0 else form["fakes"][copy]
		var from: int = before["real"] if i == 0 else \
				(before["fakes"][copy] if copy < before["fakes"].size() else before["real"])
		figure.position = fight.slide(seen_at, lane, from) + Vector3(0.0, 0.0, -d)
		if i > 0:
			Ghost.apply(figure, GameState.camera_tier)
		figure.show_at(fight.body, seen_at)
	Ghost.apply(_ghost_rover, GameState.camera_tier)
	_ghost_rover.visible = alive and form["rover_ghost"] >= 0
	if _ghost_rover.visible:
		_ghost_rover.position = Vector3(RunRover.lane_x(form["rover_ghost"]), 0.0, -d - 2.0)
	var marked: int = fight.marked_lane(seen_at) if alive else -1
	_mark.visible = marked >= 0
	if _mark.visible:
		_mark.position = _figures[0].position + Vector3(0.0, MirrorFigure.HEIGHT + 3.0, 0.0)
		_mark.rotation.y = Link.now * 2.0
	if _mark.visible and _mark_track < 0:
		_mark_track = HUD.track(_mark, "info", "SOLKIN MARK", {"size": Vector3(1.6, 1.8, 1.6)})
	elif not _mark.visible and _mark_track >= 0:
		HUD.untrack(_mark_track)
		_mark_track = -1


func _on_impact(shot: Dictionary, hits: Array) -> void:
	_seen.append({"at": shot["shown_at"], "pos": shot["pos"], "hits": hits})


func _show_hit(seen: Dictionary) -> void:
	var dealt := 0.0
	var weak := false
	for hit: Dictionary in seen["hits"]:
		dealt += hit["dealt"]
		weak = weak or hit["weak"]
	_burst(_frame.position + seen["pos"] + Vector3.UP * (1.8 if dealt > 0.0 else 0.4))
	_shown_hp = maxf(_shown_hp - dealt, 0.0)
	if dealt <= 0.0:
		HUD.notify("PASSED THROUGH", "info", 2.0, "Nothing was there")
	else:
		HUD.notify("CORE HIT" if weak else "ARMOUR HIT", "pickup" if weak else "info", 2.0,
				"−%d" % roundi(dealt))
	if _shown_hp <= 0.0 and outcome.is_empty():
		_end(true)


func _end(won: bool) -> void:
	outcome = {"won": won}
	_ended_at = Link.now
	hurler.active = false
	hurler.director.clear()
	_view.on_ended()
	if won:
		Bosses.defeated(BOSS)
		HUD.banner("THE MIRROR IS DOWN", "warning", END_HOLD_S)
		HUD.notify("TELEMETRY RESTORED", "pickup", END_HOLD_S, "Deep Canyon is back on the link")
	else:
		HUD.banner("ROVER LOST", "critical", END_HOLD_S)
		HUD.notify("MODULES LOST WITH IT", "hazard", END_HOLD_S)


func _update_hud(seen_at: float) -> void:
	HUD.set_hints(HINTS % Combat.lead_time("rover_cannon"))
	var wait: float = fight.body.time_to_open(seen_at)
	var cue := "Core OPEN" if wait == 0.0 else "Core opens in %.1f s" % wait
	HUD.set_objective("THE MIRROR", "Fire at the marked one", 1.0 - _shown_hp / fight.def.hp,
			"%s · %d / %d" % [cue, roundi(_shown_hp), roundi(fight.def.hp)])
	HUD.set_status({"hull": _shown_hull, "hull_max": Tuning.HULL_MAX,
		"speed": Tuning.RUN_SPEEDS[rover.speed_step] * 3.6, "speed_step": rover.speed_step,
		"speed_steps": Tuning.RUN_SPEEDS.size()})


## A shell going off: a glowing ball; from Medium up also sparks and light
## (ChaseHit), with no shake.
func _burst(at: Vector3) -> void:
	var mat := ArtKit.material(Color("ffb06a"), 0.6, 0.0, 2.5)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var ball := ArtKit.part(ArtKit.sphere(1.0, 2.0, 12), mat, at)
	ball.scale = Vector3.ONE * 0.2
	_feed.world.add_child(ball)
	var tween := ball.create_tween().set_parallel()
	tween.tween_property(ball, "scale", Vector3.ONE * 1.4, 0.4).set_ease(Tween.EASE_OUT)
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.4)
	tween.chain().tween_callback(ball.queue_free)
	if GraphicsSettings.level() >= GraphicsSettings.MEDIUM:
		ChaseHit.spawn(_feed.world, at - Vector3.UP * ChaseHit.HEIGHT, false, _feed.glitch)


func _build_world() -> void:
	_feed = FeedView.new()
	add_child(_feed)
	var world := _feed.world
	var env := MarsEnvironment.new()   # BossLook sets the fog: far out, clear air
	world.add_child(env)
	world.add_child(_road)
	_road.start(_level, -ROAD_BEHIND_M, VIEW_AHEAD_M, -ROAD_BEHIND_M, ROAD_AHEAD_M, false)
	_road_to = VIEW_AHEAD_M
	world.add_child(_view)
	for i in Tuning.RUN_LANES:
		var figure: Node3D = MirrorFigure.new()
		world.add_child(figure)
		_figures.append(figure)
	_rover_view = ROVER.instantiate()
	world.add_child(_rover_view)
	_ghost_rover = ROVER.instantiate()
	world.add_child(_ghost_rover)
	var light := ArtKit.material(Color("66e0eb"), 0.3, 0.0, 3.0)
	for flip: float in [0.0, PI]:
		var half := PrismMesh.new()
		half.size = Vector3(0.9, 0.8, 0.9)
		var part := ArtKit.part(half, light, Vector3(0.0, 0.4 if flip == 0.0 else -0.4, 0.0))
		part.rotation.z = flip
		_mark.add_child(part)
	world.add_child(_mark)
	world.add_child(_frame)
	var markers := TargetMarkers.new()
	markers.name = "Markers"
	_frame.add_child(markers)
	_camera = Camera3D.new()
	_camera.fov = 64.0
	_camera.far = 1500.0
	world.add_child(_camera)
	_camera.look_at_from_position(Vector3(0.0, 6.2, 9.5), Vector3(0.0, 1.6, -14.0))
	_camera.current = true
	# The air and the look by graphics quality, after the rig (see the top).
	var air := RunAtmosphere.new()
	air.ground_y = 0.0
	world.add_child(air)
	air.setup(env, _camera)
	world.add_child(_dust)
	world.add_child(_look)
	_look.applied.connect(_on_look_applied)
	_look.setup(env, _camera, "canyon")


func _on_look_applied(quality: int) -> void:
	for figure in _figures:
		figure.set_quality(quality)
