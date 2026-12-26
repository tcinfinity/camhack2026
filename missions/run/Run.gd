extends Mission
## Run to the Mine (build prompt §5.2): a runner under signal delay, on three
## lanes, or five on the harder sites (RunDifficulty.lanes).
##
## The TRUE rover (RunRover) is simulated here and only ever changed by commands
## that arrive through Link. The rover on screen and the camera are drawn from
## Link.displayed_state(), so they are Tuning.FEED_DELAY seconds old (0 = live).
##
## Two kinds of run (CB-002 §2): the authored story run (levels/run_*.json) and
## endless prospecting (RunEndless), picked by RunState.kind when the flow began
## a run, or by --run-kind=prospect [--site=<id>] [--run-seed=<n>] standalone.
## The first prospecting run of a game is the tutorial instead (CB-005, meta
## "tutorial" set by Main, or --run-tutorial): an authored road (RunTutorial)
## with cargo, pause-and-teach beats and checkpoints, so nothing is lost.
##
## Prospecting adds cargo (RunCargo): B sends BANK, R sends RETURN, and the run
## ends when Earth sees the rover reach extraction, lose its hull or run flat.
##
## Extra flags (after `--`): --run-level=01 picks levels/run_<id>.json,
## --run-start=<metres> starts further along the road, --run-send=jump,lane_left
## sends those commands one every Tuning.RUN_CAPTURE_SEND_S, --run-powerup=<kind> starts
## with that power-up in the slot, --run-solkin turns the Solkin encounter on for
## this run (it is off by default), --run-difficulty=<n> sets a prospecting
## run's CB-005 level (all for captures).

const WORLD := preload("res://missions/run/RunWorld.tscn")
const LEVEL_PATH := "res://levels/run_%s.json"
const INPUT_COMMANDS := {
	"move_up": "speed_up", "move_down": "slow_down",
	"move_left": "lane_left", "move_right": "lane_right", "primary": "jump",
	"use_powerup": "use_powerup",
}
const ROVER_ART := preload("res://art/rover.tscn")
const POWERUP_TEXT := {
	"shield": ["SHIELD READY", "absorbs one impact"],
	"booster": ["BOOSTER READY", "short burst of speed"],
	"predictor": ["PREDICTOR READY", "landing ghost for 5 s"],
	"signal_boost": ["SIGNAL BOOST READY", "delay halved for 5 s"],
}
const ROAD_BEHIND_M := 45.0
const ROAD_BEYOND_M := 60.0
const MINE_SETBACK_M := 4.0   # the rover stops this far inside the entrance
const CAVE := preload("res://art/cave_entrance.tscn")
const CAVE_AHEAD_M := 19.0    # the tutorial's rover stops this far short of the cave mouth

var _level: RunLevel
var _rover: RunRover
var _end := 0.0
var _start_state := {}        # what is drawn before the first telemetry arrives
var _rover_view: Node3D
var _camera: Camera3D
var _feed: FeedView
var _markers: RunMarkers
var _guides: RunLaneGuides
var _course: RunCourse
var _sky: RunSky
var _solkin: RunSolkin        # null unless GameState.flag("solkin_encounter")
var _volcano: Node3D
var _env: MarsEnvironment
var _atmosphere: RunAtmosphere   # fog curve, grade and motes on top of _env
var _horizon: RunHorizon         # distant ranges, centred on the camera
var _dust: RunDust               # wheel dust behind the displayed rover
var _plume_until := -1.0      # Link.now when the volcano stops erupting
## Dust storms from the level: {at, length}.
var _storms: Array[Dictionary] = []
var _in_storm := false
var _ghost: Node3D            # predictor power-up (predicted), F5 (TRUE rover)
var _ghost_label := ""
var _ghost_track := -1
var _predictor_left := 0.0
var _signal_boost_left := 0.0
var _shown_powerup := ""
var _shown_shield := false
var _pitch := 0.0
var _elapsed := 0.0
var _hits := 0                # hits Earth has seen, over all restarts
var _shown_hull := Tuning.HULL_MAX
var _shake := 0.0
var _shock := RunShock.new()   # shake and dust from impacts (CB-005)
var _storm_fog := Vector2(Tuning.MARS_FOG_BEGIN, Tuning.MARS_FOG_END)  # without the impact dust
var _camera_upgraded := false   # Mk I -> Mk II happens once per mission, kept across restarts
var _restart_in := -1.0
var _endless: RunEndless      # null on the authored story run and the tutorial
var _tutorial: RunTutorial    # null except on the first surface run
var _end_held := 0.0          # tutorial: seconds stood at the end
var _echo: EchoEncounter      # the miniboss; null on runs without one
var _cannon: RunCannon        # F
var _stats := {}              # Loadout.stats() on prospecting runs
var _cargo: RunCargo          # null on the authored story run only
var _ice: IceTrack            # null off icy sites
var _ice_view: IceView
var _volcanic: VolcanicRun     # null off volcanic sites
var _drops: RunDrops           # prospecting only: what impacts leave behind
var _clear_fog := Vector2(Tuning.MARS_FOG_BEGIN, Tuning.MARS_FOG_END)  # outside storms
var _richness := 1            # of the ground under the DISPLAYED rover
var _clean := 0               # what clean driving adds to a scoop, as Earth knows it
var _bank_sent := false
var _return_sent := false
var _battery_warned := false
var _reach_warned := false
var _hull_max := Tuning.HULL_MAX
var _objective_detail := ""
var _objective_progress := -2.0       # counting down to a checkpoint restart
## Slope changes ahead: {at, from, to}; each is announced once.
var _slope_changes: Array[Dictionary] = []
var _next_slope_change := 0


