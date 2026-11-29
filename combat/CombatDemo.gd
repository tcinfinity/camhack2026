extends Node
## Test arena for CB-003 §4: one rhythmic target, the cannon, the lance and the
## auto-turret. Stands alone; nothing here is in the Main flow. Owner: WS-2.
##
## Run:     tools/godot.sh --path . res://combat/CombatDemo.tscn [-- --autoplay]
## Keys:    A/D aim lane · SPACE cannon · E lance · W turret on/off
## Options: --feed-delay=<s> (default 0, a live feed), --camera-tier=N
## Capture: ... -- --autoplay --capture=out/combat.png --capture-after=6.0

const RhythmTarget := preload("res://combat/RhythmTarget.gd")
const ROVER := preload("res://art/rover.tscn")
const DELAY := 1.4
const COOLANT := 3
const AUTOPLAY_MARGIN_S := 0.2   # autoplay only fires well inside a window
const TRACER_S := 0.25
const HINTS := "A/D aim · SPACE cannon · E lance · W turret\n%s"

var target: Node3D             # RhythmTarget
var markers: TargetMarkers
var aim_lane := 1

var _feed: FeedView
var _rover: Node3D
var _autoplay := false
var _shown_hp := 0.0
var _seen: Array[Dictionary] = []   # hits not on the feed yet: {at, shot, hits}
var _old_feed_delay := 0.0


func _ready() -> void:
	_autoplay = GameState.has_arg("--autoplay")
	_old_feed_delay = Tuning.FEED_DELAY
	Tuning.FEED_DELAY = maxf(float(GameState.arg_value("--feed-delay", str(Tuning.FEED_DELAY))), 0.0)
	Link.reset(DELAY)
	Combat.reset()
	Combat.auto_step = false   # stepped here, after the target has moved
	Combat.coolant = COOLANT
	Combat.turret_on = _autoplay
	Link.set_craft(self)
	GameState.camera_tier = 3
	HUD.clear()
	HUD.set_mode("run")
	_build_world()
	target = RhythmTarget.new(Combat.data["demo_target"])
	_feed.world.add_child(target)
	_feed.world.add_child(target.hit_box)
	_place_body()
	Combat.add_target(target.body)
	_shown_hp = target.body.hp
	markers = TargetMarkers.new()
	_feed.world.add_child(markers)
	Combat.impact.connect(_on_impact)
	HUD.notify("ECHO IN RANGE", "hazard", 4.0, "Fire early: your shot lands late")


func _exit_tree() -> void:
	Tuning.FEED_DELAY = _old_feed_delay
	Combat.impact.disconnect(_on_impact)
	Combat.reset()
	Combat.auto_step = true


func get_true_state() -> Dictionary:
	return {"position": _rover.position}


func aim_target() -> Vector3:
	return Vector3(RhythmTarget.lane_x(aim_lane), 0.0, target.hit_box.position.z)


func _physics_process(delta: float) -> void:
	_place_body()
	Combat.advance(delta)
	if _autoplay:
		_play()


func _process(delta: float) -> void:
	var seen_at: float = Link.now - Tuning.FEED_DELAY
	target.show_at(seen_at, delta)
	while not _seen.is_empty() and _seen[0]["at"] <= Link.now:
		_show_hit(_seen.pop_front())
	markers.set_aim("rover_cannon", aim_target())
	markers.update()
	_update_hud()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("move_left"):
		aim_lane = maxi(aim_lane - 1, 0)
	elif event.is_action_pressed("move_right"):
		aim_lane = mini(aim_lane + 1, Tuning.RUN_LANES - 1)
	elif event.is_action_pressed("primary"):
		_shoot("rover_cannon")
	elif event.is_action_pressed("use_powerup"):
		_shoot("tachyon_lance")
	elif event.is_action_pressed("move_up"):
		Combat.turret_on = not Combat.turret_on


func _shoot(id: String) -> void:
	var state: Dictionary = Combat.can_fire(id)
	if not state["ok"]:
		HUD.notify(state["reason"], "info", 1.0, Combat.weapon(id).name)
		return
	Combat.fire(id, aim_target())


## Fires each weapon when its hit would land inside a weak window, aiming where
## the target will be then. The lance saves itself for every third window.
func _play() -> void:
	for id: String in ["rover_cannon", "tachyon_lance"]:
		if not Combat.can_fire(id)["ok"]:
			continue
		var land: float = Link.now + Combat.command_delay(id) + Combat.weapon(id).flight_time
		if not (target.body.is_open(land - AUTOPLAY_MARGIN_S) and target.body.is_open(land + AUTOPLAY_MARGIN_S)):
			continue
		if id == "tachyon_lance" and floori(land / target.body.cycle_s) % 3 != 2:
			continue
		aim_lane = target.lane_at(land)
		Combat.fire(id, aim_target())


func _place_body() -> void:
	target.hit_box.position = target.position_at(Link.now)


func _on_impact(shot: Dictionary, hits: Array) -> void:
	_seen.append({"at": shot["shown_at"], "shot": shot, "hits": hits})
	_seen.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["at"] < b["at"])


