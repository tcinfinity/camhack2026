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
## Minerals picked up whole (CB-005 meteor chunks), {resource: units}: aboard,
## and safe. They take no hold space.
var specimens := {}
var banked_specimens := {}


func begin(run_kind: String, site: String, cargo_capacity: int) -> void:
	active = true
	kind = run_kind
	site_id = site
	distance = 0.0
	unbanked = 0
	load = 0
	banked = 0
	cargo_max = cargo_capacity
	specimens = {}
	banked_specimens = {}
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


func add_specimen(resource: String, units: int) -> void:
	specimens[resource] = int(specimens.get(resource, 0)) + units
	changed.emit()


## Moves `share` of the specimens aboard to safety; the rest are gone.
func _bank_specimens(share: float) -> void:
	for res: String in specimens:
		var n := roundi(int(specimens[res]) * share)
		if n > 0:
			banked_specimens[res] = int(banked_specimens.get(res, 0)) + n
	specimens = {}


func cargo_full() -> bool:
	return load >= cargo_max


## Sends the hold to orbit (uplink pad, or the bot back at the shaft): it is safe now.
func bank() -> int:
	_bank_specimens(1.0)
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
## Returns {reason, site_id, kind, distance, banked, lost, salvaged, specimens}.
func finish(reason: String, salvage_share := 1.0) -> Dictionary:
	var salvaged := 0
	_bank_specimens(salvage_share if reason == "returned" else 0.0)
	if reason == "returned":
		salvaged = clampi(roundi(unbanked * salvage_share), 0, unbanked)
		if salvaged > 0:
			banked += salvaged
			unbanked -= salvaged
			banked_cargo.emit(salvaged)
	var result := {
		"reason": reason, "site_id": site_id, "kind": kind,
		"distance": distance, "banked": banked, "lost": unbanked, "salvaged": salvaged,
		"specimens": banked_specimens.duplicate(),
	}
	unbanked = 0
	load = 0
	active = false
	changed.emit()
	ended.emit(result)
	return result