func _ready() -> void:
	var kind := GameState.arg_value("--run-kind", RunState.kind if RunState.active else "story")
	if get_meta("tutorial", false) or GameState.has_arg("--run-tutorial"):
		_setup_tutorial()
	elif kind == "prospect":
		_setup_prospect()
	else:
		_level = RunLevel.load_file(LEVEL_PATH % GameState.arg_value("--run-level", "01"))
		if _level == null:
			set_process(false)
			set_physics_process(false)
			return
		_end = minf(_level.length, Tuning.pick(Tuning.RUN_LENGTH_M, Tuning.RUN_LENGTH_DEMO_M))
	_build_world()
	_find_slope_changes()
	Link.command_arrived.connect(_on_command_arrived)
	HUD.clear()
	HUD.set_mode("run")
	var cargo_keys := "" if _cargo == null else " · B bank"
	if _endless != null:
		cargo_keys += " · R return (saves %d%%)" % roundi(Tuning.RUN_RETURN_SALVAGE_SHARE * 100.0)
	HUD.set_hints("W/S speed · A/D lane · SPACE jump\nE use power-up · F fire" + cargo_keys)
	HUD.set_telemetry_anchor(_rover_view)
	var start := clampf(float(GameState.arg_value("--run-start", "0")), 0.0, _end)
	if _tutorial != null:
		_tutorial.skip_to(start)
	_start_at(start, Tuning.RUN_DELAY_START if _endless == null
		else RunDifficulty.delay_at(start, _level.difficulty))
	_update_objective(float(_start_state["distance"]), _start_state)
	_rover.pick_powerup(GameState.arg_value("--run-powerup"))
	if _tutorial != null:
		Link.radio("run_tutorial_start")
	else:
		Link.radio("run_start" if _endless == null else "run_prospect")
	if _level.difficulty > 0:
		_announce_difficulty()
	Audio.music("run")
	_send_scripted(GameState.arg_value("--run-send"))


## Prospecting: a generated road for the site, stats from the loadout.
func _setup_prospect() -> void:
	var site := GameState.arg_value("--site", RunState.site_id if RunState.active else "deep_canyon")
	_stats = Loadout.stats()
	_hull_max = maxi(int(_stats.get("hull", Tuning.HULL_MAX)), 1)
	if not RunState.active:
		RunState.begin("prospect", site, int(_stats.get("cargo", 8)))
	var seed_text := GameState.arg_value("--run-seed", str(get_meta("seed",
		Tuning.pick(randi() % 100000, Tuning.RUN_DEMO_SEED))))
	_endless = RunEndless.new()
	add_child(_endless)
	var hard := int(GameState.arg_value("--run-difficulty", str(RunDifficulty.level(site))))
	Tuning.RUN_LANES = RunDifficulty.lanes(hard)
	_level = _endless.setup(site, int(seed_text), float(GameState.arg_value("--run-start", "0")), hard,
		get_meta("chunks", []))
	_level.top_step = clampi(int(_stats.get("speed_max", 3)), 1, Tuning.RUN_SPEEDS.size()) - 1
	_endless.chunk_added.connect(_on_chunk_added)
	if site == "polar_rim":
		_ice = IceTrack.new(_level.surfaces, int(_stats.get("ice_tyres", 0)) > 0)
	_end = INF
	GameState.camera_tier = int(_stats.get("camera_tier", 1))   # the loadout's camera
	_camera_upgraded = true


## CB-005: say how rough this run is; Houston remarks on it the first time.
func _announce_difficulty() -> void:
	HUD.notify("HAZARD LEVEL %d" % _level.difficulty, "hazard", 4.0,
		"%d lanes. Clean driving makes every scoop worth more." % Tuning.RUN_LANES)
	if not GameState.story.get("heard_run_harder", false):
		GameState.story["heard_run_harder"] = true
		Link.radio("run_harder")


## The tutorial: a prospecting run's cargo and loadout on an authored road.
func _setup_tutorial() -> void:
	_stats = Loadout.stats()
	_hull_max = maxi(int(_stats.get("hull", Tuning.HULL_MAX)), 1)
	if not RunState.active:
		RunState.begin("prospect", GameState.arg_value("--site", "deep_canyon"),
			int(_stats.get("cargo", 8)))
	_tutorial = RunTutorial.new(GameState.demo_mode)
	_level = _tutorial.level
	_end = _level.length
	GameState.camera_tier = int(_stats.get("camera_tier", 1))
	_camera_upgraded = true


func is_tutorial() -> bool:
	return _tutorial != null


func tutorial() -> RunTutorial:
	return _tutorial


## The miniboss on prospecting runs (enemies/), once EchoEncounter.wanted():
## --run-echo forces it, and the "echo_demo" meta (HurlerDemo) also equips the rover.
func _add_echo(world: Node3D) -> void:
	if not (EchoEncounter.wanted() or has_meta("echo_demo")):
		return
	_echo = EchoEncounter.new()
	world.add_child(_echo)
	_echo.hurler.hazards = hazards
	_echo.setup(_level, _endless.gen.site_id)
	if has_meta("echo_demo"):
		_echo.demo()


## A new stretch of road: its slope change and dust storms.
func _on_chunk_added(chunk: Dictionary) -> void:
	var segs := _level.segments
	if segs.size() >= 2:
		var prev: float = segs[-2]["slope"]
		var slope: float = segs[-1]["slope"]
		if RunLevel.speed_mult(slope) != RunLevel.speed_mult(prev):
			_slope_changes.append({"at": segs[-1]["start"], "from": prev, "to": slope})
	_add_storms(chunk.get("events", []))
	_cargo.add_chunk(chunk)
	if _ice != null:
		var first := _ice.patches.size()
		_ice.add(chunk.get("surfaces", []))
		_ice_view.build(_level, _ice, first)


func _add_storms(events: Array) -> void:
	for e: Dictionary in events:
		if e.get("type") in ["dust_storm", "blizzard"] and GameState.flag("dust_storm"):
			_storms.append({"at": float(e.get("at", 0.0)), "length": float(e.get("length", 0.0))})


## The run is over (prospecting). Only a destroyed rover takes its craft with
## it; a flat one is recovered but its hold is not, and one that called RETURN
## brings part of the hold home.
func _end_prospect(reason: String) -> void:
	if _finished:
		return
	# the tutorial ends standing still at its goal: the whole hold comes home
	var result := RunState.finish(reason,
		1.0 if _tutorial != null else Tuning.RUN_RETURN_SALVAGE_SHARE)
	RunDifficulty.record(reason)
	var craft_lost := reason == "destroyed"
	if craft_lost:
		Loadout.on_craft_lost()
	result.merge({"hits": _hits, "time": _elapsed, "ore": GameState.ore,
		"pad_banks": _cargo.pad_banks, "craft_lost": craft_lost})
	if _tutorial != null:
		result["tutorial"] = true
		if not GameState.demo_mode:
			GameState.story["teach_first_dig"] = true  # the dig it leads to (DigTeach)
	finish(result)