func _show_hit(seen: Dictionary) -> void:
	var shot: Dictionary = seen["shot"]
	var id: String = shot["weapon"]
	var at: Vector3 = shot["pos"]
	var muzzle := _rover.position + Vector3(0.0, 2.1, -0.8)
	match id:
		"auto_turret":
			_tracer(muzzle, at + Vector3.UP * RhythmTarget.HEIGHT, Color("ffe14d"), 0.05)
		"tachyon_lance":
			_tracer(muzzle, at + Vector3(0.0, RhythmTarget.HEIGHT, -20.0), Color("66e0eb"), 0.3)
		_:
			_burst(at + Vector3.UP * 0.4, 1.2)
	var dealt := 0.0
	var weak := false
	for hit: Dictionary in seen["hits"]:
		dealt += hit["dealt"]
		weak = weak or hit["weak"]
	if dealt > 0.0:
		target.flash()
		_shown_hp = maxf(_shown_hp - dealt, 0.0)
	if id != "auto_turret":
		HUD.notify("WEAK POINT HIT" if weak else ("ARMOUR HIT" if dealt > 0.0 else "MISSED"),
				"pickup" if weak else "info", 2.0, "−%d" % roundi(dealt) if dealt > 0.0 else "")
	if _shown_hp <= 0.0 and target.visible:
		target.visible = false
		_burst(at + Vector3.UP * RhythmTarget.HEIGHT, 3.5)
		HUD.banner("ECHO DRIVEN OFF", "warning", 4.0)


func _tracer(from: Vector3, to: Vector3, color: Color, width: float) -> void:
	var box := BoxMesh.new()
	box.size = Vector3(width, width, from.distance_to(to))
	var mat := ArtKit.material(color, 0.3, 0.0, 3.0)
	var beam := ArtKit.part(box, mat)
	_feed.world.add_child(beam)
	beam.look_at_from_position((from + to) * 0.5, to)
	get_tree().create_timer(TRACER_S if width > 0.1 else 0.08).timeout.connect(beam.queue_free)


func _burst(at: Vector3, radius: float) -> void:
	var mat := ArtKit.material(Color("ffb06a"), 0.6, 0.0, 2.5)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var ball := ArtKit.part(ArtKit.sphere(1.0, 2.0, 12), mat, at)
	ball.scale = Vector3.ONE * 0.2
	_feed.world.add_child(ball)
	var tween := ball.create_tween().set_parallel()
	tween.tween_property(ball, "scale", Vector3.ONE * radius, 0.4).set_ease(Tween.EASE_OUT)
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.4)
	tween.chain().tween_callback(ball.queue_free)


func _update_hud() -> void:
	var body: Damageable = target.body
	var lance: int = Combat.charges("tachyon_lance")
	var lines := "Cannon %s\nLance %d/3 · coolant %d\nTurret %s · heat %d%%" % [
		"reloading" if Combat.reload_left("rover_cannon") > 0.0 else "ready",
		lance, Combat.coolant, "ON" if Combat.turret_on else "off",
		roundi(Combat.heat("auto_turret") * 100.0)]
	HUD.set_hints(HINTS % lines)
	var seen_at: float = Link.now - Tuning.FEED_DELAY
	var wait := body.time_to_open(seen_at)
	var cue := "Core OPEN" if wait == 0.0 else "Core opens in %.1f s" % wait
	HUD.set_objective("COMBAT ARENA", "Hit the core while it is open",
			1.0 - _shown_hp / target.max_hp,
			"%s · Echo %d / %d" % [cue, roundi(_shown_hp), roundi(target.max_hp)])
	HUD.set_status({"hull": 3, "hull_max": 3})


func _build_world() -> void:
	_feed = FeedView.new()
	add_child(_feed)
	var world := _feed.world
	var env := MarsEnvironment.new()
	env.fog_begin = 60.0   # the arena is small: keep the target clear of the haze
	env.fog_end = 320.0
	world.add_child(env)
	var ground := PlaneMesh.new()
	ground.size = Vector2(400.0, 400.0)
	world.add_child(ArtKit.part(ground, ArtKit.material(Color("a8603f"), 0.95)))
	var road := BoxMesh.new()
	road.size = Vector3(Tuning.RUN_LANE_WIDTH * Tuning.RUN_LANES, 0.02, 120.0)
	world.add_child(ArtKit.part(road, ArtKit.material(Color("7a432e"), 0.9), Vector3(0, 0.01, -50)))
	var line := BoxMesh.new()
	line.size = Vector3(0.08, 0.02, 2.0)
	var paint := ArtKit.material(Color("d9b79c"), 0.8)
	for lane in [-0.5, 0.5]:
		for i in 24:
			world.add_child(ArtKit.part(line, paint,
					Vector3(lane * Tuning.RUN_LANE_WIDTH, 0.03, 6.0 - i * 5.0)))
	var boulder := SphereMesh.new()
	boulder.radial_segments = 7
	boulder.rings = 4
	var stone := ArtKit.material(Color("6b3a28"), 0.95)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 60:
		var side := -1.0 if i % 2 == 0 else 1.0
		var rock := ArtKit.part(boulder, stone,
				Vector3(side * rng.randf_range(8.0, 40.0), 0.0, rng.randf_range(-90.0, 4.0)))
		rock.scale = Vector3.ONE * rng.randf_range(0.6, 3.5)
		world.add_child(rock)
	_rover = ROVER.instantiate()
	world.add_child(_rover)
	var cam := Camera3D.new()
	cam.fov = 62.0
	world.add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 6.0, 9.0), Vector3(0.0, 0.8, -12.0))
	cam.current = true
