extends Node
## The delay engine. See docs/CONTRACTS.md §Link. Owner: A.
##
## Two clocks:
##   now       - mission time; always advances.
##   link_time - stops during a blackout. All arrive_at values are in link_time,
##               so a blackout holds every queue without touching the entries.

signal command_sent(entry: Dictionary)
signal command_arrived(cmd: Dictionary)
## CB-002: telemetry showing the command's effect has reached Earth.
signal command_confirmed(cmd: Dictionary)
signal delay_changed(new_delay: float)
signal radio_arrived(line_id: String, lateness: float)
signal blackout_started(duration: float)
signal blackout_ended

## The effective one-way delay: base_delay * delay_scale. Everything reads this.
## Assigning it sets the BASE delay and cancels a running ramp.
var delay: float: get = _get_delay, set = set_delay
## The mission's delay before delay_scale (what ramp_delay moves). Read-only.
var base_delay: float:
	get:
		return _base_delay
## Multiplies the base delay, e.g. 0.5 for the signal-boost power-up. A running
## ramp continues underneath. reset() puts it back to 1.0.
var delay_scale := 1.0: set = set_delay_scale
## Difficulty / dev multiplier on top of everything (dev panel, - and = keys):
## effective delay = base_delay * delay_scale * dev_scale. NOT reset by
## reset(); it persists across missions. 1.0 = the game as designed.
var dev_scale := 1.0: set = set_dev_scale
## Multiplies the DOWNLINK delay only: telemetry snapshots and radio lines arrive
## after delay * downlink_scale (0 = live video, only commands are delayed;
## 1 = normal). Uplink, landing_distance and in-flight commands are unaffected.
## reset() does NOT change it; Mission sets it from Tuning.DOWNLINK_SCALE.
var downlink_scale := 1.0: set = set_downlink_scale
var now := 0.0
var link_time := 0.0
## Every true-state snapshot of this mission run, oldest first. Each has "t" (= now).
var history: Array[Dictionary] = []
## Tests set this to false and call advance(dt) themselves.
var auto_step := true

var _craft: Object = null
var _uplink: Array[Dictionary] = []
var _downlink: Array[Dictionary] = []
var _radio: Array[Dictionary] = []
var _arrived: Array[Dictionary] = []  # the two newest arrived snapshots
var _awaiting: Array[Dictionary] = []   # received by the craft, confirmation not back yet
var _confirmed: Array[Dictionary] = []  # confirmed, still listed for a moment
var _next_id := 1
var _snapshot_timer := 0.0
var _blackout_remaining := 0.0
var _base_delay := 0.0
var _effective_delay := 0.0
var _ramp_from := 0.0
var _ramp_to := 0.0
var _ramp_time := 0.0
var _ramp_elapsed := 0.0
var _ramping := false  # true only while advance() applies the ramp
var _last_up_arrive := {}  # delay mode -> latest arrive_at; modes may overtake
var _override := 0.0       # the delay held while _override_left > 0
var _override_left := 0.0
var _last_down_arrive := 0.0
var _last_radio_arrive := 0.0


func _physics_process(delta: float) -> void:
	if auto_step:
		advance(delta)


## Clears all queues, history and clocks. Call at the start of every mission run.
func reset(new_delay := 0.0) -> void:
	_craft = null
	_uplink.clear()
	_downlink.clear()
	_radio.clear()
	_arrived.clear()
	_awaiting.clear()
	_confirmed.clear()
	history.clear()
	now = 0.0
	link_time = 0.0
	_snapshot_timer = 0.0
	_ramp_time = 0.0
	_last_up_arrive.clear()
	_override_left = 0.0
	_last_down_arrive = 0.0
	_last_radio_arrive = 0.0
	if _blackout_remaining > 0.0:
		_blackout_remaining = 0.0
		blackout_ended.emit()
	delay_scale = 1.0
	delay = new_delay


## The craft must implement `get_true_state() -> Dictionary`.
func set_craft(craft: Object) -> void:
	_craft = craft
	_arrived.clear()
	_downlink.clear()  # snapshots of the previous craft must not show up as this one


func set_delay(v: float) -> void:
	if is_nan(v):
		return
	if not _ramping:
		_ramp_time = 0.0  # a direct assignment wins over a running ramp
	_base_delay = maxf(v, 0.0)
	_apply_delay()


