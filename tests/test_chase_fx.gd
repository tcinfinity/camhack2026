extends "res://tests/TestCase.gd"
## Chase visuals (CB-004 §2): the blast's fairness guards, the hit and kill,
## and the strike marker's countdown.

var _feed: FeedView
var _nodes: Array[Node] = []


func before() -> void:
	Link.auto_step = false
	Link.reset(2.0)
	HUD.clear()
	GameState.flags["glitches"] = true
	_feed = FeedView.new()
	tree.root.add_child(_feed)


func after() -> void:
	for n in _nodes:
		if is_instance_valid(n):
			n.free()
	_feed.free()
	HUD.clear()
	Link.reset(0.0)
	Link.auto_step = true
	GameState.flags["glitches"] = true


func _keep(n: Node) -> Node:
	_nodes.append(n)
	return n


func _blast() -> ChaseBlast:
	var blast := ChaseBlast.spawn(_feed.world, Vector3(3, 0, -12), _feed.glitch)
	blast.set_process(false)
	return _keep(blast)


func test_a_fair_blast_flashes_shakes_and_frees_itself() -> void:
	var blast := _blast()
	var shakes := []
	blast.shake.connect(func(s: float) -> void: shakes.append(s))
	blast.advance(0.02)
	check(blast.flash_strength() > 0.2, "flash")
	check_eq(shakes.size(), 1, "one shake")
	blast.advance(0.4)
	check_near(blast.flash_strength(), 0.0, 0.001, "the flash is short")
	blast.advance(blast.duration)
	check(blast.is_queued_for_deletion(), "freed")


func test_the_blast_respects_the_glitch_fairness_guards() -> void:
	for guard: String in ["suppressed", "blackout", "off", "banner"]:
		after()
		before()
		match guard:
			"suppressed": _feed.suppress_glitch(1.0)
			"blackout": Link.blackout(5.0)
			"off": GameState.flags["glitches"] = false
			"banner": HUD.banner("IMPACT", "danger", 0.8)
		var blast := _blast()
		var shakes := []
		blast.shake.connect(func(s: float) -> void: shakes.append(s))
		blast.advance(0.02)
		check_near(blast.flash_strength(), 0.0, 0.001, "no flash: " + guard)
		check_eq(shakes.size(), 0, "no shake: " + guard)


func test_a_guard_raised_mid_flash_ends_it() -> void:
	var blast := _blast()
	blast.advance(0.02)
	_feed.suppress_glitch(1.0)
	blast.advance(0.02)
	check_near(blast.flash_strength(), 0.0, 0.001, "flash cut")


func test_the_hit_and_destroyed_effects() -> void:
	var hit: ChaseHit = _keep(ChaseHit.spawn(_feed.world, Vector3.ZERO, false, _feed.glitch))
	var kill: ChaseHit = _keep(ChaseHit.spawn(_feed.world, Vector3.ZERO, true, _feed.glitch))
	check(kill.duration > hit.duration, "the kill lasts longer")
	kill.set_progress(0.5)
	check_near(kill.progress(), 0.5, 0.001, "posed")
	kill.set_progress(1.0)
	check(not kill.is_queued_for_deletion(), "posing never frees")


func test_the_strike_marker_counts_down() -> void:
	var marker: ChaseStrikeMarker = _keep(ChaseStrikeMarker.new())
	_feed.world.add_child(marker)
	marker.set_countdown(6.0, 6.0)
	check_near(marker.progress, 0.0, 0.001, "just placed")
	check_eq(marker.text(), "6.0", "seconds")
	check(not marker.urgent(), "calm")
	marker.set_countdown(1.2, 6.0)
	check_near(marker.progress, 0.8, 0.001, "nearly there")
	check(marker.urgent(), "warns")
	marker.set_progress(3.0)
	check_near(marker.progress, 1.0, 0.001, "clamped")
