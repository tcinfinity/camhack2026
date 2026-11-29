extends "res://tests/TestCase.gd"
## The arena (CB-003 §4) works end to end: a shot aimed where the target will be
## lands on its open core, with a live and with a delayed feed, and a marker is
## up from firing until the hit shows.

const SCENE := preload("res://combat/CombatDemo.tscn")
const DT := 1.0 / 60.0

var demo: Node


func before() -> void:
	Link.auto_step = false
	demo = SCENE.instantiate()
	tree.root.add_child(demo)
	demo.set_physics_process(false)  # stepped by hand below
	demo.set_process(false)


func after() -> void:
	demo.free()
	Tuning.FEED_DELAY = 0.0
	HUD.clear()
	HUD.set_mode("")
	Link.reset(0.0)
	Link.auto_step = true


func _step(seconds: float) -> void:
	for i in ceili(seconds / DT):
		Link.advance(DT)
		demo._physics_process(DT)
		demo._process(DT)


func test_leading_the_shot_hits_the_open_core() -> void:
	for f: float in [0.0, 1.4]:
		Tuning.FEED_DELAY = f
		var hits: Array = []
		var record := func(_shot: Dictionary, h: Array) -> void: hits.append_array(h)
		Combat.impact.connect(record)
		var body: Damageable = demo.target.body
		demo._autoplay = true
		_step(12.0)
		check(hits.size() >= 2, "autoplay hits, f=%.1f: %d" % [f, hits.size()])
		var weak := hits.filter(func(h: Dictionary) -> bool: return h["weak"])
		check_eq(weak.size(), hits.size(), "every led shot is a weak-point hit, f=%.1f" % f)
		Combat.impact.disconnect(record)
		body.hp = demo.target.max_hp  # full health for the next pass
		demo._autoplay = false
		_step(8.0)


func test_marker_stays_until_the_hit_shows() -> void:
	Tuning.FEED_DELAY = 1.0
	Combat.fire("rover_cannon", demo.aim_target())
	var lead: float = Combat.lead_time("rover_cannon")
	_step(DT)
	check_eq(demo.markers.count(), 1, "marker up")
	_step(lead - 0.2)
	check_eq(demo.markers.count(), 1, "still up while the feed has not shown the hit")
	_step(0.4)
	check_eq(demo.markers.count(), 0, "gone once shown")
