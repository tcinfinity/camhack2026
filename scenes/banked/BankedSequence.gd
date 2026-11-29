class_name BankedSequence
extends RefCounted
## The timeline of the "Back safe" page as pure functions of time: the box tips,
## beads pour (one kind per resource), counters tick as they land, the box
## settles, the rover turns. No nodes. Owner: D.

const FALL_S := 0.55  # one bead, lip to hopper
const BEADS_PER_UNIT := 9

var yields := {}
## In pour order: {"resource": id, "at": seconds it leaves the box}.
var beads: Array[Dictionary] = []


func _init(earned: Dictionary) -> void:
	yields = earned.duplicate()
	var total := 0
	for r: String in yields:
		total += int(yields[r])
	var wanted := mini(total * BEADS_PER_UNIT, Tuning.BANKED_BEADS_MAX)
	# Each resource is spread evenly over the whole pour, so they mix.
	var order: Array[Array] = []
	for r: String in yields:
		if int(yields[r]) <= 0:
			continue
		var n := maxi(floori(float(wanted) * int(yields[r]) / total), 1)
		for i in n:
			order.append([(i + 0.5) / n, r])
	order.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	if order.size() > Tuning.BANKED_BEADS_MAX:
		order.resize(Tuning.BANKED_BEADS_MAX)
	var span := Tuning.BANKED_POUR_S - FALL_S
	for i in order.size():
		beads.append({"resource": order[i][1], "at": Tuning.BANKED_TIP_S + span * i / order.size()})


static func end_s() -> float:
	return Tuning.BANKED_TIP_S + Tuning.BANKED_POUR_S + Tuning.BANKED_SETTLE_S


## "tip" | "pour" | "settle" | "turn"
static func stage(t: float) -> String:
	if t < Tuning.BANKED_TIP_S:
		return "tip"
	if t < Tuning.BANKED_TIP_S + Tuning.BANKED_POUR_S:
		return "pour"
	return "settle" if t < end_s() else "turn"


## 0 = the box is level, 1 = fully tipped.
static func tip(t: float) -> float:
	var back := t - Tuning.BANKED_TIP_S - Tuning.BANKED_POUR_S
	if back > 0.0:
		return 1.0 - smoothstep(0.0, Tuning.BANKED_SETTLE_S, back)
	return smoothstep(0.0, Tuning.BANKED_TIP_S, t)


## 0..1 of a bead's fall: below 0 still in the box, 1 in the hopper.
func fall(index: int, t: float) -> float:
	return minf((t - float(beads[index]["at"])) / FALL_S, 1.0)


## The height of a landed piece's hops, 0..1, `age` seconds after it touched
## down: a hop and a smaller one, then still.
static func bounce(age: float) -> float:
	var k := age / Tuning.BANKED_BOUNCE_S
	if k <= 0.0 or k >= 1.0:
		return 0.0
	if k < 0.65:
		return sin(PI * k / 0.65)
	return 0.3 * sin(PI * (k - 0.65) / 0.35)


## What each counter reads: its share of beads landed, of what was earned.
func shown(t: float) -> Dictionary:
	var landed := {}
	var all := {}
	for i in beads.size():
		var r: String = beads[i]["resource"]
		all[r] = int(all.get(r, 0)) + 1
		if fall(i, t) >= 1.0 or t >= Tuning.BANKED_TIP_S + Tuning.BANKED_POUR_S:
			landed[r] = int(landed.get(r, 0)) + 1
	var out := {}
	for r: String in yields:
		out[r] = roundi(float(yields[r]) * int(landed.get(r, 0)) / maxi(int(all.get(r, 0)), 1))
	return out
