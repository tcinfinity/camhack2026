class_name RunDrops
extends Node3D
## CB-005: what an impact sometimes leaves behind: a meteor chunk of the site's
## rarer mineral, or a power-up crate, flung on down its lane far enough to be
## steered for under the delay. Scooped by the TRUE rover (collide); Earth sees
## and hears of it when the displayed rover gets there (update_view). Chunks are
## at risk like the rest of the cargo until banked (RunState.specimens).

const CRATE := preload("res://art/crate.tscn")
const CHUNK := preload("res://art/crystal.tscn")
const POWERS: Array[String] = ["shield", "booster", "predictor", "signal_boost"]

## Share of impacts that leave something.
var chance := Tuning.RUN_DROP_CHANCE
## {at, lane, mineral, power ("" = a chunk), view, track, taken}
var items: Array[Dictionary] = []

var _level: RunLevel
var _site := ""
var _rng := RandomNumberGenerator.new()


func setup(level: RunLevel, site_id: String, run_seed: int) -> void:
	_level = level
	_site = site_id
	_rng.seed = run_seed + 2


## Something landed at `at` metres in `lane`; `rover` is the TRUE one.
func impact(at: float, lane: int, rover: RunRover) -> void:
	if GameState.demo_mode or rover.dead() or _rng.randf() >= chance:
		return
	var lead := Link.delay + Tuning.FEED_DELAY + Tuning.RUN_WARN_S + Tuning.RUN_DROP_SPARE_S
	var spot := maxf(at, rover.distance) + maxf(rover.speed, Tuning.RUN_SPEEDS[0]) * lead
	var power := ""
	if GameState.flag("powerups") and _rng.randf() < Tuning.RUN_DROP_POWER_SHARE:
		power = POWERS[_rng.randi() % POWERS.size()]
	var item := {"at": spot, "lane": lane, "mineral": mineral(_site), "power": power,
		"view": null, "track": -1, "taken": false}
	var view: Node3D = (CRATE if power != "" else CHUNK).instantiate()
	view.position = Vector3(RunRover.lane_x(lane), _level.height_at(spot), -spot)
	view.scale = Vector3.ONE * Tuning.RUN_DROP_SIZE
	add_child(view)
	item["view"] = view
	items.append(item)


## The rarest the site's surface gives; once a deep dig has been made there is
## also what lies under it.
static func mineral(site_id: String) -> String:
	var Sieve := preload("res://data/Sieve.gd")
	var found: Array[String] = Sieve.minerals(site_id)
	if GameState.story.get("mining_complete", false):
		found.append(Sieve.rarest(site_id))
	var best := "iron"
	for res in Economy.RESOURCES:   # commonest first
		if res in found:
			best = res
	return best


## Mars side: the TRUE rover moved from distance `from` to rover.distance.
func collide(rover: RunRover, from: float) -> void:
	if not RunState.active or rover.dead():
		return
	for item in items:
		if item["taken"] or item["at"] <= from or item["at"] > rover.distance \
				or rover.occupied_lane() != item["lane"]:
			continue
		if item["power"] == "":
			RunState.add_specimen(item["mineral"], Tuning.RUN_DROP_UNITS)
			item["taken"] = true
		elif rover.pick_powerup(item["power"]):
			item["taken"] = true


## Earth side, every frame.
func update_view(shown: float) -> void:
	for i in range(items.size() - 1, -1, -1):
		var item := items[i]
		var ahead: float = item["at"] - shown
		if ahead < 0.0 and item["track"] >= 0:
			HUD.untrack(item["track"])
			item["track"] = -1
			if item["taken"]:
				item["view"].visible = false
				if item["power"] == "":   # the slot announces a power-up itself
					HUD.notify("CHUNK SCOOPED", "pickup", 3.0, "%s ×%d · bank it to keep it"
						% [Economy.NAMES[item["mineral"]], Tuning.RUN_DROP_UNITS])
					Audio.sfx("pickup")
		elif ahead >= 0.0 and ahead <= Tuning.RUN_TRACK_RANGE_M and item["track"] < 0:
			var what := "CRATE" if item["power"] != "" else "METEOR CHUNK"
			item["track"] = HUD.track(item["view"], "pickup",
				"%s · LANE %d" % [what, item["lane"] + 1], {"edge_arrow": false})
		if ahead < -Tuning.RUN_ITEM_HIDE_BEHIND_M:
			item["view"].visible = false
		if ahead < -Tuning.RUN_BEHIND_M:
			item["view"].queue_free()
			items.remove_at(i)


func _exit_tree() -> void:
	for item in items:
		if item["track"] >= 0:
			HUD.untrack(item["track"])
			item["track"] = -1