func set_downlink_scale(v: float) -> void:
	if is_nan(v):
		return
	downlink_scale = maxf(v, 0.0)


func set_delay_scale(v: float) -> void:
	if is_nan(v):
		return
	delay_scale = maxf(v, 0.0)
	_apply_delay()


func set_dev_scale(v: float) -> void:
	if is_nan(v):
		return
	dev_scale = maxf(v, 0.0)
	_apply_delay()


func _apply_delay() -> void:
	var effective := _override if _override_left > 0.0 else _base_delay * delay_scale * dev_scale
	if is_equal_approx(effective, _effective_delay):
		return
	_effective_delay = effective
	delay_changed.emit(effective)


func _get_delay() -> float:
	return _effective_delay


## Moves the base delay linearly to `to` over `seconds` (delay_scale still
## applies on top). Assigning `delay` directly cancels a running ramp.
func ramp_delay(to: float, seconds: float) -> void:
	to = maxf(to, 0.0)
	if seconds <= 0.0:
		_ramp_time = 0.0
		delay = to
		return
	_ramp_from = _base_delay
	_ramp_to = to
	_ramp_time = seconds
	_ramp_elapsed = 0.0


## Shifts the delay by `d` seconds WITHOUT cancelling a running ramp: the base
## delay and both ramp endpoints move by `d` (never below 0), so the ramp keeps
## its shape. Debug F2/F3 use this.
func nudge_delay(d: float) -> void:
	if is_nan(d):
		return
	if _ramp_time > 0.0:
		_ramp_from = maxf(_ramp_from + d, 0.0)
		_ramp_to = maxf(_ramp_to + d, 0.0)
	_base_delay = maxf(_base_delay + d, 0.0)
	_apply_delay()


## Queues a command. Returns its id. Transit = transit_time(delay_mode)
## (+ size_bytes / bandwidth). Commands of one mode arrive in the order sent; a
## faster mode overtakes a slower one. A blackout holds every mode.
func send(cmd: Dictionary, delay_mode := "link") -> int:
	var transit := transit_time(delay_mode)
	if cmd.has("size_bytes") and delay_mode != "none":
		transit += float(cmd["size_bytes"]) / Tuning.BANDWIDTH_BYTES_PER_S
	var arrive := maxf(link_time + transit, _last_up_arrive.get(delay_mode, 0.0))
	_last_up_arrive[delay_mode] = arrive
	var entry := {"id": _next_id, "cmd": cmd, "sent_at": link_time, "arrive_at": arrive}
	_next_id += 1
	var at := _uplink.size()  # kept soonest first
	while at > 0 and _uplink[at - 1]["arrive_at"] > arrive:
		at -= 1
	_uplink.insert(at, entry)
	command_sent.emit(_describe(entry))
	return entry["id"]


## Seconds a command sent now with `delay_mode` spends in transit (CB-003 §4.2):
## "link" | "relay" | "earth" | "tachyon" | "none".
func transit_time(delay_mode := "link") -> float:
	match delay_mode:
		"link":
			return delay
		"relay":
			return Tuning.RELAY_DELAY_MULT * delay
		"earth":
			return Tuning.EARTH_MISSILE_DELAY * delay
		"tachyon":
			return Tuning.TACHYON_DELAY
		"none":
			return 0.0
	push_error("Link: unknown delay mode '%s'" % delay_mode)
	return delay


## Pending commands, soonest first: {id, cmd, sent_at, arrive_at, remaining, progress}.
func in_flight_commands() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e in _uplink:
		out.append(_describe(e))
	return out


## CB-002 command status: every command not yet forgotten, oldest first, as
## {id, cmd, state, sent_at, arrive_at}. state: "sent" (not yet at the craft),
## "received" (executing; confirmation not back), "confirmed" (what Earth sees
## now includes its effect; listed for Tuning.COMMAND_CONFIRMED_SHOW_S).
func command_states() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for group: Array in [[_confirmed, "confirmed"], [_awaiting, "received"], [_uplink, "sent"]]:
		for e: Dictionary in group[0]:
			out.append({"id": e["id"], "cmd": e["cmd"], "state": group[1],
				"sent_at": e["sent_at"], "arrive_at": e["arrive_at"]})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["id"] < b["id"])
	return out


