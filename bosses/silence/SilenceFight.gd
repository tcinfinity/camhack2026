extends RefCounted
## The rules of The Silence (CB-005, CB-003 §6.3), with no pictures. Owner:
## final boss. The rover drives; The Silence keeps its distance ahead and throws
## the mountain at it (SilenceAttacks), while the jammer pulses the delay.
##
##   BOMBARDMENT  shield nodes circle on a beat; Earth missiles (a long lead)
##                must land on the front node's lane while it holds there
##   STATIC       copies of the boss and the rover; the laser array must hit the
##                real one, which the Solkin mark
##   SURGE        the delay climbs to its worst
##   SYNC         0.0 s for 20 s: the Tachyon lance, down the rover's own lane
##
## Call step() every physics tick after Link.reset(); pass arriving commands to
## apply(); rover commands go to Link.send. Everything the boss does is a
## function of Link.now, so the feed can show it FEED_DELAY late.

const Attacks := preload("res://bosses/silence/SilenceAttacks.gd")
const Hazards := preload("res://bosses/silence/SilenceHazards.gd")
const Arsenal := preload("res://combat/EarthArsenal.gd")

const BOMBARDMENT := 0
const STATIC := 1
const SURGE := 2
const SYNC := 3
const NAMES: Array[String] = ["BOMBARDMENT", "STATIC", "SURGE", "IN SYNC"]
const MISSILE := "earth_missiles"
const LANCE := "tachyon_lance"
const INTERCEPTOR := "orbital_interceptor"
const LASER := "laser_array"
const FIRST_VOLLEY_S := 2.0     # breathing space after the lead, at a phase start
const SYNC_FIRST_S := 4.0       # commands still in flight clear the link
const STATIC_SLIDE_S := 0.5
const AHEAD_M := 24.0           # the nodes, copies and core keep this far ahead

var rover := RunRover.new()
var hazards := Hazards.new()
var arsenal: Node
var phase := BOMBARDMENT
var phase_started := 0.0
## {} until it is over, then {"won": bool, "reason": "core_destroyed" |
## "wrecked" | "out_of_missiles" | "no_laser" | "sync_lost"}.
var outcome := {}
var nodes := Tuning.SILENCE_NODES
var missiles := 0
var shield_hits := Tuning.SILENCE_SHIELD_HITS
var core_hits := Tuning.SILENCE_CORE_HITS
var lance := false              # the Tachyon lance is fitted
var lost_commands := 0
var pulse_at := 0.0             # when the next jammer pulse starts
## For a shorter cut of the fight: the patterns thrown first, and the phase the
## last node leads to.
var opening: Array[String] = []
var after_bombardment := STATIC
var flying: Array[Dictionary] = []   # Earth missiles: {id, lane, lands_at}

var _trust := 0
var _seed := 0
var _rng := RandomNumberGenerator.new()
var _events: Array[Dictionary] = []
var _next_from := 0.0
var _last_pattern := ""
var _titan_at := 0.0
var _penalty := 0.0
var _relief := 0.0
var _pulse_said := false
var _missile_ready_at := 0.0
var _lance_ready_at := 0.0
var _core_beat_hit := -1         # the beat the core was last hit in


## `loadout` is {hull, shield, turret, lance}; `attempts` earlier defeats weaken
## the shield.
func _init(loadout: Dictionary, missile_count: int, trust: int, attempts := 0,
		seed_value := 0, earth: Node = null) -> void:
	_seed = seed_value
	_rng.seed = seed_value
	_trust = trust
	missiles = missile_count
	lance = loadout.get("lance", false)
	shield_hits = maxi(Tuning.SILENCE_SHIELD_HITS - 1 - attempts, 1)
	rover.speed_step = Tuning.SILENCE_SPEED_STEP
	rover.speed = Tuning.RUN_SPEEDS[rover.speed_step]
	rover.hull = maxi(int(loadout.get("hull", 0)), Tuning.SILENCE_HULL)
	rover.shield = loadout.get("shield", false)
	hazards.turret = loadout.get("turret", false)
	arsenal = earth if earth != null else Arsenal.new()
	arsenal.auto_step = false
	arsenal.landed.connect(_on_arsenal_landed)
	Link.delay = Tuning.SILENCE_DELAY
	pulse_at = Link.now + Tuning.SILENCE_PULSE_EVERY_S
	_titan_at = Link.now + Tuning.SILENCE_TITAN_FIRST_S
	_next_from = Link.now + lead_s() + FIRST_VOLLEY_S
	phase_started = Link.now


