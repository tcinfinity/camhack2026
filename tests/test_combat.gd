extends "res://tests/TestCase.gd"
## CB-003 §4, acceptance check 5: every weapon's hit lands at
## t_lead = d + f + t_flight for its delay mode, and the target marker says so,
## with FEED_DELAY = 0 (live feed) and FEED_DELAY = d.

const DT := 1.0 / 60.0
const D := 2.0                    # one-way delay used throughout
const EPS := 2.5 * DT             # one physics tick each for arrival and impact
const AT := Vector3(3.0, 0.0, -20.0)
const MANUAL: Array[String] = ["rover_cannon", "tachyon_lance", "orbital_laser", "earth_missiles"]

var impacts: Array[Dictionary] = []   # {shot, hits, at}
var _nodes: Array[Node] = []


func before() -> void:
	Link.auto_step = false
	Link.reset(D)
	Tuning.FEED_DELAY = 0.0
	Combat.auto_step = false
	_rearm()
	impacts = []
	Combat.impact.connect(_on_impact)


func _rearm() -> void:
	Combat.reset()
	Combat.coolant = 10
	Combat.set_ammo("earth_missiles", 4)


func _on_impact(shot: Dictionary, hits: Array) -> void:
	impacts.append({"shot": shot, "hits": hits, "at": Link.now})


func after() -> void:
	for n in _nodes:
		n.free()
	_nodes.clear()
	Combat.impact.disconnect(_on_impact)
	Combat.reset()
	Combat.auto_step = true
	Tuning.FEED_DELAY = 0.0
	Link.reset(0.0)
	Link.auto_step = true


func _run(seconds: float) -> void:
	for i in ceili(seconds / DT):
		Link.advance(DT)
		Combat.advance(DT)


func _target(at := AT, hp := 1000.0) -> Damageable:
	var body := Node3D.new()
	body.position = at
	var t := Damageable.new()
	t.hp = hp
	body.add_child(t)
	tree.root.add_child(body)
	_nodes.append(body)
	Combat.add_target(t)
	return t


## Seconds of command delay each manual weapon should see at one-way delay D.
func _expected_delay(id: String) -> float:
	match id:
		"rover_cannon": return D
		"tachyon_lance": return 0.1
		"orbital_laser": return 0.6 * D
		"earth_missiles": return 3.0 * D
	return 0.0


func test_hit_lands_at_lead_time_with_live_and_delayed_feed() -> void:
	for f: float in [0.0, D]:
		for id in MANUAL:
			_rearm()
			Tuning.FEED_DELAY = f
			impacts.clear()
			var flight: float = Combat.weapon(id).flight_time
			var lead := _expected_delay(id) + f + flight
			var marker: Dictionary = Combat.target_marker(id, AT)
			check_eq(marker["pos"], AT, "%s marker pos" % id)
			check_near(marker["eta"], lead, 0.001, "%s marker eta, f=%.1f" % [id, f])
			var sent_at := Link.now
			check(Combat.fire(id, AT) >= 0, "%s fires" % id)
			_run(lead + 1.0)
			check_eq(impacts.size(), 1, "%s impacts, f=%.1f" % [id, f])
			if impacts.is_empty():
				continue
			# The world hit is f before the moment the feed shows it.
			var shown_after: float = impacts[0]["at"] + f - sent_at
			check_near(shown_after, lead, EPS, "%s hit on screen, f=%.1f" % [id, f])
			check_near(impacts[0]["shot"]["t_target"], sent_at + lead - f, 0.001, "%s t_target" % id)


func test_auto_turret_has_no_delay_at_all() -> void:
	var t := _target()
	Tuning.FEED_DELAY = D
	check_near(Combat.target_marker("auto_turret", AT)["eta"], 0.0, 0.001, "turret eta")
	Combat.turret_on = true
	Link.blackout(5.0)  # local sensors: the link does not matter
	_run(DT)
	check_eq(impacts.size(), 1, "turret fires on the first tick")
	check(t.hp < 1000.0, "turret damages")
	check_eq(Link.command_states().size(), 0, "turret sends nothing over the link")
	check_eq(Combat.fire("auto_turret", AT), -1, "turret cannot be fired by hand")


func test_fire_is_a_link_command() -> void:
	var id: int = Combat.fire("rover_cannon", AT)
	var pending := Link.in_flight_commands()
	check_eq(pending.size(), 1, "in flight")
	if pending.is_empty():
		return
	check_eq(pending[0]["id"], id, "returns the command id")
	var cmd: Dictionary = pending[0]["cmd"]
	check_eq(cmd["type"], "fire")
	check_eq(cmd["weapon"], "rover_cannon")
	check_eq(cmd["lane"], 2, "x = 3 is the right lane")
	check_near(cmd["t_target"], Link.now + D + Combat.weapon("rover_cannon").flight_time, 0.001)
	check_eq(Combat.pending_shots().size(), 1, "one marker in flight")