## (Re)starts the run at `distance` with a fresh rover and a fresh link.
func _start_at(distance: float, delay: float) -> void:
	_rover = RunRover.new() if _ice == null else IceRover.new()
	if _rover is IceRover:
		_rover.ice = _ice
		_rover.drain_mult = Tuning.POLAR_BATTERY_DRAIN_MULT
	_rover.level = _level
	_rover.end_distance = _end
	_rover.distance = distance
	_rover.hull = _hull_max
	_rover.speed_step = mini(Tuning.RUN_START_STEP, _level.top_step)
	_rover.speed = Tuning.RUN_SPEEDS[_rover.speed_step]
	_rover.shield = int(_stats.get("shield", 0)) > 0
	if _endless != null:
		_rover.battery_max = float(_stats.get("battery", 60))
		_rover.battery = _rover.battery_max
		if int(_stats.get("recall", 0)) > 0:
			_rover.return_m = Tuning.RUN_RETURN_RECALL_M
	_start_state = get_true_state()
	_shown_hull = _rover.hull
	_restart_in = -1.0
	_predictor_left = 0.0
	_signal_boost_left = 0.0   # Link.reset puts delay_scale back to 1.0
	_shown_powerup = ""
	_shown_shield = false
	if _endless == null:
		_course.rewind(distance)
		_sky.rewind(distance)
	_plume_until = -1.0
	_markers.reset()
	_next_slope_change = 0
	while _next_slope_change < _slope_changes.size() \
			and _slope_changes[_next_slope_change]["at"] <= distance:
		_next_slope_change += 1
	Link.reset(delay)
	Link.set_craft(self)
	if _endless == null and _tutorial == null:   # the story run's delay climbs
		var mid_speed: float = Tuning.RUN_SPEEDS[Tuning.RUN_START_STEP]
		Link.ramp_delay(Tuning.RUN_DELAY_END, maxf(_end - distance, 1.0) / mid_speed)
	_draw_displayed(0.0)
	_update_status(_start_state)


func _send_scripted(list: String) -> void:
	for type in list.split(",", false):
		await get_tree().create_timer(Tuning.RUN_CAPTURE_SEND_S).timeout
		Link.send({"type": type})


func _build_world() -> void:
	_feed = FeedView.new()
	add_child(_feed)
	var world: Node3D = WORLD.instantiate()
	if _ice != null:
		world.get_node("Markers").set_script(IceMarkers)
	_feed.world.add_child(world)
	var road := RunRoadStream.new()
	road.name = "Road"
	world.add_child(road)
	if _ice != null:
		road.child_entered_tree.connect(func(piece: Node) -> void:
			piece.material_override = PolarLook.ground_material())
	var near := clampf(float(GameState.arg_value("--run-start", "0")), 0.0, _end)
	if _endless == null:
		road.start(_level, -ROAD_BEHIND_M, _end + ROAD_BEYOND_M, near - ROAD_BEHIND_M,
			near + Tuning.RUN_ROAD_NEAR_M)
	_rover_view = world.get_node("Rover")
	_camera = world.get_node("Camera")
	_camera.fov = Tuning.RUN_CAM_FOV
	var mine: Node3D = world.get_node("MineEntrance")
	if _endless == null and _tutorial == null:
		mine.position = Vector3(0.0, _level.height_at(_end), -(_end - MINE_SETBACK_M))
	else:
		mine.visible = false
	if _tutorial != null:   # nothing built yet: a cave in a cliff (CB-005 §2)
		var cave: Node3D = CAVE.instantiate()
		cave.position = Vector3(0.0, _level.height_at(_end), -(_end + CAVE_AHEAD_M))
		world.add_child(cave)
	_guides = RunLaneGuides.new()
	_guides.level = _level
	if _ice != null:
		_guides.colour = RunLaneGuides.ON_SNOW
	world.add_child(_guides)
	_markers = world.get_node("Markers")
	_markers.level = _level
	if _ice != null:
		(_markers as IceMarkers).ice = _ice
	_markers.end_distance = _end
	var dressing: RunDressing = world.get_node("Dressing")
	if _endless == null:
		dressing.build(_level, -ROAD_BEHIND_M, _end + ROAD_BEYOND_M)
	_course = world.get_node("Course")
	_course.molten = _endless != null and VolcanicSite.uses(_endless.gen.site_id)
	if _ice != null:
		_course.ground = PolarLook.ground_material()
	if _endless == null:
		_course.build(_level, _end)
	_course.crate_opened.connect(func(ore: int) -> void:
		HUD.notify("SUPPLY CRATE · ORE ×%d" % ore, "pickup", 3.0))
	_sky = world.get_node("Sky")
	if _endless == null:
		_sky.build(_level, _end)
	else:
		_endless.attach(road, _course, world.get_node("Sky"), dressing, -ROAD_BEHIND_M, near)
	if _endless != null or _tutorial != null:
		_cargo = RunCargo.new()
		world.add_child(_cargo)
		_cargo.build(_level)
	if _endless != null:
		_add_echo(world)
	_cannon = RunCannon.new()
	add_child(_cannon)
	_cannon.setup(_level, _course, _echo, world)
	_sky.eruption_started.connect(_on_eruption_started)
	_sky.impacted.connect(func(at: Vector3) -> void: _shock.hit(_camera.position.distance_to(at)))
	if _endless != null:
		_drops = RunDrops.new()
		_drops.setup(_level, _endless.gen.site_id, _endless.gen.run_seed)
		world.add_child(_drops)
		_sky.impacted.connect(func(at: Vector3) -> void:
			_drops.impact(-at.z, roundi(at.x / Tuning.RUN_LANE_WIDTH + (Tuning.RUN_LANES - 1) * 0.5), _rover))
	_volcano = world.get_node("Volcano")
	_volcano.scale = Tuning.RUN_VOLCANO_SCALE
	_ghost = _make_ghost()
	world.add_child(_ghost)
	_env = world.get_node("MarsEnvironment")
	_atmosphere = RunAtmosphere.new()
	world.add_child(_atmosphere)
	_atmosphere.setup(_env, _camera)
	_horizon = RunHorizon.new()
	world.add_child(_horizon)
	_dust = RunDust.new()
	world.add_child(_dust)
	if _ice != null:
		PolarLook.dress(_env)
		_volcano.visible = false
		_horizon.visible = false   # Mars ridges and dust
		_dust.visible = false
		_ice_view = IceView.new()
		world.add_child(_ice_view)
		_ice_view.build(_level, _ice)
	if _endless != null and VolcanicSite.uses(_endless.gen.site_id):
		_volcanic = VolcanicRun.new()
		world.add_child(_volcanic)
		_volcanic.setup(_level, _env, road)
		_volcano.visible = false
		_horizon.visible = false
		_dust.visible = false
		var fog: Dictionary = VolcanicLook.preset("cinder")["fog"]
		_clear_fog = Vector2(float(fog["begin"]), float(fog["end"]))
		_storm_fog = _clear_fog
	_storms.clear()
	_add_storms(_level.events)
	Debug.spawn_falling_rock.connect(func() -> void: _sky.spawn_rock(_rover))
	if GameState.has_arg("--run-solkin"):
		GameState.flags["solkin_encounter"] = true
	if GameState.flag("solkin_encounter") and _endless == null:
		_solkin = RunSolkin.new()
		world.add_child(_solkin)
		var ui := CanvasLayer.new()
		ui.layer = 5   # crisp, under the HUD
		add_child(ui)
		_solkin.build(_level, _end, ui)


