extends "res://tests/TestCase.gd"
## ArsenalView: the mark, countdown, launch inset and strike from the sky follow
## what the feed shows, with or without a feed delay.

const DT := 1.0 / 60.0
const INTERCEPTOR := "orbital_interceptor"
const LASER := "laser_array"

var arsenal: EarthArsenal
var view: ArsenalView
var _story := {}


func before() -> void:
	_story = GameState.story.duplicate()
	GameState.story = {}
	Link.auto_step = false
	Link.reset(1.5)
	Tuning.FEED_DELAY = 0.0
	for id in EarthArsenal.IDS:
		EarthArsenal.grant(id)
	arsenal = EarthArsenal.new()
	arsenal.auto_step = false
	tree.root.add_child(arsenal)
	view = ArsenalView.new(arsenal, func(lane: int, at: float) -> Vector3: return Vector3(lane, 0.0, -at))
	view.auto_step = false
	tree.root.add_child(view)


func after() -> void:
	view.free()
	arsenal.free()
	HUD.clear()
	GameState.story = _story
	Tuning.FEED_DELAY = 0.0
	Link.reset(0.0)
	Link.auto_step = true


func _run(seconds: float) -> void:
	for i in roundi(seconds / DT):
		Link.advance(DT)
		arsenal.advance()
		view.update()


func test_counts_down_to_the_hit_the_feed_shows() -> void:
	for f: float in [0.0, Link.delay]:
		Tuning.FEED_DELAY = f
		for id: String in EarthArsenal.IDS:
			check_near(view.countdown(id), -1.0, 0.001, "nothing called")
			arsenal.fire(id, 1, 60.0)
			var lead: float = arsenal.info(id)["lead_s"]
			check_near(view.countdown(id), lead + f, 0.001, "%s f=%.1f" % [id, f])
			check(view.inset_visible(), "launch inset up")
			_run(lead - 0.1)
			check(not view.hit_shown(id), "%s not before the feed has it, f=%.1f" % [id, f])
			_run(f)
			check(not view.hit_shown(id), "%s still not, f=%.1f" % [id, f])
			_run(0.2)
			check(view.hit_shown(id), "%s hit on screen, f=%.1f" % [id, f])
			check_near(view.countdown(id), -1.0, 0.001)
			_run(45.0)  # cooled, and the effect has gone
			check_eq(view.strikes_drawn(), 0, "cleared")
			check(not view.inset_visible(), "inset gone")


func test_the_mark_covers_the_stretch_of_its_lane() -> void:
	arsenal.fire(INTERCEPTOR, 2, 60.0)
	var s: Dictionary = arsenal.pending()[0]
	var span := view.mark_span(INTERCEPTOR)
	check_eq(span, [Vector3(2.0, 0.0, -(60.0 - s["half_m"])), Vector3(2.0, 0.0, -(60.0 + s["half_m"]))])


func test_the_beam_sweeps_the_stretch_from_near_to_far() -> void:
	arsenal.fire(LASER, 0, 80.0)
	var s: Dictionary = arsenal.pending()[0]
	_run(arsenal.info(LASER)["lead_s"] + DT)
	var near := view.beam_head(LASER)
	_run(s["sweep_s"] * 0.5)
	var mid := view.beam_head(LASER)
	_run(s["sweep_s"] * 0.45)
	var far := view.beam_head(LASER)
	check(near.z > mid.z and mid.z > far.z, "moves down the road: %s %s %s" % [near, mid, far])
	check_near(near.z, -(80.0 - s["half_m"]), 2.0)
	check_near(far.z, -(80.0 + s["half_m"]), 4.0)
	_run(2.0)
	check_eq(view.beam_head(LASER), Vector3.INF, "beam off")


func test_its_sounds() -> void:
	var heard: Array[String] = []
	view.sfx.played.connect(func(id: String) -> void: heard.append(id))
	arsenal.fire(INTERCEPTOR, 0, 50.0)
	arsenal.fire(LASER, 1, 50.0)
	_run(6.0)
	for id: String in ["call", "charge", "incoming", "impact", "beam"]:
		check_eq(heard.count(id), 2 if id == "call" else 1, id)
	for id: String in ArsenalSfx.LENGTHS:
		check(ArsenalSfx.stream(id).data.size() > 1000, "%s is not silent" % id)
