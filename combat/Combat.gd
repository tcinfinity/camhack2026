extends Node
## Weapons with delay profiles (CB-003 §4). Data: data/weapons.json. A shot is
## a command: fire() sends {"type": "fire", ...} up with the weapon's delay mode,
## the craft receives it, the projectile flies, then it hits whatever is there.
## The auto-turret is the exception: it runs on the rover's own sensors, so it
## sends nothing and nothing delays it.
##
## Lead time from what is on screen: t_lead = delay(mode) + FEED_DELAY + flight.
## Missions call reset() after Link.reset() and keep `origin` on the rover.
## Owner: WS-2.

signal fired(shot: Dictionary)
## `hits` is [{target: Damageable, dealt: float, weak: bool}].
signal impact(shot: Dictionary, hits: Array)

const DATA := "res://data/weapons.json"

var coolant := 0
var turret_on := false
## Where the rover is: the auto weapons' sensors measure from here.
var origin := Vector3.ZERO
## Tests set this to false and call advance(dt) after Link.advance(dt).
var auto_step := true
var data := {}   # the whole of data/weapons.json

var _weapons := {}       # id -> Weapon
var _state := {}         # id -> {ready_at, charges, recharge, ammo, heat}
var _targets: Array[Damageable] = []
var _sent := {}          # shot number -> shot, not yet at the craft
var _flying: Array[Dictionary] = []
var _landed: Array[Dictionary] = []   # resolved, the feed has not shown it yet
var _next_shot := 1


func _init() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	if parsed is Dictionary:
		data = parsed
	else:
		push_error("Combat: cannot read %s" % DATA)
	for id: String in data.get("weapons", {}):
		_weapons[id] = Weapon.from_dict(id, data["weapons"][id])
	reset()


func _enter_tree() -> void:
	Link.command_arrived.connect(_on_arrived)


func _exit_tree() -> void:
	Link.command_arrived.disconnect(_on_arrived)


func _physics_process(delta: float) -> void:
	if auto_step:
		advance(delta)


## Forgets shots and targets and reloads everything. Call at mission start.
func reset() -> void:
	_targets.clear()
	_sent.clear()
	_flying.clear()
	_landed.clear()
	turret_on = false
	coolant = 0
	origin = Vector3.ZERO
	for id: String in _weapons:
		var w: Weapon = _weapons[id]
		_state[id] = {"ready_at": 0.0, "charges": w.charges, "recharge": 0.0, "ammo": w.ammo, "heat": 0.0}


func weapon(id: String) -> Weapon:
	return _weapons.get(id)


func ids() -> Array:
	return _weapons.keys()


func charges(id: String) -> int:
	return _state[id]["charges"]


func ammo(id: String) -> int:
	return _state[id]["ammo"]


func set_ammo(id: String, count: int) -> void:
	_state[id]["ammo"] = count


func heat(id: String) -> float:
	return _state[id]["heat"]


## Seconds until the reload is over (0 = loaded).
func reload_left(id: String) -> float:
	return maxf(_state[id]["ready_at"] - Link.now, 0.0)


func add_target(target: Damageable) -> void:
	if target not in _targets:
		_targets.append(target)


func remove_target(target: Damageable) -> void:
	_targets.erase(target)


## Seconds from firing to the craft starting the shot.
func command_delay(id: String) -> float:
	return Link.transit_time(weapon(id).delay_mode)


## How far ahead of what is on screen a shot fired now lands, which is also how
## long until the feed shows the hit.
func lead_time(id: String) -> float:
	var w := weapon(id)
	if w.delay_mode == "none":
		return w.flight_time
	return command_delay(id) + Tuning.FEED_DELAY + w.flight_time


## Where and when a shot sent now lands: {"pos": Vector3, "eta": seconds}. eta
## is t_lead: how long until the feed shows the hit.
func target_marker(weapon_id: String, target: Vector3) -> Dictionary:
	return {"pos": target, "eta": 0.0 if weapon(weapon_id) == null else lead_time(weapon_id)}


## {ok, reason}; reason is short HUD text.
func can_fire(id: String) -> Dictionary:
	var w := weapon(id)
	var reason := ""
	if w == null:
		reason = "UNKNOWN"
	elif w.delay_mode == "none":
		reason = "AUTO"
	elif _state[id]["ammo"] == 0:
		reason = "NO AMMO"
	elif w.charges > 0 and _state[id]["charges"] <= 0:
		reason = "NO CHARGE"
	elif w.coolant > coolant:
		reason = "NO COOLANT"
	elif reload_left(id) > 0.0:
		reason = "RELOADING"
	return {"ok": reason == "", "reason": reason}