func _unhandled_input(event: InputEvent) -> void:
	if _finished or _level == null or _restart_in >= 0.0:
		return
	var key := event as InputEventKey
	# F and C are read here: the Echo sits inside the feed's SubViewport, which
	# gets no input.
	if key != null and key.pressed and not key.echo and key.physical_keycode == KEY_F:
		var shown := Link.displayed_state()
		_cannon.press(_start_state if shown.is_empty() else shown)
		return
	if _echo != null and key != null and key.pressed and not key.echo \
			and key.physical_keycode == KEY_C:
		_echo.press_dig()
		return
	if _cargo != null and key != null and key.pressed and not key.echo \
			and (key.physical_keycode == KEY_B
				or key.physical_keycode == KEY_R and _endless != null):
		if key.physical_keycode == KEY_B:
			_send_bank()
		else:
			_send_return()
		if is_inside_tree():
			get_viewport().set_input_as_handled()
		return
	for action: String in INPUT_COMMANDS:
		if event.is_action_pressed(action):
			if action == "use_powerup":
				_send_use_powerup()
			else:
				Link.send({"type": INPUT_COMMANDS[action]})
			get_viewport().set_input_as_handled()
			return


## E: use what Earth sees in the slot. The rover ignores it if the slot holds
## something else by the time it arrives; with an empty slot nothing is sent.
func _send_use_powerup() -> void:
	if _shown_powerup == "":
		return
	var title: String = POWERUP_TEXT.get(_shown_powerup, [_shown_powerup.to_upper()])[0]
	Link.send({"type": "use_powerup", "kind": _shown_powerup,
		"label": "USE " + title.trim_suffix(" READY")})


func _send_bank() -> void:
	_bank_sent = true
	Link.send({"type": "bank", "label": "Bank cargo"})


func _send_return() -> void:
	if _return_sent:
		return
	_return_sent = true
	Link.send({"type": "return", "label": "Return"})
	Link.radio("run_return")


## --demo: if nobody has, Houston banks at the first pad and then calls the
## rover home, so the demo run takes about 40 s and always shows one bank.
func _demo_calls(shown_d: float) -> void:
	var first: float = _level.pads[0] if not _level.pads.is_empty() else INF
	if not _bank_sent and shown_d >= first - Tuning.RUN_DEMO_BANK_BEFORE_M:
		_send_bank()
	if shown_d >= float(get_meta("return_after_m", first + Tuning.RUN_DEMO_RETURN_AFTER_M)):
		_send_return()


func _physics_process(delta: float) -> void:
	var from := _rover.distance
	_rover.step(delta)
	_course.collide(_rover, from)
	_sky.tick(_rover)
	if _volcanic != null:
		_volcanic.tick(_rover)
		_drop_from_lava()
	if _drops != null:
		_drops.collide(_rover, from)
	if _cargo != null and RunState.active:
		_cargo.collide(_rover, from)
		RunState.add_distance(_rover.distance - from)
	if _echo != null:
		_echo.tick(_rover)


func _process(delta: float) -> void:
	_elapsed += delta
	var shown := Link.displayed_state()
	if shown.is_empty():
		shown = _start_state
	var shown_d := float(shown["distance"])
	if _endless != null:
		_endless.update(delta, _rover.distance, shown_d)
		_cargo.update_view(delta, shown)
		_cargo.prune(shown_d - Tuning.RUN_BEHIND_M)
		_watch_battery(shown)
		_watch_richness(shown_d)
		_watch_streak(int(shown.get("streak", 0)))
		if int(shown.get("return_at", -1)) >= 0:
			_markers.end_distance = int(shown["return_at"])
		if GameState.demo_mode and _restart_in < 0.0:
			_demo_calls(shown_d)
	elif _cargo != null:
		_cargo.update_view(delta, shown)
		_cargo.prune(shown_d - Tuning.RUN_BEHIND_M)
	_draw_displayed(delta)
	_shock.step(delta, _camera, _shock_is_fair(shown))
	if _echo != null:
		_echo.update_view(shown)
	_cannon.update(delta)
	_guides.update(float(shown["distance"]))
	_markers.update(shown)
	_update_status(shown)
	_update_objective(shown_d, shown)
	_announce_slopes(shown)
	if _ice != null:
		_ice_view.update(shown_d, float(shown.get("speed", 0.0)))
		_ice_view.prune(shown_d - Tuning.RUN_BEHIND_M)
	_watch_hull(int(shown["hull"]))
	_sky.update_view()
	_teach_aimed()
	if _drops != null:
		_drops.update_view(shown_d)
	if _volcanic != null:
		_volcanic.update(_camera, shown_d)
	_update_volcano(shown)
	_update_storm(shown_d, delta)
	_maybe_upgrade_camera(shown_d)
	_update_powerups(shown, delta)
	if _solkin != null:
		_solkin.update(shown_d, delta)
	if _endless != null:
		var fastest: float = Tuning.RUN_SPEEDS[_level.top_step] * Tuning.RUN_SLOPE_DOWN_MULT
		_course.track_range = RunDifficulty.warn_range(
			fastest * RunDifficulty.speed_mult(shown_d, _level.difficulty), Link.delay)
	var ore := _course.update_view(shown_d)
	if ore > 0:
		GameState.ore += ore
		Audio.sfx("pickup")
	var eta := minf(_course.next_hazard_eta(shown_d, float(shown["speed"])), _next_impact_in())
	if eta <= Tuning.GLITCH_HAZARD_GUARD:
		_feed.suppress_glitch(Tuning.GLITCH_HAZARD_GUARD)
	if _restart_in >= 0.0:
		_restart_in -= delta
		if _restart_in < 0.0:
			if _endless != null:
				_end_prospect("battery" if _rover.flat() and not _rover.wrecked else "destroyed")
				return
			_start_at(_level.checkpoint_before(_rover.distance), Link.base_delay)
			HUD.notify("CHECKPOINT", "info", 3.0, "hull restored · link re-established")
		return
	var return_at := int(shown.get("return_at", -1))
	if return_at >= 0 and shown_d >= return_at - 0.05 and int(shown["hull"]) > 0:
		GameState.hull = _rover.hull
		_end_prospect("returned")
		return
	if _tutorial != null:
		_update_tutorial(shown_d, delta)
	elif shown_d >= _end - 0.05:
		GameState.hull = _rover.hull
		finish({"hits": _hits, "time": _elapsed, "ore": GameState.ore})


