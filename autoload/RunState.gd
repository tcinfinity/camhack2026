extends Node
## Cargo and distance of the run or dig in progress (CB-002 §2). See docs/CONTRACTS.md §11.
## Owner: B. Unbanked cargo is lost if the craft is lost; banked cargo is safe.

signal changed
signal banked_cargo(amount: int)
signal ended(result: Dictionary)

var active := false
var site_id := ""
## "story" | "prospect" | "dig"
var kind := ""
var distance := 0.0
var unbanked := 0
var banked := 0
var cargo_max := 0


func begin(run_kind: String, site: String, cargo_capacity: int) -> void:
	active = true
	kind = run_kind
	site_id = site
	distance = 0.0
	unbanked = 0
	banked = 0
	cargo_max = cargo_capacity
	changed.emit()


## Adds scooped regolith (or dug ore) to the hold. Returns how much fitted.
func scoop(amount: int) -> int:
	var fits := clampi(amount, 0, maxi(cargo_max - unbanked, 0))
	if fits > 0:
		unbanked += fits
		changed.emit()
	return fits


func cargo_full() -> bool:
	return unbanked >= cargo_max


## Sends the hold to orbit (uplink pad, or the bot back at the shaft): it is safe now.
func bank() -> int:
	var amount := unbanked
	if amount > 0:
		banked += amount
		unbanked = 0
		banked_cargo.emit(amount)
		changed.emit()
	return amount


func add_distance(metres: float) -> void:
	distance += maxf(metres, 0.0)


## reason: "returned" | "destroyed" | "battery". Anything unbanked is lost unless
## the craft returned. Returns {reason, site_id, kind, distance, banked, lost}.
func finish(reason: String) -> Dictionary:
	if reason == "returned":
		bank()
	var result := {
		"reason": reason, "site_id": site_id, "kind": kind,
		"distance": distance, "banked": banked, "lost": unbanked,
	}
	unbanked = 0
	active = false
	changed.emit()
	ended.emit(result)
	return result
