extends "res://tests/TestCase.gd"
## CB-005: the volcanic hook in the Run (Ash Ridge): its own road pool and look,
## lava hazards that hit the true rover, and the difficulty curve unlocking
## the harder lava kinds.

const DT := 1.0 / 60.0

var run: Node = null
var _story: Dictionary


func before() -> void:
	Link.auto_step = false
	_story = GameState.story
	GameState.story = {}
	GameState.demo_mode = false


func after() -> void:
	_free()
	GameState.story = _story
	GameState.camera_tier = 1
	Link.reset(0.0)
	Link.auto_step = true
	HUD.set_mode("")


func test_only_volcanic_sites_get_the_volcano_kit() -> void:
	_start("deep_canyon")
	check(run._volcanic == null, "none on the canyon")
	_free()
	_start("ash_ridge")
	check(run._volcanic is VolcanicRun, "volcanic")
	check(not run._volcano.visible and not run._horizon.visible and not run._dust.visible, "Mars bits hidden")
	_tick(1.0)
	var fog: Dictionary = VolcanicLook.preset("cinder")["fog"]
	check_near(run._env.fog_end, float(fog["end"]), 0.5, "the volcanic fog stays")


func test_a_lava_bomb_is_warned_listed_and_hits() -> void:
	_start("ash_ridge")
	var rover: RunRover = run.true_rover()
	run._course.prune(INF)
	run._volcanic.hazards.clear()
	var item: Dictionary = run._volcanic.hazards.call_in(
		{"type": "lava_bomb", "lane": rover.lane, "at": rover.distance})
	item["at"] = rover.distance + rover.speed * (item["strike_at"] - Link.now)
	var listed: Array = run.hazards().filter(func(h: Dictionary) -> bool: return h["type"] == "lava_bomb")
	check(not listed.is_empty() and listed[0]["kind"] == "hazard" and listed[0]["lanes"] == item["lanes"],
		"in Run.hazards(), for the pilot and the miniboss")
	check(run._volcanic.next_impact_in() < INF, "counted")
	var hull := rover.hull
	_tick(item["strike_at"] - Link.now + 0.3)
	check_eq(rover.hull, hull - 1, "one hit")


func test_the_lava_kinds_unlock_with_difficulty() -> void:
	var low := _kinds(0)
	check(low.has("lava_bomb"), "bombs from the start")
	check(not low.has("lava_flow") and not low.has("ash_cloud"), "no flows or ash yet")
	check(_kinds(Tuning.RUN_DIFF_LAVA["lava_flow"]).has("lava_flow"), "flows")
	var high := _kinds(Tuning.RUN_DIFF_LAVA["ash_cloud"])
	check(high.has("ash_cloud") and high.has("lava_flow"), "ash")


func test_every_level_of_the_volcanic_road_is_fair() -> void:
	for level_n in Tuning.RUN_DIFF_MAX_LEVEL + 1:
		for run_seed in 10:
			var gen := RunGenerator.new("ash_ridge", run_seed, level_n)
			var events := []
			var hazards := []
			while gen.distance < 3000.0:
				var chunk := gen.next_chunk()
				events.append_array(chunk["events"])
				hazards.append_array(chunk["hazards"])
			var bad := LavaRules.unfair(events, hazards)
			check(bad.is_empty(), "level %d seed %d: %s" % [level_n, run_seed, bad])


## Event types on eight volcanic roads at `level_n`.
func _kinds(level_n: int) -> Dictionary:
	var out := {}
	for run_seed in 8:
		var gen := RunGenerator.new("ash_ridge", run_seed, level_n)
		while gen.distance < Tuning.RUN_DIFF_DEEP_FROM_M:
			for e: Dictionary in gen.next_chunk()["events"]:
				out[e["type"]] = true
	return out


func _start(site: String) -> void:
	RunState.begin("prospect", site, 8)
	run = load("res://missions/run/Run.tscn").instantiate()
	run.set_meta("seed", 11)
	tree.root.add_child(run)
	run.set_process(false)
	run.set_physics_process(false)


func _tick(seconds: float) -> void:
	for i in maxi(roundi(seconds / DT), 1):
		Link.advance(DT)
		run._physics_process(DT)
		run._process(DT)


func _free() -> void:
	if run != null:
		run.free()
		run = null
	RunState.active = false