## Frees the arsenal node, unless the mission has put it in the tree.
func dispose() -> void:
	arsenal.landed.disconnect(_on_arsenal_landed)
	if not arsenal.is_inside_tree():
		arsenal.free()


func step(dt: float) -> Array[Dictionary]:
	arsenal.advance()
	if outcome.is_empty():
		_jam(dt)
		_missiles_land()
		_advance_phase()
	rover.step(dt)
	if outcome.is_empty():
		_schedule()
		for e in hazards.step(rover, Link.now):
			_events.append(e)
		if rover.dead():
			_end(false, "wrecked")
	var out := _events
	_events = []
	return out


## A command that has arrived on Mars. In a dead lane the rover hears nothing.
func apply(cmd: Dictionary) -> void:
	var type: String = cmd.get("type", "")
	if type == "fire" and cmd.get("weapon") == MISSILE:
		return   # it goes to Earth, not to the rover
	if not hazards.allows(rover, Link.now):
		lost_commands += 1
		_events.append({"type": "lost", "cmd": cmd})
		return
	if type == "fire" and cmd.get("weapon") == LANCE:
		_lance_hit()
	elif type in ["lane_left", "lane_right", "jump"]:
		rover.apply(cmd)


## Warning lead for a volley made now (CB-003 §5.3, with room for a pulse).
func lead_s() -> float:
	if phase == SYNC:
		return Tuning.SILENCE_SYNC_LEAD_S + Tuning.FEED_DELAY
	return maxf(Tuning.SILENCE_LEAD_S, maxf(Link.delay, _base_target())
			+ Tuning.SILENCE_PULSE_DELAY + Tuning.FEED_DELAY + Tuning.SILENCE_MARGIN_S)


func sync_left() -> float:
	return maxf(phase_started + Tuning.SILENCE_SYNC_S - Link.now, 0.0) if phase == SYNC else 0.0


# --- Earth missiles and the shield nodes ------------------------------------

## The lane the front shield node is over (or heading for) at time `t`.
func node_lane(t: float) -> int:
	var lanes := Tuning.SILENCE_NODE_LANES
	return lanes[posmod(floori(t / Tuning.SILENCE_NODE_BEAT_S), lanes.size())]


func node_settled(t: float) -> bool:
	return fposmod(t, Tuning.SILENCE_NODE_BEAT_S) >= Tuning.SILENCE_NODE_SLIDE_S


## Seconds until the missiles or the lance can be called again (0 = ready).
func reload_left(id: String) -> float:
	var at := _missile_ready_at if id == MISSILE else (_lance_ready_at if id == LANCE else 0.0)
	return maxf(at - Link.now, 0.0)


## Seconds from a missile call to its impact, at the delay now.
func missile_lead() -> float:
	return Link.transit_time("earth") + Combat.weapon(MISSILE).flight_time


## Calls an Earth missile on `lane`. Returns "" or why not (HUD text).
func fire_missile(lane: int) -> String:
	if phase != BOMBARDMENT or not outcome.is_empty():
		return "NO TARGET"
	if missiles <= 0:
		return "NO MISSILES"
	if Link.now < _missile_ready_at:
		return "RELOADING"
	missiles -= 1
	_missile_ready_at = Link.now + Combat.weapon(MISSILE).reload
	var id := Link.send({"type": "fire", "weapon": MISSILE, "label": "Earth missile",
			"lane": lane}, "earth")
	var transit := 0.0
	for c in Link.in_flight_commands():
		if c["id"] == id:
			transit = c["remaining"]
	flying.append({"id": id, "lane": lane,
			"lands_at": Link.now + transit + Combat.weapon(MISSILE).flight_time})
	return ""


func _missiles_land() -> void:
	for m: Dictionary in flying.duplicate():
		if Link.now < m["lands_at"]:
			continue
		flying.erase(m)
		if phase != BOMBARDMENT:
			continue
		var hit: bool = m["lane"] == node_lane(m["lands_at"]) and node_settled(m["lands_at"])
		if hit:
			nodes -= 1
			_relief += Tuning.SILENCE_NODE_DELAY
		else:
			_penalty = minf(_penalty + Tuning.SILENCE_MISS_DELAY, Tuning.SILENCE_MISS_DELAY_MAX)
		_events.append({"type": "node", "hit": hit, "lane": m["lane"], "left": nodes})


# --- The orbital weapons and the copies -------------------------------------