## Summary for the status light: "idle" | "sent" | "received" | "confirmed".
func command_status() -> String:
	if not _uplink.is_empty():
		return "sent"
	if not _awaiting.is_empty():
		return "received"
	if not _confirmed.is_empty():
		return "confirmed"
	return "idle"


## For the HUD strip: {kind: "up"|"down", what: "cmd"|"telemetry"|"radio", progress, id}.
func packets_in_flight() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e in _uplink:
		out.append({"kind": "up", "what": "cmd", "progress": _progress(e), "id": e["id"]})
	for e in _downlink:
		out.append({"kind": "down", "what": "telemetry", "progress": _progress(e), "id": e["id"]})
	for e in _radio:
		out.append({"kind": "down", "what": "radio", "progress": _progress(e), "id": e["id"]})
	return out


## Queues a radio line; radio_arrived fires `delay` seconds later.
func radio(line_id: String) -> void:
	var arrive := maxf(link_time + delay * downlink_scale, _last_radio_arrive)
	_last_radio_arrive = arrive
	_radio.append({
		"id": _next_id, "line_id": line_id, "sent_at": link_time,
		"arrive_at": arrive, "sent_now": now,
	})
	_next_id += 1


## What Earth sees: the newest arrived snapshot, interpolated from the one before.
## Empty until the first snapshot arrives.
func displayed_state() -> Dictionary:
	if _arrived.is_empty():
		return {}
	if _arrived.size() == 1:
		return _arrived[0]["state"].duplicate()
	var a: Dictionary = _arrived[0]
	var b: Dictionary = _arrived[1]
	var span: float = b["arrive_at"] - a["arrive_at"]
	var alpha := 1.0 if span <= 0.0 else clampf((link_time - b["arrive_at"]) / span, 0.0, 1.0)
	return _lerp_state(a["state"], b["state"], alpha)


## The craft's live state (ghost / tutorial / predictor only).
func true_state() -> Dictionary:
	if _craft == null or not is_instance_valid(_craft):
		return {}
	return _craft.get_true_state()


## Seconds of age of what is on screen (>= delay; grows during a blackout).
func displayed_age() -> float:
	if _arrived.is_empty():
		return delay * downlink_scale
	return now - float(_arrived[-1]["state"].get("t", now))


## Metres ahead of the DISPLAYED craft at which a command sent now takes effect
## (CB-003 §0): v * (delay + Tuning.FEED_DELAY).
func landing_distance(v: float) -> float:
	return v * (delay + Tuning.FEED_DELAY)


## CB-003 §6.3 "IN SYNC": hold the delay at `delay_s` for `seconds` of mission
## time. The base delay, scales and ramps carry on underneath and return after.
## Commands already in flight keep their arrival times. reset() ends it.
func set_delay_override(delay_s: float, seconds: float) -> void:
	if is_nan(delay_s) or is_nan(seconds):
		return
	_override = maxf(delay_s, 0.0)
	_override_left = maxf(seconds, 0.0)
	_apply_delay()


func blackout(duration: float) -> void:
	if duration <= 0.0 or is_nan(duration):
		return
	var was_active := _blackout_remaining > 0.0
	_blackout_remaining = duration
	if not was_active:
		blackout_started.emit(duration)


func is_blackout() -> bool:
	return _blackout_remaining > 0.0


func blackout_remaining() -> float:
	return _blackout_remaining


