class_name Damageable
extends Node
## Hit points for an enemy or boss (CB-003 §4, §6.2). Add as a child of the
## Node3D it belongs to (that node's position is where it is hit) and register
## it with Combat.add_target. Weak points open on a visible cadence:
## `weak_windows` are {"from", "to"} seconds inside a repeating `cycle_s`, timed
## by Link.now. No windows = always full damage. Owner: WS-2.

signal damaged(amount: float)
signal defeated

@export var hp := 1.0
## Weak-point windows, as the owner of the target defines them.
var weak_windows: Array[Dictionary] = []
var cycle_s := 0.0              # 0 = the windows are absolute times
var radius := 1.0
var armour_mult := 0.25         # damage share outside the windows


func is_alive() -> bool:
	return hp > 0.0


func hit_position() -> Vector3:
	var body := get_parent() as Node3D
	return Vector3.ZERO if body == null else body.global_position


## Seconds into the current cycle at time `t`.
func phase(t: float) -> float:
	return t if cycle_s <= 0.0 else fposmod(t, cycle_s)


func is_open(t: float) -> bool:
	return time_to_open(t) == 0.0


## Seconds from `t` until a window is open (0 = open now, INF = never).
func time_to_open(t: float) -> float:
	var p := phase(t)
	var best := INF
	for w in weak_windows:
		if p >= w["from"] and p < w["to"]:
			return 0.0
		var wait: float = w["from"] - p
		if wait < 0.0:
			wait = wait + cycle_s if cycle_s > 0.0 else INF
		best = minf(best, wait)
	return best


## Applies a hit landing at time `t`; returns the damage dealt.
func hit(amount: float, t: float) -> float:
	if not is_alive() or amount <= 0.0:
		return 0.0
	if not weak_windows.is_empty() and not is_open(t):
		amount *= armour_mult
	var dealt := minf(amount, hp)
	hp -= dealt
	damaged.emit(dealt)
	if not is_alive():
		defeated.emit()
	return dealt
