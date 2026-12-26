class_name EchoEncounter
extends Node3D
## The miniboss on a surface run (CB-005 step 7), as one node the Run owns: after
## the first Echo encounter the Hurler waits at the site's distance. It takes C
## (DIG) and F (fire the fitted weapon through Combat, under its delay), lays the
## trenches and draws it all. Call setup(), then tick(true rover) every physics
## tick and update_view(displayed state) every frame. Owner: WS-5.

## Which fitted weapon F fires, best first. The auto-turret fires by itself.
const TRIGGER_ORDER: Array[String] = ["tachyon_lance", "rover_cannon"]

var hurler := EchoHurler.new()
var view := EchoView.new()
var markers := TargetMarkers.new()
## The fitted weapons (data/weapons.json ids).
var weapons: Array[String] = []
var has_shovel := false
## The distance it appears at; INF = never on this site.
var appear_at := INF
var announced := false

var _level: RunLevel
var _rng := RandomNumberGenerator.new()
var _met := false
var _hits: Array[Dictionary] = []   # {at, weak, dealt}: not on the feed yet


## On surface runs from the first Echo encounter on, never in --demo.
static func wanted() -> bool:
	return GameState.flag("echo_hurler") and not GameState.demo_mode \
			and (GameState.has_arg("--run-echo") or StoryDirector.flag("chase_finished"))


func setup(level: RunLevel, site: String) -> void:
	_level = level
	_rng.randomize()
	var boss: Dictionary = Tuning.ECHO_BOSS_SITES.get(site, {})
	appear_at = float(boss.get("at", INF))
	hurler.hp_max = float(boss.get("hp", Tuning.ECHO_HURLER_HP))
	has_shovel = Buildings.tier("workshop") >= 1
	add_child(hurler)
	add_child(view)
	add_child(markers)
	view.setup(level, hurler)
	markers.upright = true
	markers.place = func(_pos: Vector3) -> Vector3: return view.chest()
	Combat.reset()
	_arm(Loadout.fitted_weapons())
	hurler.warned.connect(view.on_warned)
	hurler.struck.connect(_on_struck)
	hurler.ended.connect(_on_ended)
	Combat.impact.connect(_on_impact)
	Link.command_arrived.connect(_on_command_arrived)


## The demo scene: a cannon, a shovel, and the Hurler a few seconds in.
func demo() -> void:
	appear_at = 40.0
	has_shovel = true
	_arm(["rover_cannon"])


func tick(rover: RunRover) -> void:
	if not _met:
		if not announced and rover.distance >= appear_at - Tuning.ECHO_ANNOUNCE_M:
			announced = true
			HUD.notify("ECHO SIGNATURE AHEAD", "hazard", 4.0, "on the ridge, left side")
			Link.radio("echo_boss_ahead")
		if rover.distance >= appear_at:
			_appear(rover)
	hurler.tick(rover)


## It came and has gone.
func is_over() -> bool:
	return _met and not hurler.active


func update_view(shown: Dictionary) -> void:
	var weapon := trigger()
	view.cue = ""
	if weapon != "":
		var wait := fire_in(weapon)
		if wait == 0.0:
			view.cue = "FIRE NOW"
		elif wait < INF:
			view.cue = "FIRE IN %.1f s" % wait
	for shot: Dictionary in Combat.pending_shots().slice(0, 1):   # the next to land
		view.cue += " · SHOT LANDS %.1f s" % maxf(shot["shown_at"] - Link.now, 0.0)
	view.update(shown)
	if hurler.active and weapon != "":
		markers.set_aim(weapon, EchoHurler.AIM)
	else:
		markers.clear_aim()
	markers.update()
	while not _hits.is_empty() and Link.now >= _hits[0]["at"]:
		_show_hit(_hits.pop_front())


## The weapon F would fire now (or next); "" with none to aim.
func trigger() -> String:
	var fallback := ""
	for id in TRIGGER_ORDER:
		if id in weapons:
			if Combat.can_fire(id)["ok"]:
				return id
			fallback = id
	return fallback


## Seconds until a shot sent with `weapon` would land on open armour (0 = now).
func fire_in(weapon: String) -> float:
	var lands := Link.now + Combat.command_delay(weapon) + Combat.weapon(weapon).flight_time
	return hurler.damageable.time_to_open(lands)


func press_dig() -> void:
	if has_shovel and hurler.active:
		Link.send({"type": "dig", "label": "Dig trench"})


