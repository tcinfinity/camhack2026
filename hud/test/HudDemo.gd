extends Node
## Fires every HUD component over a simple Mars feed, objective included.
##
## Run:     tools/godot.sh --path . res://hud/test/HudDemo.tscn [-- --mode=mining]
## Keys:    1 notification · 2 banner (random level) · 3 radio line · 4 delay ramp
##          5 clear banner · F4 blackout
## Capture: ... -- --capture=out/hud.png --capture-after=3.2
##          add --blackout-at=2.0 for the loss-of-signal screen, or
##          --glitch-at=2.9 [--glitch-kind=shift|repeat|freeze] for a glitch,
##          --downlink-scale=0 to compare live video (as F8)
##          --teach=<element id> [--teach-at=3.0] for the pause-and-teach overlay
##          --cargo for a prospecting run's counters; --mode=dig | landing
## Commands are sent on a script, so the uplink queue always has chips in it.

const RUN_COMMANDS := ["speed_up", "lane_left", "slow_down", "jump", "lane_right", "use_powerup"]
const MINING_COMMANDS := ["forward", "turn_left", "drill", "turn_right"]
const TEACH_LINES := {
	"delay": "That number is how long our signals take to reach you. It grows the further you go.",
	"packet_line": "Commands go out to the ship; telemetry comes back.",
	"status_light": "Red: sent. Yellow: the craft has it. Green: what you see now includes it.",
}
const POWERUPS := ["shield", "booster", "predictor", "signal_boost", ""]

var _mode := "run"
var _t := 0.0
var _next_send := 0.2
var _sent := 0
var _rover: Node3D
var _world: Node3D
var _passing: Node3D       # hazard rock that drives past the camera
var _pickup: Node3D
var _falling: Node3D
var _shadow: Node3D
var _fall_start := 1.0
var _fall_handle := 0


func _ready() -> void:
	_mode = GameState.arg_value("--mode", "run")
	_build_world()
	Link.reset(2.3 if _mode == "run" else (0.4 if _mode == "launch" else (0.8 if _mode == "landing" else 5.0)))
	Link.set_craft(self)
	HUD.clear()
	HUD.set_mode(_mode)
	HUD.set_telemetry_anchor(_rover)
	Audio.music(_mode)
	if GameState.has_arg("--downlink-scale"):  # before any radio line is queued
		Link.downlink_scale = float(GameState.arg_value("--downlink-scale", "1"))
	_script_alerts()
	if GameState.has_arg("--teach"):  # pause-and-teach on that element at --teach-at
		var id := GameState.arg_value("--teach", "delay")
		get_tree().create_timer(float(GameState.arg_value("--teach-at", "3.0"))).timeout.connect(
				func() -> void: HUD.teach(id, TEACH_LINES.get(id, "This is the %s." % id.replace("_", " "))))
	if GameState.has_arg("--downlink-scale"):
		var scale := Link.downlink_scale
		get_tree().create_timer(1.6).timeout.connect(func() -> void:
			Link.downlink_scale = Debug.DOWNLINK_STEPS[(Debug.DOWNLINK_STEPS.find(scale) + 2) % 3]
			Debug.call("_cycle_downlink_scale"))  # the F8 notification, landing on `scale`
	var glitch_at := float(GameState.arg_value("--glitch-at", "-1"))
	if glitch_at >= 0.0:
		var kind := GameState.arg_value("--glitch-kind", "shift")
		get_tree().create_timer(glitch_at).timeout.connect(func() -> void:
			var feed: FeedView = get_tree().get_first_node_in_group("feed_view")
			feed.glitch._start(kind)
			feed.glitch._ends_at = Link.now + 1.0)  # long enough for a capture
	var blackout_at := float(GameState.arg_value("--blackout-at", "-1"))
	if blackout_at >= 0.0:
		get_tree().create_timer(blackout_at).timeout.connect(
				func() -> void: Link.blackout(Tuning.MINING_BLACKOUT_DURATION))
	if _mode == "run":
		_build_tracked()
	match _mode:
		"run":
			HUD.set_hints("W/S speed · A/D lane · SPACE jump\nE use power-up")
		"launch":
			HUD.set_hints("WASD steer · SPACE throttle")
		"mining":
			HUD.set_hints("Build a program, then UPLOAD")
			Link.send({"type": "program", "name": "SOLUTION 4C", "program": [], "size_bytes": 900})