## Lessons as Earth reaches them; at the end, Houston has their say first.
func _update_tutorial(shown_d: float, delta: float) -> void:
	var beat := {} if HUD.is_teaching() else _tutorial.due(shown_d)
	if not beat.is_empty():
		_tutorial.show_beat(beat, _feed, RunTutorial.focus_on(str(beat.get("focus", "")),
			shown_d, _course, _sky, _cargo))
	if GameState.demo_mode and not _bank_sent and not _level.pads.is_empty() \
			and shown_d >= _level.pads[0] - Tuning.RUN_DEMO_BANK_BEFORE_M:
		_send_bank()
	if shown_d < _end - 0.05:
		return
	if _end_held <= 0.0:
		Link.radio("run_cave")
	_end_held += delta
	if _end_held >= Tuning.RUN_TUTORIAL_END_S:
		GameState.hull = _rover.hull
		_end_prospect("returned")


func _on_eruption_started(lanes: Array[int], seconds: float) -> void:
	_plume_until = Link.now + seconds + Tuning.RUN_ERUPTION_PLUME_S
	HUD.banner("VOLCANO ERUPTION · %s" % lanes_text(lanes), "danger", seconds)
	Audio.sfx("alarm")


## The volcano always sits on the horizon ahead of the displayed rover.
func _update_volcano(shown: Dictionary) -> void:
	var pos: Vector3 = shown["position"]
	_volcano.position = Vector3(0.0, _level.height_at(-pos.z), pos.z) + Tuning.RUN_VOLCANO_OFFSET
	_volcano.erupting = Link.now < _plume_until


## Fog thickens while the DISPLAYED rover is in a dust storm (it is the feed
## that gets dusty). Command markers ignore fog, so they still show.
func _update_storm(shown_d: float, delta: float) -> void:
	var inside := false
	for storm in _storms:
		if shown_d >= storm["at"] and shown_d < storm["at"] + storm["length"]:
			inside = true
	if inside and not _in_storm:
		HUD.notify("DUST STORM", "hazard", 3.0, "visibility down · trust the markers")
	_in_storm = inside
	var target := Tuning.RUN_STORM_FOG if inside \
			else _clear_fog
	var step := Tuning.RUN_STORM_FADE_MPS * delta
	_storm_fog = Vector2(move_toward(_storm_fog.x, target.x, step),
		move_toward(_storm_fog.y, target.y, step))
	var seen := _storm_fog.lerp(_storm_fog.min(Tuning.RUN_IMPACT_FOG), _shock.dust)
	_env.set_visibility(seen.x, seen.y)
	_atmosphere.storm = inverse_lerp(Tuning.MARS_FOG_END, Tuning.RUN_STORM_FOG.y, _env.fog_end)


## No impact shake or dust while another hazard is about to reach the rover.
func _shock_is_fair(shown: Dictionary) -> bool:
	if not GameState.flag("glitches") or Link.is_blackout():
		return false
	var eta := minf(_course.next_hazard_eta(float(shown["distance"]), float(shown.get("speed", 0.0))),
		_next_impact_in())
	return eta > Tuning.GLITCH_HAZARD_GUARD


## A lava bomb that has just struck may leave something too.
func _drop_from_lava() -> void:
	for item: Dictionary in _volcanic.hazards.items:
		if item["type"] == "lava_bomb" and item["state"] == LavaHazards.ACTIVE \
				and not item.has("dropped"):
			item["dropped"] = true
			_drops.impact(item["at"], item["lanes"][0], _rover)


## Seconds until the next thing from above (or the side) strikes.
func _next_impact_in() -> float:
	var eta := _sky.next_impact_in()
	return eta if _volcanic == null else minf(eta, _volcanic.next_impact_in())


## [0, 1] -> "LANES 1–2", [2] -> "LANE 3".
static func lanes_text(lanes: Array[int]) -> String:
	if lanes.size() == 1:
		return "LANE %d" % (lanes[0] + 1)
	var consecutive := lanes[-1] - lanes[0] == lanes.size() - 1
	if consecutive:
		return "LANES %d–%d" % [lanes[0] + 1, lanes[-1] + 1]
	var names := PackedStringArray()
	for lane in lanes:
		names.append(str(lane + 1))
	return "LANES " + ", ".join(names)


## CB-001 §1: the Run raises the camera tier part-way (Mk I -> Mk II). It never
## lowers a tier set higher with F8 or --camera-tier.
func _maybe_upgrade_camera(shown_d: float) -> void:
	if _camera_upgraded or shown_d < Tuning.RUN_CAMERA_UPGRADE_AT:
		return
	_camera_upgraded = true
	var tier := Tuning.RUN_CAMERA_UPGRADE_TIER
	if GameState.camera_tier >= tier:
		return
	GameState.camera_tier = tier
	var info: Dictionary = Tuning.CAMERA_TIERS[tier - 1]
	HUD.notify("CAMERA UPGRADE · %s" % info["name"], "info", 3.5, str(info["label"]))
	Link.radio("run_camera_upgrade")


