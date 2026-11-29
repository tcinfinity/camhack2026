class_name HazardDirector
extends Node
## Schedules live hazards in a mission and keeps them fair under delay (CB-001 §5.3).
## Owner: C. See docs/CONTRACTS.md §10.
##
## Rule: the warning reaches Earth, and a reply reaches Mars, before the strike:
##   strike_at - warned_at >= Link.delay + Tuning.FEED_DELAY + WARNING_MARGIN_S
## schedule() raises a too-short lead to that minimum; it never shortens one.
## The director only keeps time; the mission applies the effects.

signal hazard_warned(h: Dictionary)
signal hazard_struck(h: Dictionary)

const WARNING_MARGIN_S := 2.0

## True: the owner calls advance() itself (in step with its own simulation and in
## headless tests); false: advance() runs every physics tick.
var manual := false

var _pending: Array[Dictionary] = []  # soonest strike first
var _next_id := 1


static func min_warning_lead(delay: float) -> float:
	return delay + Tuning.FEED_DELAY + WARNING_MARGIN_S


## hazard_def: {"type": "quake"|"eruption"|"debris"|"echo", "tiles": Array (Vector2i),
## "lead": float (seconds from warning to strike; raised to the minimum), ...}.
## Returns the scheduled hazard with "id", "warned_at" and "strike_at" (Link.now times)
## and emits hazard_warned at once.
func schedule(hazard_def: Dictionary) -> Dictionary:
	var h := hazard_def.duplicate(true)
	h["id"] = _next_id
	_next_id += 1
	h["lead"] = maxf(float(h.get("lead", 0.0)), min_warning_lead(Link.delay))
	h["warned_at"] = Link.now
	h["strike_at"] = Link.now + float(h["lead"])
	_pending.append(h)
	_pending.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["strike_at"] < b["strike_at"])
	hazard_warned.emit(h)
	return h


## Hazards warned but not yet struck, soonest first.
func pending() -> Array[Dictionary]:
	return _pending.duplicate()


func clear() -> void:
	_pending.clear()


## Emits hazard_struck for every hazard whose time has come, in strike order.
func advance() -> void:
	while not _pending.is_empty() and float(_pending[0]["strike_at"]) <= Link.now:
		hazard_struck.emit(_pending.pop_front())


func _physics_process(_delta: float) -> void:
	if not manual:
		advance()