## Fires each alert component on a timeline so one capture at ~3.2 s shows them all.
func _script_alerts() -> void:
	var tree := get_tree()
	if _mode == "mining":
		HUD.set_program_name("SURVEY-2")
		Link.radio("mining_start")
		tree.create_timer(0.3).timeout.connect(HUD.banner.bind("SOLAR CONJUNCTION IN", "critical", 10.0))
		tree.create_timer(0.6).timeout.connect(HUD.notify.bind("SUPPLY CRATE", "pickup", 6.0, "ORE ×3"))
		return
	Link.radio("run_crest")
	tree.create_timer(0.2).timeout.connect(HUD.notify.bind("DELAY NOW 2.3 s", "delay", 6.0))
	tree.create_timer(0.6).timeout.connect(HUD.notify.bind("CREST AHEAD", "info", 6.0, "then downhill +25% speed"))
	tree.create_timer(1.0).timeout.connect(HUD.notify.bind("SHIELD READY", "powerup", 6.0))
	tree.create_timer(1.3).timeout.connect(HUD.banner.bind("VOLCANO ERUPTION · LANES 2–3", "danger", 6.0))


func get_true_state() -> Dictionary:
	return {"position": _rover.position}


func _process(delta: float) -> void:
	_t += delta
	if _passing != null:
		_move_tracked()
	_rover.rotation.y = sin(_t * 0.6) * 0.3
	if _t >= _next_send:
		_next_send = _t + (0.8 if _mode != "mining" else 2.2)
		var pool := MINING_COMMANDS if _mode == "mining" else RUN_COMMANDS
		if _mode == "launch":
			Link.send({"type": "axis", "x": [1.0, 0.0, -1.0, 0.0][_sent % 4], "y": [0.0, -1.0, 0.0, 0.0][_sent % 4]})
		else:
			Link.send({"type": pool[_sent % pool.size()]})
		_sent += 1
	var uphill := fmod(_t, 12.0) < 6.0
	var step := 4 + int(fmod(_t, 9.0) / 3.0)
	var hull := 3 - int(_t / 8.0) % 3
	if GameState.has_arg("--cargo"):
		var hold := mini(int(_t * 6.0), 40)
		HUD.set_status({"unbanked": hold, "banked": 60, "cargo_max": 40})
	match _mode:
		"dig":
			HUD.set_status({"unbanked": 4, "banked": 0, "cargo_max": 12, "depth": 40.0 + _t * 6.0,
					"battery": 0.71, "hull": 2, "hull_max": 3})
		"landing":
			HUD.set_status({"hull": hull})
		"run":
			HUD.set_status({
				"speed": 30.0 + step * 3.0, "speed_step": step, "speed_steps": 7,
				"slope": 0.5 if uphill else -0.7,
				"slope_label": "UPHILL +8%" if uphill else "DOWNHILL −12%",
				"slope_effect": "speed −20% · commands land closer" if uphill else "speed +25% · commands land further",
				"powerup": POWERUPS[int(_t / 5.0) % POWERUPS.size()],
				"hull": hull, "hull_max": 3, "ore": 12 + int(_t / 2.0),
				"shield_armed": fmod(_t, 10.0) < 6.0,
			})
		"mining":
			HUD.set_status({
				"battery": 1.0 - fmod(_t, 30.0) / 30.0, "hull": hull,
				"ore": int(_t / 2.0), "ore_goal": 20,
			})
		_:
			HUD.set_status({"hull": hull})
	# The objective, with the kind of values each mission passes (see HUD.set_objective).
	var share := fmod(_t / 40.0, 1.0)
	match _mode:
		"dig":
			HUD.set_objective("DEEP DIG · ASH RIDGE", "Reach the Lumenite seam", 0.55, "8 m to the radio shadow")
		"run":
			HUD.set_objective("RUN TO THE MINE", "Reach the mine entrance", 0.35 + 0.6 * share,
					"%.1f km remaining" % (2.8 * (0.65 - 0.6 * share)))
		"mining":
			HUD.set_objective("MINE · LEVEL 4C", "Collect the ore before the link drops",
					int(_t / 2.0) / 20.0, "%d / 20 ore" % int(_t / 2.0))
		_:
			HUD.set_objective("LAUNCH", "Reach orbit through the debris", share, "%d%% to orbit" % roundi(share * 100.0))


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_1:
			HUD.notify("CREST AHEAD", "info", 3.0, "then downhill +25% speed")
		KEY_2:
			HUD.banner(["IMPACT IMMINENT", "SOLAR CONJUNCTION IN 10", "LOSS OF SIGNAL"][randi() % 3],
					["warning", "danger", "critical"][randi() % 3], 5.0)
		KEY_3:
			Link.radio("run_crest")
		KEY_5:
			HUD.clear_banner()
		KEY_4:
			Link.ramp_delay(1.0 if Link.delay > 2.0 else 3.5, 4.0)