func test_marker_stays_until_the_feed_shows_the_hit() -> void:
	Tuning.FEED_DELAY = 1.0
	Combat.fire("rover_cannon", AT)
	var lead: float = Combat.lead_time("rover_cannon")
	_run(lead - 0.5)
	check_eq(impacts.size(), 1, "already landed on Mars")
	check_eq(Combat.pending_shots().size(), 1, "not on screen yet")
	_run(0.6)
	check_eq(Combat.pending_shots().size(), 0, "shown")


func test_blackout_holds_the_fire_command() -> void:
	Combat.fire("tachyon_lance", AT)
	Link.blackout(3.0)
	_run(2.9)
	check_eq(impacts.size(), 0, "held during the blackout")
	_run(0.5)
	check_eq(impacts.size(), 1, "arrives when the link is back")


func test_hit_damages_only_targets_inside_the_blast() -> void:
	var near := _target(AT + Vector3(0.5, 0.0, 0.0))
	var far := _target(AT + Vector3(-9.0, 0.0, 0.0))
	Combat.fire("rover_cannon", AT)
	_run(D + 1.0)
	check_near(1000.0 - near.hp, Combat.weapon("rover_cannon").damage, 0.001, "near hit")
	check_near(far.hp, 1000.0, 0.001, "far untouched")


func test_beam_hits_the_whole_lane() -> void:
	var deep := _target(AT + Vector3(0.0, 0.0, -30.0))
	var beside := _target(AT + Vector3(-3.0, 0.0, 0.0))
	Combat.fire("tachyon_lance", AT)
	_run(1.0)
	check(deep.hp < 1000.0, "far down the lane is hit")
	check_near(beside.hp, 1000.0, 0.001, "next lane is not")


func test_reload() -> void:
	check(Combat.fire("rover_cannon", AT) >= 0)
	check_eq(Combat.can_fire("rover_cannon"), {"ok": false, "reason": "RELOADING"})
	check_eq(Combat.fire("rover_cannon", AT), -1)
	_run(Combat.weapon("rover_cannon").reload + DT)
	check(Combat.fire("rover_cannon", AT) >= 0, "ready again")


func test_lance_charges_and_coolant() -> void:
	var lance: Weapon = Combat.weapon("tachyon_lance")
	check_eq(Combat.charges("tachyon_lance"), 3)
	for i in 3:
		check(Combat.fire("tachyon_lance", AT) >= 0, "shot %d" % i)
		_run(lance.reload + DT)
	check_eq(Combat.coolant, 10 - 3 * lance.coolant, "coolant used")
	check_eq(Combat.can_fire("tachyon_lance")["reason"], "NO CHARGE")
	_run(lance.recharge_s)
	check_eq(Combat.charges("tachyon_lance"), 1, "one charge back")
	Combat.coolant = 0
	check_eq(Combat.can_fire("tachyon_lance")["reason"], "NO COOLANT")


func test_missiles_are_what_was_shipped() -> void:
	Combat.set_ammo("earth_missiles", 1)
	check(Combat.fire("earth_missiles", AT) >= 0)
	_run(Combat.weapon("earth_missiles").reload + DT)
	check_eq(Combat.can_fire("earth_missiles")["reason"], "NO AMMO")


func test_turret_does_a_quarter_of_cannon_dps_and_less_than_any_manual_shot() -> void:
	var turret: Weapon = Combat.weapon("auto_turret")
	var cannon: Weapon = Combat.weapon("rover_cannon")
	for id in MANUAL:
		check(Combat.weapon(id).damage > turret.damage, "%s beats the turret" % id)
	var t := _target(AT, 100000.0)
	Combat.turret_on = true
	var peak := 0.0
	_run(30.0)  # past the cold burst
	var hp_at := t.hp
	for i in 1200:
		_run(DT)
		peak = maxf(peak, Combat.heat("auto_turret"))
	var dps := (hp_at - t.hp) / 20.0
	check_near(dps, 0.25 * cannon.damage / cannon.reload, 0.2, "sustained turret DPS")
	check(peak > 0.8 and peak <= 1.0, "heats up: %f" % peak)


func test_damageable_weak_windows() -> void:
	var t := _target(AT, 30.0)
	t.cycle_s = 4.0
	t.weak_windows = [{"from": 1.0, "to": 2.0}]
	t.armour_mult = 0.1
	var events: Array = []
	t.damaged.connect(func(amount: float) -> void: events.append(amount))
	t.defeated.connect(func() -> void: events.append("defeated"))
	check(not t.is_open(0.5) and t.is_open(1.5) and t.is_open(5.5) and not t.is_open(6.0), "cadence")
	check_near(t.time_to_open(0.25), 0.75)
	check_near(t.time_to_open(1.5), 0.0)
	check_near(t.time_to_open(3.0), 2.0)
	check_near(t.hit(10.0, 0.5), 1.0, 0.001, "armoured")
	check_near(t.hit(10.0, 1.5), 10.0, 0.001, "weak point")
	t.hit(100.0, 1.5)
	t.hit(5.0, 1.5)  # already dead
	check_eq(events, [1.0, 10.0, 19.0, "defeated"])
	check_near(t.hp, 0.0)
