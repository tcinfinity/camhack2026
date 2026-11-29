extends Node
## The rules of The Mirror (CB-003 §6.2), with no pictures. It and its copies
## take a lane each and reshuffle every cycle; only the real one has a core
## (`body`). Some way into a cycle the Solkin mark the real one: sooner and more
## often the more they trust you, never on a copy.
##
## Everything is timed by Link.now from 0 (Link.reset() first) and is a function
## of the cycle number, so the feed can show it FEED_DELAY seconds late. The
## weak window is placed so that a player who waits for the latest mark can still
## land a shot in it, whatever the delay. Call step() every physics tick.
## Owner: WS-7.

const WEAPON := "rover_cannon"
const GAP_S := 0.4            # between the window shutting and the reshuffle

var def: BossDef
var body := Damageable.new()
var hit_box := Node3D.new()   # where the real one is, relative to the rover
## {cycle, from, to}: seconds, fixed for the delay at the start of the fight.
var cadence := {}

var _trust := 0
var _seed := 0
var _formations := {}         # cycle number -> formation


func _init(boss: BossDef, trust: int, seed_value := 0) -> void:
	def = boss
	_trust = trust
	_seed = seed_value
	var lead: float = Link.delay + Tuning.FEED_DELAY + Combat.weapon(WEAPON).flight_time
	var from: float = float(def.mark["late_s"]) + lead + def.react_s
	var to := from + def.weak_width
	cadence = {"cycle": maxf(def.weak_point_cadence, to + GAP_S), "from": from, "to": to}
	body.hp = def.hp
	body.radius = def.radius
	body.armour_mult = def.armour_mult
	body.cycle_s = cadence["cycle"]
	body.weak_windows = [{"from": from, "to": to}]
	hit_box.add_child(body)
	add_child(hit_box)
	step()


func step() -> void:
	hit_box.position = position_at(Link.now)


func cycle_at(t: float) -> int:
	return floori(t / float(cadence["cycle"]))


## 0..phases-1, from the health left when asked.
func phase_index() -> int:
	var share := body.hp / def.hp
	for i in def.phases.size():
		if share > float(def.phases[i]["above"]):
			return i
	return def.phases.size() - 1


## {real: lane, fakes: Array of lanes, mark_after: seconds into the cycle or -1,
## rover_ghost: lane or -1}. Decided once, when first asked for.
func formation(n: int) -> Dictionary:
	if _formations.has(n):
		return _formations[n]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([_seed, n])
	var phase: Dictionary = def.phases[phase_index()]
	var lanes: Array = range(Tuning.RUN_LANES)
	for i in range(lanes.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap: int = lanes[i]
		lanes[i] = lanes[j]
		lanes[j] = swap
	var k := clampf(float(_trust) / float(def.mark["trust_full"]), 0.0, 1.0)
	var marked := rng.randf() < lerpf(def.mark["chance_low"], def.mark["chance_full"], k)
	var form := {
		"real": lanes[0],
		"fakes": lanes.slice(1, 1 + int(phase["fakes"])),
		"mark_after": lerpf(def.mark["late_s"], def.mark["early_s"], k) if marked else -1.0,
		"rover_ghost": rng.randi_range(0, Tuning.RUN_LANES - 1) if phase["rover_ghost"] else -1,
	}
	_formations[n] = form
	return form


## The lane the Solkin are marking at time `t`, or -1.
func marked_lane(t: float) -> int:
	var form := formation(cycle_at(t))
	var after: float = form["mark_after"]
	if after < 0.0 or fposmod(t, float(cadence["cycle"])) < after:
		return -1
	return form["real"]


## Where a shot at `lane` is aimed, in the hit box's frame (rover at the origin).
func aim_point(lane: int) -> Vector3:
	return Vector3(RunRover.lane_x(lane), 0.0, -def.ahead_m)


## Where the real one is at time `t`, sliding after a reshuffle.
func position_at(t: float) -> Vector3:
	return slide(t, formation(cycle_at(t))["real"], formation(maxi(cycle_at(t) - 1, 0))["real"])


## The place of a figure going from lane `from` to lane `to` at time `t`.
func slide(t: float, to: int, from: int) -> Vector3:
	var k := smoothstep(0.0, def.slide_s, fposmod(t, float(cadence["cycle"])))
	return aim_point(from).lerp(aim_point(to), k)