## Hits and hull breach, as Earth sees them in telemetry.
func _watch_hull(hull: int) -> void:
	if hull >= _shown_hull:
		_shown_hull = hull
		return
	_hits += _shown_hull - hull
	_shown_hull = hull
	_shake = Tuning.RUN_SHAKE_S
	Audio.sfx("impact")
	if hull > 0:
		HUD.notify("HULL HIT", "hazard", 2.5, "hull %d/%d" % [hull, _hull_max])
	elif _restart_in < 0.0:
		_restart_in = Tuning.RUN_RESTART_S
		var text := "HULL BREACH · RESTARTING AT CHECKPOINT" if _endless == null \
			else "ROVER LOST · UNBANKED CARGO GONE"
		HUD.banner(text, "critical", Tuning.RUN_RESTART_S)


# --- Read-only accessors (scenes/DemoPilot.gd and tests) ---------------------
# They expose the TRUE simulation. Do not modify what they return, and never
# use them to draw anything the player sees.

## The TRUE rover (live object: read only). Replaced on a checkpoint restart,
## so call this each frame instead of keeping it.
func true_rover() -> RunRover:
	return _rover


func course() -> RunCourse:
	return _course


func cannon() -> RunCannon:
	return _cannon


## Every hazard item on the road and in the sky (live dictionaries: read only).
## Keys on all: type, kind ("hazard"), lanes: Array[int], at (metres).
## Road items also have hit; sky items have state (RunSky.WAIT / FALLING / DONE)
## and their lanes are only final once FALLING.
func hazards() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item: Dictionary in _course.items + _sky.items:
		if item["kind"] == "hazard":
			out.append(item)
	if _volcanic != null:
		# copies, in RunSky's terms: warned or active lava counts as FALLING
		for item: Dictionary in _volcanic.hazards.items:
			if item["type"] != "ash_cloud":
				var state := RunSky.FALLING
				if item["state"] == LavaHazards.WAIT:
					state = RunSky.WAIT
				elif item["state"] == LavaHazards.DONE:
					state = RunSky.DONE
				out.append({"type": item["type"], "kind": "hazard", "lanes": item["lanes"],
					"at": item["at"], "state": state})
	return out


## Link calls this for every downlink snapshot.
func get_true_state() -> Dictionary:
	var state := _rover.get_true_state()
	if _cargo != null:
		state["unbanked"] = RunState.unbanked
		state["load"] = RunState.load
		state["banked"] = RunState.banked
	return state


## CB-005: the first time an aimed asteroid is in the air, stop and say how to
## dodge it. Once per save; never in --demo.
func _teach_aimed() -> void:
	if GameState.demo_mode or HUD.is_teaching() or GameState.story.get("taught_aim", false):
		return
	for item in _sky.items:
		if item["aim"] and item["state"] == RunSky.FALLING:
			GameState.story["taught_aim"] = true
			var focus := {"node": item["warn"], "size": Vector3(3.0, 0.5, 3.0)}
			HUD.teach_focus = func() -> Rect2: return RunTutorial.screen_rect(_feed, focus)
			var text := StoryText.text("teach", "run_aim")
			Audio.voice(text, "control", "teach:run_aim")
			HUD.teach("world", text)
			return


## The moment the rover on screen reaches richer ground.
func _watch_richness(shown_d: float) -> void:
	var now := RunCargo.richness_at(shown_d)
	if now <= _richness:
		return
	_richness = now
	add_child(RunRicherTitle.new(now))
	HUD.notify("RICHER GROUND ×%d" % now, "pickup", 5.0, "watch the battery")
	Audio.sfx("chime")
	Link.radio("run_richer" if now == 2 else "run_richest")


## A longer clean streak raises what a scoop is worth; a hit ends it.
func _watch_streak(streak: int) -> void:
	var now := _cargo.worth(0.0, streak) - RunCargo.richness_at(0.0)
	if now > _clean:
		HUD.notify("CLEAN DRIVING +%d" % now, "pickup", 3.0, "each scoop is worth %d more until you hit something" % now)
		Audio.sfx("chime")
	elif now < _clean:
		HUD.notify("STREAK LOST", "hazard", 2.0, "scoops are back to normal")
	_clean = now


## Earth hears about the battery like everything else: through the feed.
func _watch_battery(shown: Dictionary) -> void:
	var left := float(shown.get("battery", 1.0))
	if left <= 0.0 and _restart_in < 0.0:
		_restart_in = Tuning.RUN_RESTART_S
		HUD.banner("BATTERY EMPTY · CARGO LOST, ROVER RECOVERED", "critical", Tuning.RUN_RESTART_S)
		Audio.sfx("alarm")
	elif left <= Tuning.RUN_BATTERY_LOW and not _battery_warned:
		_battery_warned = true
		HUD.notify("BATTERY LOW", "hazard", 4.0, "bank at a pad, or R saves %d%%"
			% roundi(Tuning.RUN_RETURN_SALVAGE_SHARE * 100.0))
		Audio.sfx("alarm")


func _on_command_arrived(cmd: Dictionary) -> void:
	if cmd.get("type") == "reply":
		if _solkin != null:
			_solkin.on_reply_arrived(cmd)
		return
	if cmd.get("type") != "use_powerup":
		_rover.apply(cmd)
		return
	match _rover.use_powerup(str(cmd.get("kind", ""))):
		"shield":
			HUD.notify("SHIELD ARMED", "powerup", 3.0, "absorbs the next impact")
		"booster":
			HUD.notify("BOOSTER", "powerup", 3.0,
				"+%d%% speed for %.0f s" % [roundi((Tuning.RUN_BOOST_MULT - 1.0) * 100.0), Tuning.RUN_BOOST_S])
		"predictor":
			_predictor_left = Tuning.RUN_PREDICTOR_S
			HUD.notify("PREDICTOR ONLINE", "powerup", 3.0, "ghost: where a command sent now lands")
		"signal_boost":
			_signal_boost_left = Tuning.RUN_SIGNAL_BOOST_S   # _update_powerups ramps the scale
			HUD.notify("SIGNAL BOOST", "powerup", 3.0, "delay halved for 5 s")


## Slot, ready notices and timed effects. The slot comes from telemetry.
func _update_powerups(shown: Dictionary, delta: float) -> void:
	var slot := str(shown.get("powerup", ""))
	if slot != _shown_powerup and slot != "":
		var text: Array = POWERUP_TEXT.get(slot, [slot.to_upper(), ""])
		var sub: String = text[1]
		if bool(shown.get("shield", false)) and slot != "shield":
			sub = "shield still armed · " + sub
		HUD.notify(text[0], "powerup", 3.0, sub)
		Audio.sfx("powerup")
	_shown_powerup = slot
	var shield := bool(shown.get("shield", false))
	if _shown_shield and not shield and int(shown["hull"]) >= _shown_hull:
		HUD.notify("SHIELD ABSORBED IMPACT", "powerup", 2.5)
	_shown_shield = shield
	_signal_boost_left = maxf(_signal_boost_left - delta, 0.0)
	_ramp_delay_scale(delta)
	_predictor_left = maxf(_predictor_left - delta, 0.0)
	_update_ghost(shown)