## Sends {"type": "fire", "weapon", "lane", "t_target", "pos"} through Link.send
## with the weapon's delay_mode. Returns the command id, or -1 if the weapon is
## not ready (see can_fire).
func fire(weapon_id: String, target: Vector3) -> int:
	if not can_fire(weapon_id)["ok"]:
		return -1
	var w := weapon(weapon_id)
	var s: Dictionary = _state[weapon_id]
	s["ready_at"] = Link.now + w.reload
	if s["ammo"] > 0:
		s["ammo"] -= 1
	if w.charges > 0:
		s["charges"] -= 1
	coolant -= w.coolant
	var n := _next_shot
	_next_shot += 1
	var cmd := {"type": "fire", "label": w.label, "shot": n, "weapon": weapon_id,
		"lane": lane_of(target), "pos": target,
		"t_target": Link.now + command_delay(weapon_id) + w.flight_time}
	var shot := cmd.duplicate()
	shot["shown_at"] = Link.now + lead_time(weapon_id)   # when the feed shows the hit
	_sent[n] = shot
	var id := Link.send(cmd, w.delay_mode)
	fired.emit(shot)
	return id


## The runner lane (0 = left) under a world position.
static func lane_of(pos: Vector3) -> int:
	return clampi(roundi(pos.x / Tuning.RUN_LANE_WIDTH + (Tuning.RUN_LANES - 1) * 0.5),
			0, Tuning.RUN_LANES - 1)


## Shots whose hit is not on screen yet, for the target markers:
## {shot, weapon, lane, pos, t_target, shown_at, ...}.
func pending_shots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for shot: Dictionary in _sent.values():
		out.append(shot)
	for shot in _flying:
		out.append(shot)
	for shot in _landed:
		out.append(shot)
	return out


func advance(dt: float) -> void:
	for shot: Dictionary in _landed.duplicate():
		if Link.now >= shot["shown_at"] - 0.000001:
			_landed.erase(shot)
	for shot: Dictionary in _flying.duplicate():
		if Link.now >= shot["impact_at"] - 0.000001:
			_flying.erase(shot)
			_resolve(shot)
	for id: String in _weapons:
		_recover(_weapons[id], _state[id], dt)
	if turret_on:
		_auto_fire()


func _on_arrived(cmd: Dictionary) -> void:
	if cmd.get("type") != "fire" or not _sent.has(cmd.get("shot")):
		return
	var shot: Dictionary = _sent[cmd["shot"]]
	_sent.erase(cmd["shot"])
	shot["impact_at"] = Link.now + weapon(shot["weapon"]).flight_time
	_flying.append(shot)


func _resolve(shot: Dictionary) -> void:
	var w := weapon(shot["weapon"])
	var at: Vector3 = shot["pos"]
	var hits: Array = []
	for t in _live_targets():
		var off := t.hit_position() - at
		var miss := absf(off.x) if w.beam else Vector2(off.x, off.z).length()
		if miss <= w.aoe + t.radius:
			hits.append(_hit(t, w))
	if shot["shown_at"] > Link.now + 0.000001:
		_landed.append(shot)
	impact.emit(shot, hits)


func _recover(w: Weapon, s: Dictionary, dt: float) -> void:
	s["heat"] = maxf(s["heat"] - w.cool * dt, 0.0)
	if w.charges > 0 and s["charges"] < w.charges:
		s["recharge"] += dt
		if s["recharge"] >= w.recharge_s:
			s["recharge"] = 0.0
			s["charges"] += 1


## Local sensors: every "none" weapon shoots the nearest target in range.
func _auto_fire() -> void:
	for id: String in _weapons:
		var w: Weapon = _weapons[id]
		var s: Dictionary = _state[id]
		if w.delay_mode != "none" or reload_left(id) > 0.0 or s["heat"] + w.heat > 1.0:
			continue
		var nearest: Damageable = null
		for t in _live_targets():
			var dist := t.hit_position().distance_to(origin)
			if dist <= w.auto_range and (nearest == null
					or dist < nearest.hit_position().distance_to(origin)):
				nearest = t
		if nearest == null:
			continue
		s["ready_at"] = Link.now + w.reload
		s["heat"] += w.heat
		var at := nearest.hit_position()
		var shot := {"shot": 0, "weapon": id, "lane": lane_of(at), "pos": at,
			"t_target": Link.now, "shown_at": Link.now + Tuning.FEED_DELAY}
		fired.emit(shot)
		impact.emit(shot, [_hit(nearest, w)])


func _hit(t: Damageable, w: Weapon) -> Dictionary:
	var weak := not t.weak_windows.is_empty() and t.is_open(Link.now)
	return {"target": t, "dealt": t.hit(w.damage, Link.now), "weak": weak}


func _live_targets() -> Array[Damageable]:
	var out: Array[Damageable] = []
	for t: Variant in _targets.duplicate():
		if not is_instance_valid(t):
			_targets.erase(t)
		elif (t as Damageable).is_alive():
			out.append(t)
	return out