## Steps the link by dt seconds. Called from _physics_process unless auto_step is off.
func advance(dt: float) -> void:
	if dt <= 0.0 or is_nan(dt):
		return
	now += dt
	if _override_left > 0.0:
		_override_left -= dt
		if _override_left <= 0.0:
			_apply_delay()
	if _ramp_time > 0.0:
		_ramp_elapsed += dt
		var k := clampf(_ramp_elapsed / _ramp_time, 0.0, 1.0)
		_ramping = true
		delay = lerpf(_ramp_from, _ramp_to, k)
		_ramping = false
		if k >= 1.0:
			_ramp_time = 0.0

	var dark := _blackout_remaining > 0.0
	if dark:
		_blackout_remaining -= dt
		if _blackout_remaining <= 0.0:
			# The link is back for the part of this tick after the blackout ended.
			link_time += -_blackout_remaining
			_blackout_remaining = 0.0
			dark = false
			blackout_ended.emit()
	else:
		link_time += dt

	_snapshot_timer -= dt
	if _snapshot_timer <= 0.0:
		_snapshot_timer += 1.0 / Tuning.SNAPSHOT_HZ
		_take_snapshot(dark)

	_expire_confirmed()
	if dark:
		return
	while not _uplink.is_empty() and _uplink[0]["arrive_at"] <= link_time:
		var e: Dictionary = _uplink.pop_front()
		# Snapshots stamped after this moment include the command's effect (this
		# tick's snapshot was taken before delivery, so it does not).
		e["received_now"] = now
		e["fallback_at"] = link_time + _effective_delay * downlink_scale + 1.0 / Tuning.SNAPSHOT_HZ
		_awaiting.append(e)
		command_arrived.emit(e["cmd"])
	while not _downlink.is_empty() and _downlink[0]["arrive_at"] <= link_time:
		_arrived.append(_downlink.pop_front())
		if _arrived.size() > 2:
			_arrived.pop_front()
	_confirm_commands()
	while not _radio.is_empty() and _radio[0]["arrive_at"] <= link_time:
		var r: Dictionary = _radio.pop_front()
		radio_arrived.emit(r["line_id"], now - float(r["sent_now"]))


## Green only when Earth's picture includes the command: the newest arrived
## snapshot was taken after the craft received it. Follows delay changes,
## downlink_scale and blackouts by construction. With no craft (title, tests)
## there are no snapshots, so a round trip's worth of time stands in.
func _confirm_commands() -> void:
	var have_craft := _craft != null and is_instance_valid(_craft)
	var shown_t := -1.0
	if not _arrived.is_empty():
		shown_t = float(_arrived[-1]["state"].get("t", -1.0))
	while not _awaiting.is_empty():
		var c: Dictionary = _awaiting[0]
		var seen := shown_t > float(c["received_now"]) if have_craft else link_time >= float(c["fallback_at"])
		if not seen:
			return
		_awaiting.pop_front()
		c["confirmed_now"] = now
		_confirmed.append(c)
		command_confirmed.emit(c["cmd"])


func _expire_confirmed() -> void:
	while not _confirmed.is_empty() and now - float(_confirmed[0]["confirmed_now"]) > Tuning.COMMAND_CONFIRMED_SHOW_S:
		_confirmed.pop_front()


func _take_snapshot(dark: bool) -> void:
	if _craft == null or not is_instance_valid(_craft):
		return
	var state: Dictionary = _craft.get_true_state().duplicate()
	state["t"] = now
	history.append(state)
	if dark:
		return  # nothing leaves Mars during a blackout; history still records it
	var arrive := maxf(link_time + delay * downlink_scale, _last_down_arrive)
	_last_down_arrive = arrive
	_downlink.append({"id": _next_id, "state": state, "sent_at": link_time, "arrive_at": arrive})
	_next_id += 1


func _progress(e: Dictionary) -> float:
	var span: float = e["arrive_at"] - e["sent_at"]
	if span <= 0.0:
		return 1.0
	return clampf((link_time - e["sent_at"]) / span, 0.0, 1.0)


func _describe(e: Dictionary) -> Dictionary:
	return {
		"id": e["id"], "cmd": e["cmd"], "sent_at": e["sent_at"], "arrive_at": e["arrive_at"],
		"remaining": maxf(e["arrive_at"] - link_time, 0.0), "progress": _progress(e),
	}


func _lerp_state(a: Dictionary, b: Dictionary, alpha: float) -> Dictionary:
	var out := {}
	for key: String in b:
		var vb: Variant = b[key]
		if not a.has(key) or typeof(a[key]) != typeof(vb):
			out[key] = vb
			continue
		var va: Variant = a[key]
		match typeof(vb):
			TYPE_FLOAT:
				out[key] = lerp_angle(va, vb, alpha) if key == "rotation" else lerpf(va, vb, alpha)
			TYPE_VECTOR2, TYPE_VECTOR3:
				out[key] = va.lerp(vb, alpha)
			_:
				out[key] = vb
	return out
