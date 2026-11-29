class_name EchoEncounter
extends Node3D
## An Echo encounter on a surface run, as one node the Run owns: rolls for the
## Hurler, takes C (DIG) and F (cannon), lays the trenches and draws it all
## through EchoView. Call setup(), then tick(true rover) every physics tick and
## update_view(displayed state) every frame. Owner: WS-5.
##
## The cannon is a stand-in until combat (WS-2) fires real weapons: the shell is
## a command, flies ECHO_CANNON_FLIGHT_S, then calls hurler.take_hit().

var hurler := EchoHurler.new()
var view := EchoView.new()
## What the rover carries (from the base, unless the demo says otherwise).
var armed := false
var has_shovel := false
## >= 0: the Hurler appears at this distance whatever the chapter (the demo).
var appear_at := -1.0

var _level: RunLevel
var _site := ""
var _rng := RandomNumberGenerator.new()
var _rolled_at := 0.0
var _met := false
var _shells: Array[float] = []   # Link.now at which each lands
var _cannon_ready_at := 0.0


func setup(level: RunLevel, site: String) -> void:
	_level = level
	_site = site
	_rng.randomize()
	armed = Buildings.tier("armoury") >= 1
	has_shovel = Buildings.tier("workshop") >= 1
	add_child(hurler)
	add_child(view)
	view.setup(level, hurler)
	hurler.warned.connect(view.on_warned)
	hurler.struck.connect(_on_struck)
	hurler.ended.connect(_on_ended)
	Link.command_arrived.connect(_on_command_arrived)


## Fully equipped, and the Hurler a few seconds in.
func demo() -> void:
	appear_at = 40.0
	armed = true
	has_shovel = true


func tick(rover: RunRover) -> void:
	if not _met:
		_roll(rover)
	hurler.tick(rover)
	while not _shells.is_empty() and Link.now >= _shells[0]:
		_shells.pop_front()
		hurler.take_hit(Tuning.ECHO_CANNON_DAMAGE)


## It came and has gone.
func is_over() -> bool:
	return _met and not hurler.active


func update_view(shown: Dictionary) -> void:
	view.update(shown)


func press_dig() -> void:
	if has_shovel and hurler.active:
		Link.send({"type": "dig", "label": "Dig trench"})


func press_fire() -> void:
	if armed and hurler.active and Link.now >= _cannon_ready_at:
		_cannon_ready_at = Link.now + Tuning.ECHO_CANNON_RELOAD_S
		Link.send({"type": "fire", "label": "Fire cannon"})


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.physical_keycode == KEY_C:
		press_dig()
	elif key.physical_keycode == KEY_F:
		press_fire()


## One meeting a run: rolled every ECHO_ROLL_EVERY_M.
func _roll(rover: RunRover) -> void:
	if appear_at >= 0.0:
		if rover.distance >= appear_at:
			_appear(rover)
		return
	if rover.distance - _rolled_at < Tuning.ECHO_ROLL_EVERY_M:
		return
	_rolled_at = rover.distance
	if _rng.randf() < EchoHurler.chance(GameState.chapter, _site, rover.distance):
		_appear(rover)


func _appear(rover: RunRover) -> void:
	_met = true
	var seconds := _rng.randf_range(Tuning.ECHO_STAYS_S.x, Tuning.ECHO_STAYS_S.y)
	_lay_trenches(rover.distance, seconds)
	hurler.start(seconds)
	HUD.banner("ECHO ACTIVITY · RIDGE LEFT", "danger", 4.0)
	var keys := PackedStringArray()
	if has_shovel:
		keys.append("C dig a trench")
	if armed:
		keys.append("F fire the cannon")
	HUD.notify("BOULDERS: CHANGE LANE OR USE A TRENCH", "hazard", 5.0, " · ".join(keys))
	Audio.sfx("alarm")


## Authored trenches: every ECHO_TRENCH_EVERY_M from just beyond the rover,
## lanes taking turns, as far as it can drive while the Hurler stays.
func _lay_trenches(from: float, seconds: float) -> void:
	var end := from + seconds * Tuning.RUN_SPEEDS[-1] * Tuning.RUN_SPEED_MULT_MAX
	var at := from + Tuning.ECHO_TRENCH_FIRST_M
	var i := 0
	while at < end:
		var trench := {"lane": Tuning.ECHO_TRENCH_LANES[i % Tuning.ECHO_TRENCH_LANES.size()],
			"at": at, "length": Tuning.ECHO_TRENCH_LENGTH_M}
		hurler.trenches.append(trench)
		at += Tuning.ECHO_TRENCH_EVERY_M
		i += 1


func _on_command_arrived(cmd: Dictionary) -> void:
	match cmd.get("type", ""):
		"dig":
			hurler.apply(cmd)
		"fire":
			_shells.append(Link.now + Tuning.ECHO_CANNON_FLIGHT_S)


func _on_struck(h: Dictionary, was_hit: bool) -> void:
	view.on_struck(h)
	if not was_hit:
		HUD.notify("BOULDER PAST" if h["type"] == "boulder" else "ROCK MISSED", "info", 2.0)


func _on_ended(driven_off: bool) -> void:
	view.on_ended()
	if driven_off:
		HUD.notify("HURLER DRIVEN OFF", "pickup", 5.0,
			"Echo shard recovered · ore +%d" % Tuning.ECHO_BONUS_ORE)
		Audio.sfx("powerup")
	else:
		HUD.notify("HURLER RETREATED", "info", 4.0)
