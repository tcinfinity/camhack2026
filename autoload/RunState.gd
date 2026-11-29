extends Node
## Cargo and distance of the run or dig in progress (CB-002 §2). See docs/CONTRACTS.md §11.
## Owner: B. Unbanked cargo is at risk until the run ends (see finish()); banked is safe.

signal changed
signal banked_cargo(amount: int)
signal ended(result: Dictionary)

var active := false
var site_id := ""
## "story" | "prospect" | "dig"
var kind := ""
var distance := 0.0
## Worth of what is on board; with rich ore it is more than the space it takes.
var unbanked := 0
## Hold space taken, 0..cargo_max.
var load := 0
var banked := 0
var cargo_max := 0


func begin(run_kind: String, site: String, cargo_capacity: int) -> void:
	active = true
	kind = run_kind
	site_id = site
	distance = 0.0
	unbanked = 0
	load = 0
	banked = 0
	cargo_max = cargo_capacity
	changed.emit()


## Adds scooped regolith (or dug ore) to the hold, each unit worth `richness`.
## Returns how many units fitted.
func scoop(amount: int, richness := 1) -> int:
	var fits := clampi(amount, 0, maxi(cargo_max - load, 0))
	if fits > 0:
		load += fits
		unbanked += fits * richness
		changed.emit()
	return fits


func cargo_full() -> bool:
	return load >= cargo_max


## Sends the hold to orbit (uplink pad, or the bot back at the shaft): it is safe now.
func bank() -> int:
	var amount := unbanked
	if amount > 0:
		banked += amount
		unbanked = 0
		load = 0
		banked_cargo.emit(amount)
		changed.emit()
	return amount


func add_distance(metres: float) -> void:
	distance += maxf(metres, 0.0)


## reason: "returned" | "destroyed" | "battery". A craft that returned banks
## `salvage_share` of its hold (1.0 = all, a dig; a surface run that called
## RETURN passes Tuning.RUN_RETURN_SALVAGE_SHARE); anything else unbanked is lost.
## Returns {reason, site_id, kind, distance, banked, lost, salvaged}.
func finish(reason: String, salvage_share := 1.0) -> Dictionary:
	var salvaged := 0
	if reason == "returned":
		salvaged = clampi(roundi(unbanked * salvage_share), 0, unbanked)
		if salvaged > 0:
			banked += salvaged
			unbanked -= salvaged
			banked_cargo.emit(salvaged)
	var result := {
		"reason": reason, "site_id": site_id, "kind": kind,
		"distance": distance, "banked": banked, "lost": unbanked, "salvaged": salvaged,
	}
	unbanked = 0
	load = 0
	active = false
	changed.emit()
	ended.emit(result)
	return result
