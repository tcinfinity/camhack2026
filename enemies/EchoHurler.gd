class_name EchoHurler
extends Node
## The Echo Hurler (CB-003 §5, CB-005 step 7): paces the rover from the ridge, throwing rocks
## and rolling boulders, until it is driven off or retreats. This is the Mars
## side: attacks are scheduled through a HazardDirector (which keeps the warning
## fair under delay) and decided on the TRUE rover. Drawing is EchoView's job.
##
## Call start(), then tick(rover) every physics tick, and pass arriving commands
## to apply() ("dig"). Weapons damage it through take_hit() / `damageable`.
## Owner: WS-5.
##
## Hazard (from HazardDirector, plus):
## - "boulder": {lane}. Rolls down the lane and reaches the rover at strike_at.
## - "thrown_rock": {lane, at}. Lands at that spot on the road at strike_at.

signal warned(h: Dictionary)
signal struck(h: Dictionary, was_hit: bool)
## It is gone: driven off (rewarded), or it retreated or the rover was lost.
signal ended(driven_off: bool)

## Where weapons aim, from the rover: left of the road, up on the ridge, ahead.
const AIM := Vector3(-13.0, 4.5, -34.0)

var active := false
var shovel := TrenchShovel.new()
var damageable := Damageable.new()
var mount := Node3D.new()
var hp_max := Tuning.ECHO_HURLER_HP
## () -> Array[Dictionary]: the obstacles on the road (Run.hazards()).
var hazards := Callable()
var director := HazardDirector.new()
## Trench segments in the road: {lane, at, length}.
var trenches: Array[Dictionary] = []

var _rover: RunRover
var _ends_at := 0.0
var _next_at := 0.0
var _attacks := 0


func _init() -> void:
	director.manual = true
	add_child(director)
	mount.position = AIM
	add_child(mount)
	mount.add_child(damageable)
	damageable.radius = 1.5
	damageable.armour_mult = Tuning.ECHO_ARMOUR_MULT
	director.hazard_warned.connect(func(h: Dictionary) -> void: warned.emit(h))
	director.hazard_struck.connect(_on_struck)
	damageable.defeated.connect(_on_defeated)


## Appears and stays for `seconds`.
func start(seconds: float) -> void:
	director.clear()
	damageable.hp = hp_max
	damageable.weak_windows.clear()
	var open := Link.now + Tuning.ECHO_OPEN_FIRST_S
	while open < Link.now + seconds:
		damageable.weak_windows.append({"from": open, "to": open + Tuning.ECHO_OPEN_S})
		open += Tuning.ECHO_OPEN_EVERY_S
	active = true
	_attacks = 0
	_ends_at = Link.now + seconds
	_next_at = Link.now + Tuning.ECHO_FIRST_ATTACK_S


## Seconds before it retreats.
func time_left() -> float:
	return maxf(_ends_at - Link.now, 0.0) if active else 0.0


func tick(rover: RunRover) -> void:
	_rover = rover
	if not active:
		return
	if rover.dead():
		_leave(false)
		return
	director.advance()
	if Link.now >= _ends_at:
		_leave(false)
	elif director.pending().is_empty() and Link.now >= _next_at:
		_attack(rover)


## A command that has arrived on Mars.
func apply(cmd: Dictionary) -> void:
	if cmd.get("type", "") == "dig":
		shovel.dig(Link.now)


## Whether `h` striking now would hit the rover. A boulder is too big to jump;
## only another lane or a trench saves it. A rock hits around where it lands.
func hits(h: Dictionary, rover: RunRover) -> bool:
	if rover.occupied_lane() != int(h["lane"]):
		return false
	if h["type"] == "thrown_rock":
		return absf(rover.distance - float(h["at"])) < Tuning.RUN_FALL_HIT_M
	return not (shovel.is_dug(Link.now) or in_trench(int(h["lane"]), rover.distance))


func in_trench(lane: int, distance: float) -> bool:
	return trenches.any(func(t: Dictionary) -> bool:
		return t["lane"] == lane and distance >= t["at"] and distance <= t["at"] + t["length"])


## A hit landing now (a no-op once it has gone).
func take_hit(amount: float) -> void:
	if active:
		damageable.hit(amount, Link.now)


## Whether a rover in `lane` has a neighbouring lane free round `strike_d`. Lava
## cracks can be jumped; a falling rock not yet landed may take any lane.
static func escape_exists(lane: int, strike_d: float, obstacles: Array) -> bool:
	var free: Array = [lane - 1, lane + 1].filter(func(l: int) -> bool:
		return l >= 0 and l < Tuning.RUN_LANES)
	for item: Dictionary in obstacles:
		var at := float(item["at"])
		if item["type"] == "lava" or item.get("state") == RunSky.DONE \
				or at < strike_d - Tuning.ECHO_CLEAR_BEFORE_M or at > strike_d + Tuning.ECHO_CLEAR_AFTER_M:
			continue
		if item.get("state") == RunSky.WAIT:
			return false
		for blocked: int in item["lanes"]:
			free.erase(blocked)
	return not free.is_empty()


## Boulder and rock take turns, aimed at the lane the rover is in now. Nothing
## is thrown that would land after it has left, and it waits while rocks would
## leave no way out.
func _attack(rover: RunRover) -> void:
	var def: Dictionary = EnemyDefs.hazard_defs()[_attacks % EnemyDefs.hazard_defs().size()]
	var lead := maxf(def["lead"], HazardDirector.min_warning_lead(Link.delay))
	if rover is IceRover and rover.ice != null:
		lead += Tuning.ICE_PATCH_MAX_SECONDS   # a dodge may wait for the patch exit
	if Link.now + lead > _ends_at:
		return
	def["lead"] = lead
	def["lane"] = rover.occupied_lane()
	if hazards.is_valid() and not escape_exists(def["lane"], rover.distance + rover.speed * lead,
			hazards.call()):
		return
	if def["type"] == "thrown_rock":
		def["at"] = rover.distance + rover.speed * lead
	_attacks += 1
	director.schedule(def)


func _on_struck(h: Dictionary) -> void:
	_next_at = Link.now + Tuning.ECHO_ATTACK_GAP_S
	var was_hit := hits(h, _rover)
	if was_hit:
		_rover.damage()
	struck.emit(h, was_hit)


func _on_defeated() -> void:
	GameState.echo_shards += Tuning.ECHO_SHARDS_DROPPED
	Economy.earn(Tuning.ECHO_REWARD)
	_leave(true)


func _leave(driven_off: bool) -> void:
	active = false
	director.clear()
	ended.emit(driven_off)
