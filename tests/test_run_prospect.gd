extends "res://tests/TestCase.gd"
## Endless prospecting runs in the Run scene (CB-002 §2), stepped by hand.

const DT := 1.0 / 60.0
const SITES: Array[String] = ["plains_of_dust", "ash_ridge", "deep_canyon", "polar_rim"]

var run: Node = null
var result := {}
var done := false
var bot := false
var _bot_lane := 1
var _braking := false
var _handled := {}
var _chassis := ""


func before() -> void:
	Link.auto_step = false
	GameState.demo_mode = false
	_chassis = Loadout.chassis


func after() -> void:
	_free()
	Loadout.set_chassis(_chassis)
	RunState.active = false
	GameState.camera_tier = 1
	Link.reset(0.0)
	Link.auto_step = true
	HUD.set_mode("")


func test_standalone_prospect_uses_the_loadout() -> void:
	Loadout.set_chassis("scrap_bot")
	_start("deep_canyon", 11)
	check(run._endless != null and run._level.is_endless, "endless road")
	check_eq(RunState.kind, "prospect", "RunState begun")
	check_eq(RunState.site_id, "deep_canyon", "site")
	check_eq(run._rover.hull, int(Loadout.stats()["hull"]), "hull from the chassis")
	check_eq(run._level.top_step, int(Loadout.stats()["speed_max"]) - 1, "speed steps from the chassis")
	check_eq(GameState.camera_tier, int(Loadout.stats()["camera_tier"]), "camera from the chassis")
	for i in 4:
		run._rover.apply({"type": "speed_up"})
	check_eq(run._rover.speed_step, run._level.top_step, "no faster than the chassis")


func test_the_story_run_is_still_the_default() -> void:
	run = load("res://missions/run/Run.tscn").instantiate()
	tree.root.add_child(run)
	check(run._endless == null and run._end < INF, "authored level with an end")


func test_world_grows_ahead_is_freed_behind_and_delay_grows() -> void:
	Loadout.set_chassis("pathfinder")
	bot = true
	_start("plains_of_dust", 3)
	var delay0: float = Link.delay
	_tick(60.0)
	var d: float = run._rover.distance
	check(d > 600.0, "drove %.0f m" % d)
	check(run._level.length >= d + Tuning.RUN_AHEAD_M - 130.0, "road ahead")
	var shown: float = Link.displayed_state()["distance"]
	for item: Dictionary in run._course.items:
		check(item["at"] >= shown - Tuning.RUN_BEHIND_M - 1.0, "items behind are freed")
		break
	check(run._course.items.size() < 60 and run._sky.items.size() < 20, "bounded")
	check(Link.delay > delay0 + 0.1, "delay %.2f -> %.2f with distance" % [delay0, Link.delay])


func test_every_site_can_be_driven_at_top_speed_without_a_hit() -> void:
	Loadout.set_chassis("pathfinder")   # the fastest chassis
	for i in SITES.size():
		bot = true
		_start(SITES[i], 20 + i)
		run._rover.apply({"type": "speed_up"})
		_tick(80.0)
		check(run._rover.distance > 900.0, "%s: drove %.0f m" % [SITES[i], run._rover.distance])
		check_eq(run._hits, 0, "%s: no hit seen" % SITES[i])
		check_eq(run._rover.hull, int(Loadout.stats()["hull"]), "%s: hull intact" % SITES[i])
		_free()


func test_losing_the_rover_ends_the_run_and_loses_unbanked_cargo() -> void:
	Loadout.set_chassis("prospector")
	_start("ash_ridge", 5)
	RunState.scoop(5)
	run._rover.hull = 1
	run._rover.damage()
	_tick(Link.delay + Tuning.RUN_RESTART_S + 0.5)
	check(done, "run over")
	check_eq(result.get("reason", ""), "destroyed", "reason")
	check_eq(result.get("lost", 0), 5, "unbanked cargo lost")
	check(not RunState.active, "RunState finished")
	check_eq(Loadout.chassis, Loadout.FREE_CHASSIS, "chassis lost with the rover")


# --- helpers ---------------------------------------------------------------------

func _start(site: String, run_seed: int) -> void:
	done = false
	result = {}
	_handled = {}
	_braking = false
	RunState.begin("prospect", site, int(Loadout.stats()["cargo"]))
	var scene: PackedScene = load("res://missions/run/Run.tscn")
	run = scene.instantiate()
	run.set_meta("seed", run_seed)
	run.finished.connect(func(r: Dictionary) -> void:
		result = r
		done = true)
	tree.root.add_child(run)
	_bot_lane = run._rover.lane


func _free() -> void:
	if run != null:
		run.free()
		run = null
	RunState.active = false


func _tick(seconds: float) -> void:
	for i in maxi(roundi(seconds / DT), 1):
		if done:
			return
		if bot:
			_bot_step()
		Link.advance(DT)
		run._physics_process(DT)
		run._process(DT)


## Dodges like test_run.gd's bot: predicts where a command sent now lands and
## handles the nearest hazard there (reads the TRUE rover; tests only).
func _bot_step() -> void:
	var rover: RunRover = run.true_rover()
	var ghost := RunRover.from_state(rover.get_true_state(), rover.level, rover.end_distance)
	for i in roundi(Link.delay / 0.05):
		ghost.step(0.05)
	var hazards: Array[Dictionary] = []
	for item: Dictionary in run.hazards():
		if _handled.has(item) or (item.has("state") and item["state"] != RunSky.FALLING):
			continue
		hazards.append(item)
	hazards.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["at"] < b["at"])
	# CB-005 aimed asteroids: brake while one is in the air, then speed up again
	var aimed: bool = run.hazards().any(func(h: Dictionary) -> bool:
		return h.get("aim", false) and h["state"] == RunSky.FALLING)
	if aimed != _braking:
		_braking = aimed
		Link.send({"type": "slow_down" if aimed else "speed_up"})
	for item in hazards:
		if item.get("aim", false):
			continue
		if item["at"] < rover.distance:
			_handled[item] = true
			continue
		if item["type"] == "lava":
			if ghost.distance + ghost.speed * Tuning.RUN_JUMP_S * 0.5 >= item["at"]:
				Link.send({"type": "jump"})
				_handled[item] = true
		else:
			var margin := 12.0 if item.has("hit") else Tuning.RUN_BOMB_HIT_M + 12.0
			if ghost.distance + margin >= item["at"]:
				_handled[item] = true
				var blocked: Array[int] = []
				for other: Dictionary in run.hazards():
					if other["type"] != "lava" and absf(other["at"] - item["at"]) < 8.0:
						blocked.append_array(other["lanes"])
				if _bot_lane in blocked:
					var target := _bot_lane
					for lane in Tuning.RUN_LANES:
						if lane not in blocked and (target in blocked
								or absi(lane - _bot_lane) < absi(target - _bot_lane)):
							target = lane
					while _bot_lane != target:
						var left := target < _bot_lane
						Link.send({"type": "lane_left" if left else "lane_right"})
						_bot_lane += -1 if left else 1
		return
