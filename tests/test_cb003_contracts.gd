extends "res://tests/TestCase.gd"
## CB-003 contracts: pins every new signature, the no-op stubs, FEED_DELAY and the
## save format (docs/CONTRACTS.md §14).


func after() -> void:
	Tuning.FEED_DELAY = 0.0
	SaveGame.new_game()
	Link.reset(0.0)
	Link.auto_step = true


## "name(arg: type, …) -> type" for a method or signal of `obj`, or "missing".
func _sig(obj: Object, member: String) -> String:
	for m in obj.get_method_list():
		if m["name"] == member:
			return "%s(%s) -> %s" % [member, _args(m["args"]), _type(m["return"])]
	for s in obj.get_signal_list():
		if s["name"] == member:
			return "signal %s(%s)" % [member, _args(s["args"])]
	return "missing"


func _args(args: Array) -> String:
	return ", ".join(args.map(func(a: Dictionary) -> String: return "%s: %s" % [a["name"], _type(a)]))


func _type(p: Dictionary) -> String:
	if str(p.get("class_name", "")) != "":
		return p["class_name"]
	if p["type"] == TYPE_NIL:
		return "Variant" if int(p.get("usage", 0)) & PROPERTY_USAGE_NIL_IS_VARIANT else "void"
	if p["type"] == TYPE_ARRAY and str(p.get("hint_string", "")) != "":
		return "Array[%s]" % p["hint_string"]
	return type_string(p["type"])


func _pin(obj: Object, wanted: Array) -> void:
	for want: String in wanted:
		var member := want.trim_prefix("signal ").get_slice("(", 0)
		check_eq(_sig(obj, member), want, member)


func _node(autoload: String) -> Node:
	var n := tree.root.get_node_or_null(autoload)
	check(n != null, "autoload " + autoload)
	return n


func test_tuning_values() -> void:
	check_near(Tuning.FEED_DELAY, 0.0, 0.0001, "the feed is live by default")
	check_near(Tuning.TACHYON_DELAY, 0.1, 0.0001, "tachyon")
	check_near(Tuning.EARTH_MISSILE_DELAY, 3.0, 0.0001, "times Link.delay")
	check_near(Tuning.ICE_PATCH_MAX_SECONDS, 2.0, 0.0001, "ice patch")
	check_near(Tuning.ICE_EXIT_CLEAR_SECONDS, 1.0, 0.0001, "ice exit")
	check_eq(Tuning.BUILD_COMPLETES_AFTER_RUNS, 1, "build time")
	check_eq(Tuning.GRAPHICS_QUALITY, "low", "graphics")


func test_landing_distance_and_warning_lead_use_delay_plus_feed_delay() -> void:
	Link.auto_step = false
	Link.reset(2.0)
	for f: float in [0.0, 2.0]:
		Tuning.FEED_DELAY = f
		check_near(Link.landing_distance(10.0), 10.0 * (2.0 + f), 0.0001, "v * (d + %.0f)" % f)
		check_near(HazardDirector.min_warning_lead(2.0), 2.0 + f + HazardDirector.WARNING_MARGIN_S,
			0.0001, "d + %.0f + margin" % f)


func test_link_signatures_and_stubs() -> void:
	_pin(Link, ["send(cmd: Dictionary, delay_mode: String) -> int",
		"set_delay_override(delay_s: float, seconds: float) -> void"])
	Link.auto_step = false
	Link.reset(2.0)
	var arrived := []
	var on_arrived := func(c: Dictionary) -> void: arrived.append(c)
	Link.command_arrived.connect(on_arrived)
	Link.send({"type": "fire"}, "tachyon")
	Link.set_delay_override(0.0, 20.0)
	check_near(Link.delay, 2.0, 0.0001, "override is still a no-op")
	for i in 130:
		Link.advance(1.0 / 60.0)
	check_eq(arrived.size(), 1, "every delay mode uses the link delay until the follow-up")
	Link.command_arrived.disconnect(on_arrived)


func test_buildings_shipments_story_and_cutscene() -> void:
	var b := _node("Buildings")
	var s := _node("Shipments")
	var story := _node("StoryDirector")
	var cut := _node("Cutscene")
	if b == null or s == null or story == null or cut == null:
		return
	_pin(b, ["tier(id: String) -> int", "can_build(id: String) -> Dictionary", "build(id: String) -> void",
		"pending() -> Array[Dictionary]", "complete_pending() -> void",
		"signal building_changed(id: String, tier: int)"])
	_pin(s, ["send(payload: Dictionary) -> void", "in_transit() -> Array[Dictionary]", "advance() -> void",
		"signal shipment_arrived(items: Dictionary)"])
	_pin(story, ["flag(flag_name: String) -> bool", "set_flag(flag_name: String) -> void",
		"on_event(event_name: String) -> void", "next_goal() -> String", "signal chapter_started(n: int)"])
	_pin(cut, ["play(id: String) -> void", "signal cutscene_finished(id: String)"])
	check_eq(b.tier("armoury"), 0, "nothing built")
	GameState.buildings = {"armoury": 2}
	check_eq(b.tier("armoury"), 2, "reads GameState")
	check_eq(b.can_build("armoury").get("ok"), false, "stub builds nothing")
	b.build("armoury")
	check_eq(b.tier("armoury"), 2, "no-op")
	check(b.pending().is_empty() and s.in_transit().is_empty(), "nothing queued")
	story.set_flag("met_solkin")
	check(story.flag("met_solkin") and GameState.story.get("met_solkin", false), "flags live in GameState.story")
	check(story.next_goal() is String, "a goal line")
	var done := []
	cut.cutscene_finished.connect(func(id: String) -> void: done.append(id), CONNECT_ONE_SHOT)
	cut.play("no_such_cutscene")
	await tree.process_frame
	check_eq(done, ["no_such_cutscene"], "awaiting callers do not hang")