## F5 shows the TRUE rover. The predictor shows where the rover will be when a
## command sent now arrives, worked out from what Earth sees and has sent.
func _update_ghost(shown: Dictionary) -> void:
	var label := ""
	if Debug.show_ghost:
		label = "est. true position"
		_ghost.position = Link.true_state().get("position", _ghost.position)
	elif _predictor_left > 0.0:
		label = "send now, lands here"
		# The drawn state is interpolated: its own "t" is how old it really is.
		var age: float = Link.now - float(shown["t"]) if shown.has("t") else Link.displayed_age()
		var there := _markers.craft_at(shown, Link.link_time - age,
			Link.link_time + Link.delay)
		_ghost.position = Vector3(there.x, there.road_height() + there.jump_height, -there.distance)
	_ghost.visible = label != ""
	if label == _ghost_label:
		return
	_ghost_label = label
	if _ghost_track >= 0:
		HUD.untrack(_ghost_track)
		_ghost_track = -1
	if label != "":
		_ghost_track = HUD.track(_ghost, "info", label, {"size": Vector3(2.0, 2.2, 2.4)})


## Signal boost eases delay_scale in and out. A sudden step bunches the
## downlink (the displayed rover jumps ~10 m) or starves it (a 0.8 s freeze);
## changing the delay by at most RUN_SIGNAL_BOOST_RATE seconds per second keeps
## the picture moving at between 0.6x and 2.5x speed during the ramp.
func _ramp_delay_scale(delta: float) -> void:
	var target := Tuning.RUN_SIGNAL_BOOST_SCALE if _signal_boost_left > 0.0 else 1.0
	if is_equal_approx(Link.delay_scale, target):
		return
	var step := Tuning.RUN_SIGNAL_BOOST_RATE * delta / maxf(Link.base_delay, 0.01)
	Link.delay_scale = move_toward(Link.delay_scale, target, step)


## A see-through copy of the rover for the true position.
func _make_ghost() -> Node3D:
	var ghost: Node3D = ROVER_ART.instantiate()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.92, 0.95, 1.0, 0.35)
	mat.disable_fog = true
	for child in ghost.get_children():
		if child is MeshInstance3D:
			child.material_override = mat
	ghost.visible = false
	return ghost


## Places the visible rover and the camera from what Earth has received so far.
func _draw_displayed(delta: float) -> void:
	var pos: Vector3 = Link.displayed_state().get("position", _start_state["position"])
	var d := -pos.z
	var target_pitch := atan(_level.slope_at(d))
	_pitch = target_pitch if delta <= 0.0 else lerpf(
		_pitch, target_pitch, 1.0 - exp(-Tuning.RUN_PITCH_FOLLOW * delta))
	# Bumps (visual only): ride on them, pitch and roll with the wheels.
	var bump := RunTerrain.bump(pos.x, d)
	var w := Tuning.RUN_WHEEL_X
	var bump_pitch := atan((RunTerrain.bump(pos.x, d + w) - RunTerrain.bump(pos.x, d - w)) / (2.0 * w))
	var roll := atan((RunTerrain.bump(pos.x + w, d) - RunTerrain.bump(pos.x - w, d)) / (2.0 * w))
	_rover_view.position = pos + Vector3(0.0, bump, 0.0)
	_rover_view.rotation = Vector3(_pitch + bump_pitch * Tuning.RUN_BUMP_TILT, 0.0,
		roll * Tuning.RUN_BUMP_TILT)
	var cam_x := pos.x * (Tuning.RUN_CAM_LANE_FOLLOW if Tuning.RUN_LANES <= Tuning.RUN_LANES_BASE \
		else Tuning.RUN_CAM_LANE_FOLLOW_WIDE)
	var road_y := _level.height_at(d) + bump * Tuning.RUN_BUMP_CAM
	_camera.position = Vector3(cam_x, road_y + Tuning.RUN_CAM_HEIGHT, pos.z + Tuning.RUN_CAM_BACK)
	# Aim level with the rover's road height so hills rise and crests drop in view.
	_camera.look_at(Vector3(cam_x, road_y, pos.z - Tuning.RUN_CAM_LOOK_AHEAD))
	if _shake > 0.0:
		_shake = maxf(_shake - delta, 0.0)
		var k := _shake / Tuning.RUN_SHAKE_S * Tuning.RUN_SHAKE_M
		_camera.position += Vector3(randf_range(-k, k), randf_range(-k, k), 0.0)
	_horizon.follow(_camera.position, _level.height_at(d))
	var road := _level.height_at(d) + bump
	var speed := float(Link.displayed_state().get("speed", _start_state.get("speed", 0.0)))
	_dust.follow(Vector3(pos.x, road, pos.z), speed, pos.y > _level.height_at(d) + 0.15)


## Top-right objective (HUD.set_objective): progress along the course as Earth
## sees it. Re-sent only when what it shows changes.
func _update_objective(shown_d: float, shown: Dictionary) -> void:
	if _endless != null:
		var far := relay_text(shown_d)
		var pad := _endless.next_pad(shown_d) - shown_d
		var reach := reach_m(shown)
		var text := pad_text(pad, reach)
		_warn_out_of_reach(pad, reach, shown)
		if far + text != _objective_detail:
			_objective_detail = far + text
			HUD.set_objective("PROSPECTING", text, -1.0, far)
		return
	var progress := clampf(shown_d / maxf(_end, 1.0), 0.0, 1.0)
	var detail := remaining_text(_end - shown_d)
	var title := "RUN TO THE MINE" if _tutorial == null else "SURVEY THE RIDGE"
	var goal := "Reach the mine entrance" if _tutorial == null else "Find what is under the ridge"
	if detail == _objective_detail and absf(progress - _objective_progress) < 0.002:
		return
	_objective_detail = detail
	_objective_progress = progress
	HUD.set_objective(title, goal, progress, detail)


