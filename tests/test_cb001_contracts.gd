extends "res://tests/TestCase.gd"
## CB-001 contract stubs: camera tier, sites, hazard warning lead.


func after() -> void:
	GameState.camera_tier = 1
	Link.reset(0.0)
	Link.auto_step = true


func test_camera_tier_clamps_and_signals_once() -> void:
	var seen: Array = []
	var on_tier := func(t: int) -> void: seen.append(t)
	GameState.camera_tier_changed.connect(on_tier)
	GameState.camera_tier = 3
	GameState.camera_tier = 3
	GameState.camera_tier = 99
	GameState.camera_tier_changed.disconnect(on_tier)
	check_eq(seen, [3, 4], "one signal per real change, clamped to 4")
	check_eq(Tuning.CAMERA_TIERS.size(), 4, "four tiers")


func test_feed_follows_the_camera_tier() -> void:
	var feed := FeedView.new()
	tree.root.add_child(feed)
	GameState.camera_tier = 2
	check_eq(feed.tier, 2, "feed applies the tier")
	feed.free()


func test_sites_have_states() -> void:
	check_eq(GameState.sites.size(), 4, "four sites")
	check_eq(GameState.site_state("deep_canyon"), "available", "the playable site")
	GameState.set_site_state("deep_canyon", "explored")
	check_eq(GameState.site_state("deep_canyon"), "explored", "state set")
	GameState.set_site_state("deep_canyon", "nonsense")
	check_eq(GameState.site_state("deep_canyon"), "explored", "bad state ignored")
	GameState.set_site_state("deep_canyon", "available")


func test_hazard_warning_lead_is_at_least_delay_plus_feed_delay_plus_margin() -> void:
	Link.auto_step = false
	Link.reset(5.0)
	var d := HazardDirector.new()
	tree.root.add_child(d)
	var warned: Array = []
	var struck: Array = []
	d.hazard_warned.connect(func(h: Dictionary) -> void: warned.append(h))
	d.hazard_struck.connect(func(h: Dictionary) -> void: struck.append(h))
	var h := d.schedule({"type": "quake", "tiles": [], "lead": 3.0})
	check_eq(warned.size(), 1, "warned at once")
	check_near(h["strike_at"] - h["warned_at"], 5.0 + Tuning.FEED_DELAY + 2.0, 0.001, "lead raised to d + f + 2")
	var long := d.schedule({"type": "debris", "tiles": [], "lead": 20.0})
	check_near(long["lead"], 20.0, 0.001, "a longer lead is kept")
	for i in int((float(h["lead"]) - 0.1) * 60.0):
		Link.advance(1.0 / 60.0)
		d._physics_process(1.0 / 60.0)
	check_eq(struck.size(), 0, "not before the lead")
	for i in 20:
		Link.advance(1.0 / 60.0)
		d._physics_process(1.0 / 60.0)
	check_eq(struck.size(), 1, "strikes after the lead")
	d.free()
