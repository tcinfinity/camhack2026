extends "res://tests/TestCase.gd"
## CB-003 §6: dead zones, and The Mirror's rules (fakes, the Solkin mark, weak
## windows that are fair under any delay).

const MirrorFight := preload("res://bosses/MirrorFight.gd")
const DT := 1.0 / 60.0
const D := 1.4

var _nodes: Array[Node] = []
var _radio: Array = []


func before() -> void:
	Link.auto_step = false
	Link.reset(D)
	Tuning.FEED_DELAY = 0.0
	SaveGame.new_game()
	_radio = []
	Link.radio_arrived.connect(_on_radio)


func after() -> void:
	Link.radio_arrived.disconnect(_on_radio)
	for n in _nodes:
		n.free()
	_nodes.clear()
	Combat.reset()
	Combat.auto_step = true
	Tuning.FEED_DELAY = 0.0
	SaveGame.new_game()
	Link.reset(0.0)
	Link.auto_step = true


func _on_radio(line_id: String, _lateness: float) -> void:
	_radio.append(line_id)


func _step(seconds: float) -> void:
	for i in ceili(seconds / DT):
		Link.advance(DT)


func _fight(trust := 0, seed_value := 7) -> Node:
	var fight: Node = MirrorFight.new(Bosses.def("mirror"), trust, seed_value)
	tree.root.add_child(fight)
	_nodes.append(fight)
	return fight


# --- dead zone ----------------------------------------------------------------

func test_a_dead_zone_goes_dark_and_houston_says_so() -> void:
	check(Bosses.open_dead_zone("mirror"), "opens")
	check(SiteRegistry.telemetry_lost("deep_canyon"), "dark")
	check_eq(SiteRegistry.boss_id("deep_canyon"), "mirror")
	_step(1.0)
	check_eq(_radio, ["boss_dead_zone", "boss_dead_zone_first"])
	check(not Bosses.open_dead_zone("mirror"), "already open")


func test_the_upgrade_advice_is_given_only_the_first_time() -> void:
	Bosses.open_dead_zone("mirror")
	_step(1.0)
	SiteRegistry.set_telemetry_lost("deep_canyon", false)
	_radio.clear()
	Bosses.open_dead_zone("mirror")
	_step(1.0)
	check_eq(_radio, ["boss_dead_zone"])


func test_defeat_clears_the_dead_zone_and_advances_the_story() -> void:
	StoryDirector.set_flag("landed")
	GameState.chapter = 5
	Bosses.open_dead_zone("mirror")
	Bosses.defeated("mirror")
	check(not SiteRegistry.telemetry_lost("deep_canyon"), "linked again")
	check_eq(SiteRegistry.boss_id("deep_canyon"), "")
	check(StoryDirector.flag("mirror_defeated"), "flag")
	check_eq(GameState.chapter, 6, "next chapter")
	check(not Bosses.open_dead_zone("mirror"), "stays beaten")


func test_briefing_is_a_soft_gate_with_recommendations() -> void:
	var brief: Dictionary = Bosses.briefing("mirror")
	check_eq(brief["threat"], "EXTREME")
	check(str(brief["warning"]).contains("modules"), "warns about lost modules")
	var items: Array = brief["recommended"]
	check(not items.is_empty() and items.all(func(i: Dictionary) -> bool: return not i["done"]),
			"nothing ready in a new game")
	GameState.buildings = {"armoury": 1, "optics_lab": 2}
	GameState.solkin_trust = 1
	check(Bosses.briefing("mirror")["recommended"].all(func(i: Dictionary) -> bool: return i["done"]),
			"all ready")
	GameState.solkin_trust = 0
	check(not Bosses.readiness("silence").is_empty(), "the final boss has a checklist")
	check(Bosses.def("nobody") == null)


# --- The Mirror ---------------------------------------------------------------

