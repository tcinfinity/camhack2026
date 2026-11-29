class_name EchoHurler
extends Node
## The Echo Hurler (CB-003 §5): paces the rover from the ridge, throwing rocks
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
## It is gone: driven off (rewarded) or it retreated.
signal ended(driven_off: bool)

var active := false
var shovel := TrenchShovel.new()
var damageable := Damageable.new()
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
	add_child(damageable)
	director.hazard_warned.connect(func(h: Dictionary) -> void: warned.emit(h))
	director.hazard_struck.connect(_on_struck)
	damageable.defeated.connect(_on_defeated)


## Appears and stays for `seconds`.
func start(seconds: float) -> void:
	director.clear()
	damageable.hp = Tuning.ECHO_HURLER_HP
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


## Weapon damage (a no-op once it has gone).
func take_hit(amount: float) -> void:
	if not active:
		return
	if damageable.has_method("hit"):   # combat's Damageable (WS-2)
		damageable.call("hit", amount, Link.now)
		return
	damageable.hp -= amount
	damageable.damaged.emit(amount)
	if damageable.hp <= 0.0:
		damageable.defeated.emit()


## Chance that a surface run at `distance` meets one (CB-003 §5.1). Roll it once
## every ECHO_ROLL_EVERY_M; Deep Canyon is certain by ECHO_CANYON_SURE_M.
static func chance(chapter: int, site: String, distance: float) -> float:
	if chapter < Tuning.ECHO_FROM_CHAPTER or distance < Tuning.ECHO_MIN_M:
		return 0.0
	if site == "deep_canyon" and distance >= Tuning.ECHO_CANYON_SURE_M:
		return 1.0
	return minf((distance - Tuning.ECHO_MIN_M) / 1000.0 * Tuning.ECHO_CHANCE_PER_KM,
		Tuning.ECHO_CHANCE_MAX)


## Boulder and rock take turns, aimed at the lane the rover is in now. Nothing
## is thrown that would land after it has left.
func _attack(rover: RunRover) -> void:
	var def: Dictionary = EnemyDefs.hazard_defs()[_attacks % EnemyDefs.hazard_defs().size()]
	var lead := maxf(def["lead"], HazardDirector.min_warning_lead(Link.delay))
	if rover is IceRover and rover.ice != null:
		lead += Tuning.ICE_PATCH_MAX_SECONDS   # a dodge may wait for the patch exit
	if Link.now + lead > _ends_at:
		return
	def["lead"] = lead
	def["lane"] = rover.occupied_lane()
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
	GameState.echo_shards += 1
	GameState.ore += Tuning.ECHO_BONUS_ORE
	_leave(true)


func _leave(driven_off: bool) -> void:
	active = false
	director.clear()
	ended.emit(driven_off)