## Objects for the tracker: one passes the camera, one falls, one is off-screen.
func _build_tracked() -> void:
	var rock_mesh := SphereMesh.new()
	rock_mesh.radial_segments = 6
	rock_mesh.rings = 3
	_passing = LowPoly.part(rock_mesh, Color("4e2617"))
	_passing.scale = Vector3(1.4, 1.0, 1.2)
	_world.add_child(_passing)
	HUD.track(_passing, "hazard", "ROCK · LANE 1", {"size": Vector3(1.4, 1.0, 1.2), "edge_arrow": true})

	var crystal := PrismMesh.new()
	crystal.size = Vector3(0.5, 0.9, 0.5)
	_pickup = LowPoly.part(crystal, Color("5ce1e6"), Vector3.ZERO, 0.6)
	_world.add_child(_pickup)
	HUD.track(_pickup, "pickup", "ORE ×1", {"size": Vector3(0.6, 0.9, 0.6)})

	var boost := LowPoly.part(crystal, Color("7cffb0"), Vector3(-6.0, 0.45, -18.0), 0.6)
	_world.add_child(boost)
	HUD.track(boost, "powerup", "SHIELD", {"size": Vector3(0.6, 0.9, 0.6)})

	var aside := LowPoly.part(rock_mesh, Color("4e2617"), Vector3(-30.0, 0.5, -8.0))
	_world.add_child(aside)
	HUD.track(aside, "hazard", "DEBRIS", {"edge_arrow": true})

	_falling = LowPoly.part(rock_mesh, Color("4e2617"))
	_world.add_child(_falling)
	var disc := CylinderMesh.new()
	disc.top_radius = 0.5
	disc.bottom_radius = 0.5
	disc.height = 0.02
	disc.radial_segments = 12
	_shadow = LowPoly.part(disc, Color("2a120a"), Vector3(2.4, 0.03, -12.0))
	_world.add_child(_shadow)


func _move_tracked() -> void:
	# Passing rock: 16 m/s down lane 1, every 6 s; at t = 3 s it is just in front.
	var z := -50.0 + 16.0 * fmod(_t, 6.0)
	_passing.position = Vector3(-2.4, 0.5, z)
	_pickup.position = Vector3(0.0, 0.5, -40.0 + 10.0 * fmod(_t, 6.0))
	_pickup.rotation.y = _t * 2.0
	# Falling rock: 3.5 s from the sky into lane 3, then again 1 s later.
	var fall := 3.5
	if _t >= _fall_start + fall + 1.0 or _fall_handle == 0:
		if _fall_handle != 0:
			_fall_start = _t
		HUD.untrack(_fall_handle)
		_fall_handle = HUD.track(_falling, "falling_rock", "",
				{"shadow": _shadow, "lane": 3, "impact_at": Link.now + (_fall_start + fall - _t)})
	var k := clampf((_t - _fall_start) / fall, 0.0, 1.0)
	_falling.position = Vector3(2.4, lerpf(7.0, 0.5, k * k), -12.0)
	_falling.visible = k < 1.0
	var r := lerpf(0.6, 2.6, k)
	_shadow.scale = Vector3(r, 1.0, r)


func _build_world() -> void:
	var feed := FeedView.new()
	add_child(feed)
	var root := Node3D.new()
	feed.world.add_child(root)
	_world = root
	root.add_child(MarsEnvironment.new())
	var ground := PlaneMesh.new()
	ground.size = Vector2(600.0, 600.0)
	root.add_child(LowPoly.part(ground, Color("a04a2e")))
	var road := BoxMesh.new()
	road.size = Vector3(7.0, 0.04, 400.0)
	root.add_child(LowPoly.part(road, Color("73361f"), Vector3(0.0, 0.0, -150.0)))
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.radial_segments = 5
	cone.rings = 1
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in 30:
		var dist := rng.randf_range(8.0, 140.0)
		var rock := LowPoly.part(cone, Color("4e2617").lerp(Color("a04a2e"), 0.5 if dist > 50.0 else 0.0))
		var s := rng.randf_range(6.0, 16.0) if dist > 50.0 else rng.randf_range(0.6, 1.6)
		rock.scale = Vector3(s * 1.5, s * (0.35 if dist > 50.0 else 0.6), s)
		rock.position = Vector3((-1.0 if i % 2 == 0 else 1.0) * rng.randf_range(6.0 + dist * 0.1, 10.0 + dist * 0.6), rock.scale.y, -dist)
		root.add_child(rock)
	_rover = Node3D.new()
	var body := BoxMesh.new()
	body.size = Vector3(1.5, 0.7, 2.0)
	_rover.add_child(LowPoly.part(body, Color("c9ccd4"), Vector3(0.0, 0.75, 0.0)))
	var panel := BoxMesh.new()
	panel.size = Vector3(1.6, 0.06, 1.4)
	_rover.add_child(LowPoly.part(panel, Color("3e64a6"), Vector3(0.0, 1.14, 0.0)))
	root.add_child(_rover)
	var cam := Camera3D.new()
	cam.fov = 60.0
	cam.far = 300.0
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 3.4, 5.5), Vector3(0.0, 0.6, -4.0))
	cam.current = true