func test_weak_window_is_fair_for_any_delay() -> void:
	for d: float in [D, 3.0]:
		for f: float in [0.0, d]:
			Link.reset(d)
			Tuning.FEED_DELAY = f
			var fight := _fight()
			var cadence: Dictionary = fight.cadence
			var lead: float = d + f + Combat.weapon("rover_cannon").flight_time
			var mark: Dictionary = fight.def.mark
			# Seen the latest mark, reacted, fired: the shell still lands in the window.
			check(cadence["from"] >= mark["late_s"] + lead + fight.def.react_s - 0.001,
					"d=%.1f f=%.1f opens at %.2f" % [d, f, cadence["from"]])
			check(cadence["to"] > cadence["from"] and cadence["cycle"] > cadence["to"], "inside the cycle")
			check(cadence["cycle"] >= fight.def.weak_point_cadence, "never faster than the data")


func test_copies_take_separate_lanes_and_grow_with_damage() -> void:
	var fight := _fight()
	var again := _fight()
	for n in 20:
		var form: Dictionary = fight.formation(n)
		check_eq(form["fakes"].size(), 1, "phase 1: one copy")
		check(form["real"] not in form["fakes"], "apart")
		check_eq(again.formation(n), form, "same seed, same shuffle")
	fight.body.hp = fight.def.hp * 0.5
	check_eq(fight.phase_index(), 1)
	var form: Dictionary = fight.formation(30)
	check_eq(form["fakes"].size(), 2)
	check_eq(form["rover_ghost"], -1, "no rover copy yet")
	fight.body.hp = fight.def.hp * 0.2
	check(fight.formation(31)["rover_ghost"] >= 0, "phase 3 copies the rover")


func test_trust_marks_the_real_one_earlier_and_more_often() -> void:
	var counts: Array[int] = []
	var times: Array[float] = []
	for trust in [0, 2]:
		var fight := _fight(trust)
		var marked := 0
		for n in 200:
			var at: float = fight.formation(n)["mark_after"]
			if at >= 0.0:
				marked += 1
				if times.size() == counts.size():
					times.append(at)
		counts.append(marked)
	check(counts[0] > 60 and counts[0] < 140, "about half with no trust: %d" % counts[0])
	check_eq(counts[1], 200, "always with full trust")
	check(times[1] < times[0], "and sooner")


func test_the_mark_is_never_on_a_fake() -> void:
	var fight := _fight(2)
	var cycle: float = fight.cadence["cycle"]
	for n in 10:
		var form: Dictionary = fight.formation(n)
		check_eq(fight.marked_lane(n * cycle + form["mark_after"] - 0.05), -1, "not yet")
		check_eq(fight.marked_lane(n * cycle + form["mark_after"] + 0.05), form["real"])


func test_a_shot_led_at_the_mark_hits_the_open_core() -> void:
	for f: float in [0.0, D]:
		Link.reset(D)
		Tuning.FEED_DELAY = f
		Combat.reset()
		Combat.auto_step = false
		var fight := _fight(2)
		Combat.add_target(fight.body)
		var cycle: float = fight.cadence["cycle"]
		var form: Dictionary = fight.formation(1)
		# Fire as soon as the mark is on screen, timed for the window.
		var seen_at: float = cycle + form["mark_after"] + f
		var land: float = cycle + (fight.cadence["from"] + fight.cadence["to"]) * 0.5
		var fire_at: float = land - D - Combat.weapon("rover_cannon").flight_time
		check(fire_at >= seen_at, "time to react, f=%.1f" % f)
		var fired := false
		while Link.now < land + 1.0:
			Link.advance(DT)
			fight.step()
			if not fired and Link.now >= fire_at:
				fired = Combat.fire("rover_cannon", fight.aim_point(form["real"])) >= 0
			Combat.advance(DT)
		check_near(fight.def.hp - fight.body.hp, Combat.weapon("rover_cannon").damage, 0.001,
				"full damage, f=%.1f" % f)