func static_cycle_s() -> float:
	return Tuning.SILENCE_MARK_LATE_S + Tuning.SILENCE_REACT_S \
			+ float(arsenal.info(LASER)["lead_s"]) + Tuning.FEED_DELAY + 0.6


func static_cycle(t: float) -> int:
	return floori(maxf(t - phase_started, 0.0) / static_cycle_s())


## {real: lane, fakes: Array, mark_after: s into the cycle or -1, rover_ghost}.
func formation(n: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([_seed, n])
	var real := rng.randi_range(0, Tuning.RUN_LANES - 1)
	var k := clampf(float(_trust) / Tuning.SILENCE_MARK_TRUST, 0.0, 1.0)
	var marked := rng.randf() < lerpf(Tuning.SILENCE_MARK_CHANCE, 1.0, k)
	return {"real": real,
		"fakes": range(Tuning.RUN_LANES).filter(func(l: int) -> bool: return l != real),
		"mark_after": lerpf(Tuning.SILENCE_MARK_LATE_S, Tuning.SILENCE_MARK_EARLY_S, k)
				if marked else -1.0,
		"rover_ghost": rng.randi_range(0, Tuning.RUN_LANES - 1)}


## The lane the Solkin are marking at time `t`, or -1.
func marked_lane(t: float) -> int:
	var form := formation(static_cycle(t))
	var after: float = form["mark_after"]
	if after < 0.0 or fposmod(t - phase_started, static_cycle_s()) < after:
		return -1
	return form["real"]


func fire_laser(lane: int) -> String:
	if phase != STATIC or not outcome.is_empty():
		return "NO TARGET"
	return _orbit(LASER, lane)


func fire_interceptor(lane: int) -> String:
	if phase == SYNC or not outcome.is_empty():
		return "NO TARGET"
	return _orbit(INTERCEPTOR, lane)


func _orbit(id: String, lane: int) -> String:
	var why: String = arsenal.can_fire(id)["reason"]
	if why != "":
		return why
	var lead: float = arsenal.info(id)["lead_s"]
	var ahead := AHEAD_M if id == LASER else 0.0
	arsenal.fire(id, lane, rover.distance + rover.speed * lead + ahead)
	return ""


func _on_arsenal_landed(s: Dictionary) -> void:
	if s["weapon"] == INTERCEPTOR:
		var n := hazards.clear_lane(s["lane"], Link.now)
		_events.append({"type": "cleared", "lane": s["lane"], "count": n})
	elif s["weapon"] == LASER and phase == STATIC:
		var t: float = s["lands_at"]
		var hit: bool = s["lane"] == formation(static_cycle(t))["real"]
		if hit:
			shield_hits -= 1
		_events.append({"type": "shield", "hit": hit, "lane": s["lane"], "left": shield_hits})


# --- IN SYNC and the Tachyon lance ------------------------------------------

## The lane the bare core is in at time `t`.
func core_lane(t: float) -> int:
	var n := floori(maxf(t - phase_started, 0.0) / Tuning.SILENCE_CORE_BEAT_S)
	var lane := posmod(hash([_seed, "core"]), Tuning.RUN_LANES)
	for i in n:   # always moves on, never stays
		lane = posmod(lane + 1 + posmod(hash([_seed, i]), Tuning.RUN_LANES - 1), Tuning.RUN_LANES)
	return lane


## One hit closes it until it has moved on.
func core_open(t: float) -> bool:
	return fposmod(t - phase_started, Tuning.SILENCE_CORE_BEAT_S) >= Tuning.SILENCE_CORE_SLIDE_S \
			and floori((t - phase_started) / Tuning.SILENCE_CORE_BEAT_S) != _core_beat_hit


func fire_lance() -> String:
	if phase != SYNC or not outcome.is_empty():
		return "NOT YET" if lance else "NOT FITTED"
	if not lance:
		return "NOT FITTED"
	if Link.now < _lance_ready_at:
		return "RELOADING"
	_lance_ready_at = Link.now + Tuning.SILENCE_LANCE_RELOAD_S
	Link.send({"type": "fire", "weapon": LANCE, "label": "Tachyon lance",
			"lane": rover.occupied_lane()}, "tachyon")
	return ""


func _lance_hit() -> void:
	if phase != SYNC:
		return
	var hit := core_open(Link.now) and rover.occupied_lane() == core_lane(Link.now)
	if hit:
		core_hits -= 1
		_core_beat_hit = floori((Link.now - phase_started) / Tuning.SILENCE_CORE_BEAT_S)
	_events.append({"type": "core", "hit": hit, "left": core_hits})
	if core_hits <= 0:
		_end(true, "core_destroyed")


# --- Phases, the jammer and the volleys -------------------------------------

func _advance_phase() -> void:
	if phase == BOMBARDMENT:
		if nodes <= 0:
			skip_to(after_bombardment)
		elif missiles <= 0 and flying.is_empty():
			_end(false, "out_of_missiles")
	elif phase == STATIC:
		if shield_hits <= 0:
			skip_to(SURGE)
		elif Arsenal.owned(LASER) <= 0:
			_end(false, "no_laser")
	elif phase == SURGE and Link.now - phase_started >= Tuning.SILENCE_SURGE_S:
		skip_to(SYNC)
	elif phase == SYNC and sync_left() <= 0.0:
		_end(false, "sync_lost")


## Moves on to phase `next` (the phases call it; captures may skip ahead).
func skip_to(next: int) -> void:
	phase = next
	phase_started = Link.now
	hazards.clear()
	flying.clear()
	_last_pattern = ""
	if next == SYNC:
		Link.set_delay_override(0.0, Tuning.SILENCE_SYNC_S)
		_next_from = Link.now + SYNC_FIRST_S
	else:
		_next_from = Link.now + lead_s() + FIRST_VOLLEY_S
	_events.append({"type": "phase", "phase": next})


func _base_target() -> float:
	var base: float = [Tuning.SILENCE_DELAY, Tuning.SILENCE_STATIC_DELAY,
			Tuning.SILENCE_SURGE_DELAY, Tuning.SILENCE_SURGE_DELAY][phase]
	return maxf(base + _penalty - _relief, 0.0)


## The jammer: the delay follows the phase, and pulses on top of it.
func _jam(dt: float) -> void:
	if phase == SYNC:
		return
	var warn := pulse_at - Tuning.SILENCE_PULSE_WARN_S
	if not _pulse_said and Link.now >= warn:
		_pulse_said = true
		_events.append({"type": "pulse", "at": pulse_at})
	var boost := 0.0
	var rise: float = Tuning.SILENCE_PULSE_DELAY / Tuning.SILENCE_DELAY_RATE
	if Link.now >= pulse_at and Link.now < pulse_at + Tuning.SILENCE_PULSE_HOLD_S - rise:
		boost = Tuning.SILENCE_PULSE_DELAY
	elif Link.now >= pulse_at + Tuning.SILENCE_PULSE_HOLD_S:
		pulse_at = Link.now + Tuning.SILENCE_PULSE_EVERY_S
		_pulse_said = false
	Link.delay = move_toward(Link.base_delay, _base_target() + boost,
			Tuning.SILENCE_DELAY_RATE * dt)


func _schedule() -> void:
	var lead := lead_s()
	var titan := _titan_due()
	if titan:
		lead = maxf(lead + 1.0, float(arsenal.info(INTERCEPTOR)["lead_s"]) + Tuning.SILENCE_TITAN_AIM_S)
	if Link.now < _next_from - lead:
		return
	var from := maxf(_next_from, Link.now + lead)
	if phase == SYNC and from > phase_started + Tuning.SILENCE_SYNC_S:
		return
	var pattern := "titan"
	if not titan:
		pattern = Attacks.pick(phase, _last_pattern, _rng) if opening.is_empty() \
				else opening.pop_front()
	var v := Attacks.make(pattern, from, _rng)
	if titan:
		_titan_at = from + Tuning.SILENCE_TITAN_EVERY_S
	_last_pattern = pattern
	_next_from = Attacks.next_from(v, phase)
	v["warned_at"] = Link.now
	hazards.add(v)
	_events.append({"type": "warn", "volley": v})


## No wall across every lane in this fight.
func no_titan() -> void:
	_titan_at = INF


## A wall across every lane, only while an interceptor can answer it.
func _titan_due() -> bool:
	return phase != SYNC and _next_from >= _titan_at and Arsenal.owned(INTERCEPTOR) > 0 \
			and arsenal.can_fire(INTERCEPTOR)["ok"]


func _end(won: bool, reason: String) -> void:
	if not outcome.is_empty():
		return
	outcome = {"won": won, "reason": reason}
	hazards.clear()
	_events.append({"type": "over", "outcome": outcome})


## Telemetry snapshot.
func state() -> Dictionary:
	var s := rover.get_true_state()
	s.merge({"phase": phase, "nodes": nodes, "shield_hits": shield_hits, "core_hits": core_hits,
			"won": outcome.get("won", false), "over": not outcome.is_empty()})
	return s