## Metres the battery Earth sees still covers on this site (the cold drains it).
func reach_m(shown: Dictionary) -> float:
	var drain := 1.0 if _ice == null else Tuning.POLAR_BATTERY_DRAIN_MULT
	return RunRover.reach_m(shown, float(_stats.get("battery", 60)) / drain)


## The prospecting objective: is the next pad inside the battery's reach?
static func pad_text(pad_m: float, reach_m: float) -> String:
	var pad := ceili(pad_m / 10.0) * 10
	var reach := floori(maxf(reach_m, 0.0) / 10.0) * 10
	if reach_m < pad_m:
		return "Pad %d m · reach %d m · TOO FAR" % [pad, reach]
	return "Next pad %d m · reach %d m" % [pad, reach]


## The next pad is beyond the battery but RETURN's extraction is not.
static func advise_return(pad_m: float, reach: float, return_m: float) -> bool:
	return reach < pad_m and reach >= return_m


## Once: the next pad is not worth driving for.
func _warn_out_of_reach(pad: float, reach: float, shown: Dictionary) -> void:
	if _reach_warned or int(shown.get("return_at", -1)) >= 0 \
			or not advise_return(pad, reach, _rover.return_m):
		return
	_reach_warned = true
	HUD.notify("NEXT PAD OUT OF REACH", "hazard", 4.0, "R: return now, save %d%% of the hold"
		% roundi(Tuning.RUN_RETURN_SALVAGE_SHARE * 100.0))
	Audio.sfx("alarm")


## 1840 -> "1.8 km remaining", 460 -> "460 m remaining" (metres to the nearest 10).
static func remaining_text(metres: float) -> String:
	metres = maxf(metres, 0.0)
	if metres >= 1000.0:
		return "%.1f km remaining" % (metres / 1000.0)
	return "%d m remaining" % (roundi(metres / 10.0) * 10)


## 1840 -> "1.8 km from the relay", 460 -> "460 m from the relay".
static func relay_text(metres: float) -> String:
	if metres >= 1000.0:
		return "%.1f km from the relay" % (metres / 1000.0)
	return "%d m from the relay" % (floori(maxf(metres, 0.0) / 10.0) * 10)


## Status panel, from the DISPLAYED state (what Earth knows).
func _update_status(shown: Dictionary) -> void:
	HUD.set_status(status_values(shown))


## The HUD.set_status values for a displayed state.
func status_values(shown: Dictionary) -> Dictionary:
	var d := float(shown["distance"])
	var slope := _level.slope_at(d)
	var status := {
		"speed": float(shown.get("speed", 0.0)) * Tuning.RUN_KMH_PER_MPS,
		"speed_step": int(shown.get("speed_step", Tuning.RUN_START_STEP)) + 1,
		"speed_steps": _level.top_step + 1,
		"slope": clampf(slope / Tuning.RUN_SLOPE_ICON_FULL, -1.0, 1.0),
		"hull": int(shown.get("hull", _hull_max)), "hull_max": _hull_max,
		"ore": GameState.ore,
		"powerup": str(shown.get("powerup", "")) if str(shown.get("powerup", "")) != "" \
			else ("shield" if shown.get("shield", false) else ""),
		"shield_armed": bool(shown.get("shield", false)),   # new key: see PR, routed to Worker A
	}
	status.merge(slope_status(slope))
	if _cargo != null:
		status["unbanked"] = int(shown.get("unbanked", 0))
		status["load"] = int(shown.get("load", 0))
		status["richness"] = _cargo.worth(d, int(shown.get("streak", 0)))
		status["banked"] = int(shown.get("banked", 0))
		status["cargo_max"] = RunState.cargo_max
	if _endless != null:
		status["battery"] = float(shown.get("battery", 1.0))
	return status


## {slope_label, slope_effect} for the status panel.
static func slope_status(slope: float) -> Dictionary:
	var mult := RunLevel.speed_mult(slope)
	if mult < 1.0:
		return {"slope_label": "UPHILL " + _percent(slope),
			"slope_effect": "speed %s · commands land closer" % _percent(mult - 1.0)}
	if mult > 1.0:
		return {"slope_label": "DOWNHILL " + _percent(slope),
			"slope_effect": "speed %s · commands land further" % _percent(mult - 1.0)}
	return {"slope_label": "FLAT", "slope_effect": ""}


func _find_slope_changes() -> void:
	var prev := 0.0
	for seg in _level.segments:
		var slope: float = seg["slope"]
		if seg["start"] > 0.0 and seg["start"] < _end \
				and RunLevel.speed_mult(slope) != RunLevel.speed_mult(prev):
			_slope_changes.append({"at": seg["start"], "from": prev, "to": slope})
		prev = slope


## Notifies about Tuning.RUN_SLOPE_WARN_S before the displayed rover reaches a change.
func _announce_slopes(shown: Dictionary) -> void:
	if _next_slope_change >= _slope_changes.size():
		return
	var change := _slope_changes[_next_slope_change]
	var d := float(shown["distance"])
	var v := maxf(float(shown.get("speed", 0.0)), 0.1)
	if (change["at"] - d) / v > Tuning.RUN_SLOPE_WARN_S:
		return
	_next_slope_change += 1
	var notice := slope_notice(change["from"], change["to"])
	HUD.notify(notice[0], "info", 3.0, notice[1])


## [text, subtext] for a slope change from grade `from` to grade `to`.
static func slope_notice(from: float, to: float) -> Array[String]:
	var m_from := RunLevel.speed_mult(from)
	var m_to := RunLevel.speed_mult(to)
	var effect := "speed %s" % _percent(m_to - 1.0) if m_to != 1.0 else "speed back to normal"
	if m_to < 1.0:
		return ["UPHILL AHEAD · " + _percent(to), effect + " · commands land closer"]
	if m_from < 1.0 and m_to > 1.0:
		return ["CREST AHEAD", "then downhill %s speed" % _percent(m_to - 1.0)]
	if m_to > 1.0:
		return ["DOWNHILL AHEAD · " + _percent(to), effect + " · commands land further"]
	if m_from < 1.0:
		return ["CREST AHEAD", "level ground · " + effect]
	return ["DIP AHEAD", "level ground · " + effect]


## 0.08 -> "+8%", -0.2 -> "−20%".
static func _percent(fraction: float) -> String:
	var p := roundi(fraction * 100.0)
	return ("+%d%%" % p) if p >= 0 else ("−%d%%" % -p)
