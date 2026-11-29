extends RefCounted
## The Silence's attack volleys (CB-005), as data. Pure. Owner: final boss.
##
## A volley is {pattern, from, to, strikes, steps, jump_at}, in Link.now seconds.
## A strike is {kind, lane, t, until, done}: "rock" and "bomb" land at `t`,
## "boulder" rolls past at `t`, "wave" crosses every lane (lane -1, jump it),
## "flood" burns its lane until `until`, "deaf" loses commands until `until`.
## `steps` are the lanes that keep the rover safe, {lane, from, to}: the way
## through that every volley is built to have. "titan" has none: an orbital
## interceptor has to make one.

## Patterns by phase: bombardment, static, surge, in sync.
const DECKS: Array = [
	["rocks", "boulders", "eruption", "wave", "flood"],
	["rocks", "eruption", "deaf", "flood", "weave", "wave"],
	["weave", "eruption", "boulders", "flood", "wave", "deaf"],
	["rocks", "boulders", "weave", "eruption", "wave"],
]
const WEAVE_S := 1.3          # between the two halves of a weave


static func pick(phase: int, last: String, rng: RandomNumberGenerator) -> String:
	var deck: Array = DECKS[phase].filter(func(p: String) -> bool: return p != last)
	return deck[rng.randi_range(0, deck.size() - 1)]


## When the next volley may start. A deaf lane leaves time to be heard again.
static func next_from(v: Dictionary, phase: int) -> float:
	var gap: float = Tuning.SILENCE_GAP_S[phase]
	if v.get("pattern") == "deaf":
		gap = maxf(gap, Link.delay + Tuning.SILENCE_PULSE_DELAY)
	return float(v["to"]) + gap


## One volley starting at `from`.
static func make(pattern: String, from: float, rng: RandomNumberGenerator) -> Dictionary:
	var lanes: Array = range(Tuning.RUN_LANES)
	for i in range(lanes.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap: int = lanes[i]
		lanes[i] = lanes[j]
		lanes[j] = swap
	var safe: int = lanes[0]
	var a: int = lanes[1]
	var b: int = lanes[2]
	var strikes: Array[Dictionary] = []
	var steps: Array[Dictionary] = []
	var to := from
	var jump_at := -1.0
	match pattern:
		"rocks", "boulders":
			var kind := "rock" if pattern == "rocks" else "boulder"
			to = from + (0.35 if pattern == "rocks" else 0.6)
			strikes = [_strike(kind, a, from), _strike(kind, b, to)]
			steps = [_step(safe, from, to)]
		"eruption":
			to = from + 0.9
			strikes = [_strike("bomb", a, from), _strike("bomb", b, from + 0.45),
					_strike("bomb", a, to)]
			steps = [_step(safe, from, to)]
		"wave":
			strikes = [_strike("wave", -1, from)]
			jump_at = from
		"flood":
			to = from + Tuning.SILENCE_FLOOD_S
			strikes = [_strike("flood", a, from, to), _strike("rock", b, from + 1.2)]
			steps = [_step(safe, from, to)]
		"deaf":
			to = from + Tuning.SILENCE_DEAF_S
			strikes = [_strike("deaf", a, from, to), _strike("rock", b, from + 1.0)]
			steps = [_step(safe, from, to)]
		"weave":
			# Safe in one lane, then in the one beside it.
			var then: int = 1 if safe != 1 else (0 if rng.randi() % 2 == 0 else 2)
			to = from + WEAVE_S
			for lane in Tuning.RUN_LANES:
				if lane != safe:
					strikes.append(_strike("rock", lane, from))
				if lane != then:
					strikes.append(_strike("rock", lane, to))
			steps = [_step(safe, from, from), _step(then, to, to)]
		"titan":
			for lane in Tuning.RUN_LANES:
				strikes.append(_strike("boulder", lane, from))
		_:
			push_error("SilenceAttacks: unknown pattern '%s'" % pattern)
	return {"pattern": pattern, "from": from, "to": to, "strikes": strikes, "steps": steps,
		"jump_at": jump_at}


static func _strike(kind: String, lane: int, t: float, until := -1.0) -> Dictionary:
	return {"kind": kind, "lane": lane, "t": t, "until": maxf(until, t), "done": false}


static func _step(lane: int, from: float, to: float) -> Dictionary:
	return {"lane": lane, "from": from, "to": to}