func test_surfaces_combat_bosses_and_enemies() -> void:
	var combat := _node("Combat")
	var bosses := _node("Bosses")
	if combat == null or bosses == null:
		return
	var m := Surfaces.get_modifiers("ice")
	check_eq(m, {"defer_until_exit": [], "lane_change_mult": 1.0, "allows_lane_change_on_surface": true},
		"stub: no surface changes anything")
	_pin(combat, ["fire(weapon_id: String, target: Vector3) -> int",
		"target_marker(weapon_id: String, target: Vector3) -> Dictionary"])
	check_eq(combat.fire("rover_cannon", Vector3.ZERO), -1, "nothing sent")
	check_eq(combat.target_marker("rover_cannon", Vector3.ONE), {"pos": Vector3.ONE, "eta": 0.0}, "marker")
	var w := Weapon.new()
	for p: String in ["id", "source", "delay_mode", "flight_time", "damage", "aoe", "reload", "heat",
			"ammo", "charges"]:
		check(p in w, "Weapon." + p)
	var d := Damageable.new()
	check("hp" in d and "weak_windows" in d, "Damageable")
	_pin(d, ["signal damaged(amount: float)", "signal defeated()"])
	d.free()
	var boss := BossDef.new()
	for p: String in ["id", "arena_chunk", "phases", "patterns", "weak_point_cadence"]:
		check(p in boss, "BossDef." + p)
	_pin(bosses, ["readiness(boss_id: String) -> Array[Dictionary]"])
	check(bosses.readiness("silence").is_empty(), "no checklist yet")
	check(EnemyDefs.hazard_defs().is_empty(), "no enemy hazards yet")


func test_site_telemetry_and_boss() -> void:
	check(not SiteRegistry.telemetry_lost("deep_canyon"), "linked")
	check_eq(SiteRegistry.boss_id("deep_canyon"), "", "no boss")
	SiteRegistry.set_telemetry_lost("deep_canyon", true, "mirror")
	check(SiteRegistry.telemetry_lost("deep_canyon"), "dead zone")
	check_eq(SiteRegistry.boss_id("deep_canyon"), "mirror", "boss")


func test_new_state_saves_loads_and_resets() -> void:
	check_eq(SaveGame.VERSION, 3, "version bumped")
	SaveGame.new_game()
	GameState.buildings = {"workshop": 1}
	GameState.echo_shards = 2
	GameState.water = 3
	GameState.propellant = 4
	GameState.chapter = 5
	SiteRegistry.set_telemetry_lost("deep_canyon", true, "mirror")
	var snap: Dictionary = JSON.parse_string(JSON.stringify(SaveGame.snapshot()))
	SaveGame.new_game()
	check_eq(GameState.buildings, {}, "new game: no buildings")
	check_eq([GameState.echo_shards, GameState.water, GameState.propellant, GameState.chapter],
		[0, 0, 0, 1], "new game")
	check(not SiteRegistry.telemetry_lost("deep_canyon"), "new game: linked")
	SaveGame.restore(snap)
	check_eq(GameState.buildings, {"workshop": 1}, "buildings, as ints")
	check_eq([GameState.echo_shards, GameState.water, GameState.propellant, GameState.chapter],
		[2, 3, 4, 5], "restored")
	check_eq(SiteRegistry.boss_id("deep_canyon"), "mirror", "boss restored")


func test_a_version_2_save_still_loads() -> void:
	GameState.water = 9
	GameState.chapter = 4
	SaveGame.restore({"version": 2, "economy": {"iron": 5},
		"sites": {"deep_canyon": {"state": "explored", "explored": 0.5}}})
	check_eq(Economy.amount("iron"), 5, "old data")
	check_eq(GameState.site_state("deep_canyon"), "explored", "old site")
	check_eq([GameState.water, GameState.chapter], [0, 1], "new fields take their defaults")
	check(not SiteRegistry.telemetry_lost("deep_canyon"), "linked")


func test_data_files() -> void:
	for f: String in ["buildings", "weapons", "earth_recipes"]:
		check(JSON.parse_string(FileAccess.get_file_as_string("res://data/%s.json" % f)) is Dictionary, f)
	for t: String in ["chassis", "modules"]:
		for id: String in Loadout.table(t):
			check(Loadout.table(t)[id].get("requires") is Dictionary, "%s.%s requires" % [t, id])