func press_fire() -> void:
	var weapon := trigger()
	if weapon != "" and hurler.active:
		Combat.fire(weapon, EchoHurler.AIM)


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.physical_keycode == KEY_C:
		press_dig()
	elif key.physical_keycode == KEY_F:
		press_fire()


func _exit_tree() -> void:
	Combat.impact.disconnect(_on_impact)
	Combat.reset()


func _arm(fitted: Array) -> void:
	weapons.assign(fitted.filter(func(id: String) -> bool: return Combat.weapon(id) != null))
	if "tachyon_lance" in weapons:
		Combat.coolant = Tuning.ECHO_LANCE_COOLANT


func _appear(rover: RunRover) -> void:
	_met = true
	var seconds := _rng.randf_range(Tuning.ECHO_STAYS_S.x, Tuning.ECHO_STAYS_S.y)
	_lay_trenches(rover.distance, seconds)
	hurler.start(seconds)
	HUD.banner("ECHO HURLER · RIDGE LEFT", "danger", 4.0)
	var keys := PackedStringArray()
	if has_shovel:
		keys.append("C dig a trench")
	if trigger() != "":
		keys.append("F fire when it rears up")
	HUD.notify("BOULDERS: CHANGE LANE OR USE A TRENCH", "hazard", 5.0, " · ".join(keys))
	Audio.sfx("alarm")
	if weapons.is_empty():
		Link.radio("echo_boss_unarmed")
		return
	Combat.add_target(hurler.damageable)
	Combat.turret_on = "auto_turret" in weapons
	StoryDirector.set_flag("echo_armed")
	Link.radio("echo_boss_armed")


## Authored trenches: every ECHO_TRENCH_EVERY_M from just beyond the rover,
## lanes taking turns, as far as it can drive while the Hurler stays.
func _lay_trenches(from: float, seconds: float) -> void:
	var end := from + seconds * Tuning.RUN_SPEEDS[-1] * Tuning.RUN_SPEED_MULT_MAX
	var at := from + Tuning.ECHO_TRENCH_FIRST_M
	var i := 0
	while at < end:
		var trench := {"lane": Tuning.RUN_PAD_LANE + Tuning.ECHO_TRENCH_LANES[i % Tuning.ECHO_TRENCH_LANES.size()],
			"at": at, "length": Tuning.ECHO_TRENCH_LENGTH_M}
		hurler.trenches.append(trench)
		at += Tuning.ECHO_TRENCH_EVERY_M
		i += 1


## Combat fires and resolves the shots itself.
func _on_command_arrived(cmd: Dictionary) -> void:
	if cmd.get("type", "") == "dig":
		hurler.apply(cmd)


func _on_impact(shot: Dictionary, hits: Array) -> void:
	for h: Dictionary in hits:
		if h["target"] == hurler.damageable:
			_hits.append({"at": shot["shown_at"], "dealt": h["dealt"], "weak": h["weak"],
				"auto": shot["shot"] == 0})


## The feed shows a hit. The turret's rapid fire only flashes.
func _show_hit(hit: Dictionary) -> void:
	view.on_hit(hit["weak"])
	if hit["auto"]:
		return
	Audio.sfx("impact")
	HUD.notify("DIRECT HIT" if hit["weak"] else "GLANCED OFF THE SHELL",
		"pickup" if hit["weak"] else "info", 2.0, "armour −%d" % roundi(hit["dealt"]))


func _on_struck(h: Dictionary, was_hit: bool) -> void:
	view.on_struck(h)
	if not was_hit:
		HUD.notify("BOULDER PAST" if h["type"] == "boulder" else "ROCK MISSED", "info", 2.0)


func _on_ended(driven_off: bool) -> void:
	view.on_ended()
	markers.clear_aim()
	Combat.remove_target(hurler.damageable)
	Combat.turret_on = false
	if driven_off:
		# Set straight, not via on_event("boss_defeated"): chapter 6 waits on this
		# whenever the win comes, and the final chapter listens for that event too.
		StoryDirector.set_flag("boss_defeated")
		StoryDirector.set_flag("mirror_defeated")
		HUD.notify("HURLER DRIVEN OFF", "pickup", 5.0, "Echo shards ×%d · iron +%d · lumenite +%d"
			% [Tuning.ECHO_SHARDS_DROPPED, Tuning.ECHO_REWARD["iron"], Tuning.ECHO_REWARD["lumenite"]])
		Audio.sfx("powerup")
		Link.radio("echo_boss_down")
	else:
		HUD.notify("HURLER RETREATED", "info", 4.0)
